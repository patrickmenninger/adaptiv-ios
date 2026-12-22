import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public struct HTTPResponse: Sendable {
    public let status: Int
    public let data: Data

    public init(status: Int, data: Data) {
        self.status = status
        self.data = data
    }
}

/// Sends one request once. Implementations must not retry.
public protocol HTTPTransport: Sendable {
    func send(_ request: URLRequest) async throws -> HTTPResponse
}

/// `URLSession` without any on-disk or in-memory HTTP cache, cookies or stored credentials.
public struct URLSessionTransport: HTTPTransport {
    private let session: URLSession

    /// - Parameter protocolClasses: `URLProtocol` classes that are asked before the system's own, for
    ///   tests that must not reach a network.
    public init(timeout: TimeInterval = 30, protocolClasses: [AnyClass] = []) {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.urlCredentialStorage = nil
        configuration.timeoutIntervalForRequest = timeout
        configuration.timeoutIntervalForResource = timeout * 2
        if !protocolClasses.isEmpty {
            configuration.protocolClasses = protocolClasses + (configuration.protocolClasses ?? [])
        }
        session = URLSession(configuration: configuration)
    }

    public func send(_ request: URLRequest) async throws -> HTTPResponse {
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        return HTTPResponse(status: http.statusCode, data: data)
    }
}

/// Sends through a transport and turns its failures into `APIError.network` or `CancellationError`.
func performSend(_ request: URLRequest, using transport: any HTTPTransport) async throws -> HTTPResponse {
    try Task.checkCancellation()
    do {
        return try await transport.send(request)
    } catch is CancellationError {
        throw CancellationError()
    } catch {
        let underlying = error as NSError
        if underlying.domain == NSURLErrorDomain, underlying.code == NSURLErrorCancelled {
            throw CancellationError()
        }
        if let urlError = error as? URLError {
            if urlError.code == .cancelled { throw CancellationError() }
            throw APIError.network(code: urlError.code.rawValue)
        }
        throw APIError.network(code: underlying.code)
    }
}

/// Appends `path` to the path `base` already has, and encodes every query name and value strictly
/// (so `+`, `&` and `=` inside a value arrive unchanged).
func makeURL(base: URL, path: String, query: [URLQueryItem] = []) throws -> URL {
    guard var components = URLComponents(url: base, resolvingAgainstBaseURL: true) else {
        throw APIError.network(code: URLError.Code.badURL.rawValue)
    }
    var prefix = components.percentEncodedPath
    while prefix.hasSuffix("/") { prefix.removeLast() }
    let route = String(path.drop(while: { $0 == "/" }))
    guard let encodedRoute = route.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) else {
        throw APIError.network(code: URLError.Code.badURL.rawValue)
    }
    components.percentEncodedPath = prefix + "/" + encodedRoute
    if !query.isEmpty {
        let unreserved = CharacterSet(
            charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        func encode(_ text: String) -> String {
            text.addingPercentEncoding(withAllowedCharacters: unreserved) ?? ""
        }
        components.percentEncodedQuery = query
            .map { "\(encode($0.name))=\(encode($0.value ?? ""))" }
            .joined(separator: "&")
    }
    guard let url = components.url else {
        throw APIError.network(code: URLError.Code.badURL.rawValue)
    }
    return url
}
