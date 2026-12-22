import Foundation
import Testing

@testable import AdaptivKit

#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Answers every request itself, so nothing reaches a network.
private final class TeapotProtocol: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { true }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func stopLoading() {}

    override func startLoading() {
        guard let url = request.url,
            let response = HTTPURLResponse(
                url: url, statusCode: 418, httpVersion: "HTTP/1.1", headerFields: nil)
        else { return }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data("tea".utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
}

@Test func transportAsksTheGivenProtocolClassesFirst() async throws {
    let transport = URLSessionTransport(timeout: 5, protocolClasses: [TeapotProtocol.self])
    let url = try #require(URL(string: "https://api.example.test/anything"))

    let response = try await transport.send(URLRequest(url: url))

    #expect(response.status == 418)
    #expect(response.data == Data("tea".utf8))
}
