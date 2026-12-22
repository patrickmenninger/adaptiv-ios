#if canImport(Security)
import Foundation
import Security
import Testing

@testable import AdaptivKit

/// False only where this process has no usable Keychain. Any other failure lets the tests run
/// and fail.
private func keychainIsAvailable() -> Bool {
    let store = KeychainSessionStore(service: "AdaptivKit.probe.\(UUID().uuidString)")
    do {
        try store.save(session())
        try store.clear()
    } catch SessionStoreError.keychain(let status) {
        // -25294 is errSecNoSuchKeychain.
        return ![errSecMissingEntitlement, errSecInteractionNotAllowed, -25294].contains(status)
    } catch {
        return true
    }
    return true
}

@Suite(.enabled(if: keychainIsAvailable(), "The Keychain is not available to this test process"))
struct KeychainSessionStoreTests {
    @Test func savesUpdatesAndClears() throws {
        let store = KeychainSessionStore(service: "AdaptivKit.tests.\(UUID().uuidString)")
        defer { try? store.clear() }
        #expect(try store.load() == nil)
        try store.clear()
        try store.save(session(1))
        #expect(try store.load() == session(1))
        try store.save(session(2))
        #expect(try store.load() == session(2))
        try store.clear()
        #expect(try store.load() == nil)
    }
}
#endif
