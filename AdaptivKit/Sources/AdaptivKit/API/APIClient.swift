import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// An empty JSON object, for routes with no fields (`{}`) or answers the caller ignores.
public struct EmptyBody: Codable, Sendable {
    public init() {}
}

/// Authenticated calls to the Adaptiv API.
///
/// The only automatic retry is one repeat after a 401 with a refreshed token. A request is never
/// resent after a network failure or a 5xx, because a write may already have happened.
public struct APIClient: Sendable {
    private let configuration: AdaptivConfiguration
    private let auth: AuthClient
    private let transport: any HTTPTransport
    /// Off for the calls that report and count, so that their failures cause no further calls.
    private var reportsProblems = true

    public init(
        configuration: AdaptivConfiguration,
        auth: AuthClient,
        transport: any HTTPTransport = URLSessionTransport()
    ) {
        self.configuration = configuration
        self.auth = auth
        self.transport = transport
    }

    var withoutReports: APIClient {
        var client = self
        client.reportsProblems = false
        return client
    }

    /// Tells the server about a failure that needs a fix, without holding anything up.
    private func reportIfNeeded(_ error: any Error, path: String, isWrite: Bool) {
        guard reportsProblems, let error = error as? APIError,
            let problem = ProblemReport.of(error, path: path, isWrite: isWrite)
        else { return }
        Task { await report(problem) }
    }

    public func get<Response: Decodable & Sendable>(
        _ path: String, query: [URLQueryItem] = [], as type: Response.Type = Response.self
    ) async throws -> Response {
        let url = try makeURL(base: configuration.apiBaseURL, path: path, query: query)
        do {
            return try await perform(URLRequest(url: url), as: type)
        } catch {
            reportIfNeeded(error, path: path, isWrite: false)
            throw error
        }
    }

    public func post<Body: Encodable & Sendable, Response: Decodable & Sendable>(
        _ path: String, body: Body, as type: Response.Type = Response.self
    ) async throws -> Response {
        var request = URLRequest(url: try makeURL(base: configuration.apiBaseURL, path: path))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        do {
            request.httpBody = try JSONEncoder().encode(body)
        } catch {
            throw APIError.encoding
        }
        return try await perform(request, as: type)
    }

    /// A `post` that says whether a failed write may have happened. Like `post`, it sends the request
    /// once, or twice if the first answer is 401 (which wrote nothing).
    ///
    /// - Parameter timeout: For a route that is slow to answer (`URLSessionTransport.longTimeout`).
    func write<Body: Encodable & Sendable, Response: Decodable & Sendable>(
        _ path: String, body: Body, timeout: TimeInterval? = nil, as type: Response.Type = Response.self
    ) async throws(WriteFailure) -> Response {
        var request: URLRequest
        do {
            request = URLRequest(url: try makeURL(base: configuration.apiBaseURL, path: path))
            request.httpBody = try JSONEncoder().encode(body)
        } catch {
            throw WriteFailure.notSent(.encoding)
        }
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let timeout { request.timeoutInterval = timeout }

        let token: AccessToken
        do {
            token = try await auth.accessToken()
        } catch {
            throw WriteFailure.beforeSending(error)
        }
        var response = try await sendOnce(request, token: token)
        if response.status == 401 {
            let fresh: AccessToken
            do {
                fresh = try await auth.accessToken(afterRejectionOf: token)
            } catch {
                throw WriteFailure.beforeSending(error)
            }
            response = try await sendOnce(request, token: fresh)
        }
        guard (200..<300).contains(response.status) else {
            reportIfNeeded(APIError.from(response), path: path, isWrite: true)
            throw WriteFailure.answered(response)
        }
        do {
            return try Self.decode(type, from: response.data)
        } catch {
            reportIfNeeded(error, path: path, isWrite: true)
            throw WriteFailure.uncertain(error as? APIError)
        }
    }

    private func sendOnce(_ request: URLRequest, token: AccessToken) async throws(WriteFailure) -> HTTPResponse {
        // Checked here, so that a write cancelled before it left is not called uncertain.
        if Task.isCancelled { throw WriteFailure.notSent(nil) }
        do {
            return try await send(request, token: token)
        } catch {
            throw WriteFailure.afterSending(error)
        }
    }

    private func perform<Response: Decodable & Sendable>(
        _ request: URLRequest, as type: Response.Type
    ) async throws -> Response {
        try Self.decode(type, from: try await performResponse(request).data)
    }

    /// A `GET` whose answer is not JSON: the success response as received.
    func download(_ path: String, timeout: TimeInterval) async throws -> HTTPResponse {
        var request = URLRequest(url: try makeURL(base: configuration.apiBaseURL, path: path))
        request.timeoutInterval = timeout
        return try await performResponse(request)
    }

    /// The success answer.
    private func performResponse(_ request: URLRequest) async throws -> HTTPResponse {
        let token = try await auth.accessToken()
        var response = try await send(request, token: token)
        if response.status == 401 {
            let fresh = try await auth.accessToken(afterRejectionOf: token)
            response = try await send(request, token: fresh)
        }
        guard (200..<300).contains(response.status) else { throw APIError.from(response) }
        return response
    }

    private static func decode<Response: Decodable>(_ type: Response.Type, from data: Data) throws -> Response {
        do {
            return try JSONDecoder().decode(type, from: data)
        } catch {
            throw APIError.decodingFailure(error, type: type)
        }
    }

    /// Reads a view and also returns the bytes it was decoded from, so that they can be cached.
    public func fetch<View: APIView>(
        _ type: View.Type, query: [URLQueryItem] = []
    ) async throws -> (value: View, data: Data) {
        let url = try makeURL(base: configuration.apiBaseURL, path: type.path, query: query)
        do {
            let data = try await performResponse(URLRequest(url: url)).data
            return (try Self.decode(type, from: data), data)
        } catch {
            reportIfNeeded(error, path: type.path, isWrite: false)
            throw error
        }
    }

    private func send(_ request: URLRequest, token: AccessToken) async throws -> HTTPResponse {
        var authorized = request
        authorized.setValue("Bearer \(token.value)", forHTTPHeaderField: "Authorization")
        return try await performSend(authorized, using: transport)
    }
}
