#if SWIFT_PACKAGE
@testable import KoreanInkCore
#else
@testable import KoreanInk
#endif

import Foundation
import Testing

@MainActor
@Suite struct AppSettingsTests {
    private let suiteName = "com.koreanink.tests.\(UUID().uuidString)"
    private let keychain = KeychainStore(service: "com.koreanink.tests.\(UUID().uuidString)")

    private var defaults: UserDefaults { UserDefaults(suiteName: suiteName)! }

    private func makeSettings() -> AppSettings {
        AppSettings(defaults: defaults, keychain: keychain)
    }

    private func cleanUp() {
        try? keychain.deleteAPIKey()
        defaults.removePersistentDomain(forName: suiteName)
    }

    @Test func persistsKeyModelAndAutoSubmitAcrossInstances() throws {
        defer { cleanUp() }

        let settings = makeSettings()
        #expect(settings.autoSubmit)
        #expect(!settings.model.isEmpty)

        try settings.save(apiKey: "  sk-saved \n", model: " gpt-5.6-luna ", autoSubmit: false)
        #expect(settings.apiKey == "sk-saved")
        #expect(settings.model == "gpt-5.6-luna")
        #expect(!settings.autoSubmit)
        #expect(try keychain.readAPIKey() == "sk-saved")

        let reloaded = makeSettings()
        #expect(reloaded.apiKey == "sk-saved")
        #expect(reloaded.model == "gpt-5.6-luna")
        #expect(!reloaded.autoSubmit)
    }

    @Test func rejectsEmptyModelWithoutChangingAnything() throws {
        defer { cleanUp() }

        let settings = makeSettings()
        try settings.save(apiKey: "sk-keep", model: "gpt-5.6-terra", autoSubmit: true)

        #expect(throws: SettingsError.self) {
            try settings.save(apiKey: "sk-other", model: "   ", autoSubmit: false)
        }
        #expect(settings.apiKey == "sk-keep")
        #expect(settings.model == "gpt-5.6-terra")
        #expect(settings.autoSubmit)
        #expect(try keychain.readAPIKey() == "sk-keep")
    }

    @Test func savingEmptyKeyRemovesStoredKey() throws {
        defer { cleanUp() }

        let settings = makeSettings()
        let bundledKey = settings.apiKey
        try settings.save(apiKey: "sk-temporary", model: "gpt-5.6-sol", autoSubmit: true)

        try settings.save(apiKey: "", model: "gpt-5.6-sol", autoSubmit: true)
        #expect(try keychain.readAPIKey() == nil)
        #expect(settings.apiKey == bundledKey)
    }

    @Test func clearStoredAPIKeyFallsBackToBundledKey() throws {
        defer { cleanUp() }

        let settings = makeSettings()
        let bundledKey = settings.apiKey
        try settings.save(apiKey: "sk-temporary", model: "gpt-5.6-sol", autoSubmit: true)

        try settings.clearStoredAPIKey()
        #expect(try keychain.readAPIKey() == nil)
        #expect(settings.apiKey == bundledKey)
    }

    @Test func safetyIdentifierIsStableLowercaseUUID() {
        defer { cleanUp() }

        let identifier = makeSettings().safetyIdentifier
        #expect(UUID(uuidString: identifier) != nil)
        #expect(identifier == identifier.lowercased())
        #expect(makeSettings().safetyIdentifier == identifier)
    }
}
