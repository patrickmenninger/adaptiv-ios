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

    public init(
        configuration: AdaptivConfiguration,
        auth: AuthClient,
        transport: any HTTPTransport = URLSessionTransport()
    ) {
        self.configuration = configuration
        self.auth = auth
        self.transport = transport
    }

    public func get<Response: Decodable & Sendable>(
        _ path: String, query: [URLQueryItem] = [], as type: Response.Type = Response.self
    ) async throws -> Response {
        let url = try makeURL(base: configuration.apiBaseURL, path: path, query: query)
        return try await perform(URLRequest(url: url), as: type)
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

    private func perform<Response: Decodable & Sendable>(
        _ request: URLRequest, as type: Response.Type
    ) async throws -> Response {
        let token = try await auth.accessToken()
        var response = try await send(request, token: token)
        if response.status == 401 {
            let fresh = try await auth.accessToken(afterRejectionOf: token)
            response = try await send(request, token: fresh)
        }
        guard (200..<300).contains(response.status) else { throw APIError.from(response) }
        do {
            return try JSONDecoder().decode(type, from: response.data)
        } catch {
            throw APIError.decodingFailure(error, type: type)
        }
    }

    private func send(_ request: URLRequest, token: AccessToken) async throws -> HTTPResponse {
        var authorized = request
        authorized.setValue("Bearer \(token.value)", forHTTPHeaderField: "Authorization")
        return try await performSend(authorized, using: transport)
    }
}
