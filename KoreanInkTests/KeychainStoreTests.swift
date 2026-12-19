#if SWIFT_PACKAGE
@testable import KoreanInkCore
#else
@testable import KoreanInk
#endif

import Foundation
import Testing

@Suite struct KeychainStoreTests {
    /// Mỗi test dùng một service riêng để không đụng tới key thật của app.
    private let store = KeychainStore(service: "com.koreanink.tests.\(UUID().uuidString)")

    @Test func savesReadsOverwritesAndDeletes() throws {
        defer { try? store.deleteAPIKey() }

        #expect(try store.readAPIKey() == nil)

        try store.saveAPIKey("sk-first")
        #expect(try store.readAPIKey() == "sk-first")

        try store.saveAPIKey("sk-second-한글")
        #expect(try store.readAPIKey() == "sk-second-한글")

        try store.deleteAPIKey()
        #expect(try store.readAPIKey() == nil)
    }

    @Test func deletingMissingKeyDoesNotThrow() throws {
        try store.deleteAPIKey()
        try store.deleteAPIKey()
    }

    @Test func servicesAreIsolated() throws {
        let other = KeychainStore(service: "com.koreanink.tests.\(UUID().uuidString)")
        defer {
            try? store.deleteAPIKey()
            try? other.deleteAPIKey()
        }

        try store.saveAPIKey("sk-mine")
        #expect(try other.readAPIKey() == nil)
    }
}
