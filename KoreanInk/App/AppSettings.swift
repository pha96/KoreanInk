import Foundation
import Combine

@MainActor
final class AppSettings: ObservableObject {
    static let modelPresets = [
        "gpt-5.6-sol",
        "gpt-5.6-terra",
        "gpt-5.6-luna"
    ]

    @Published private(set) var apiKey: String
    @Published private(set) var model: String
    @Published private(set) var autoSubmit: Bool

    let safetyIdentifier: String

    private let defaults: UserDefaults
    private let keychain: KeychainStore
    private let bundledAPIKey: String

    private enum Keys {
        static let model = "openai.model"
        static let autoSubmit = "workspace.autoSubmit"
        static let safetyIdentifier = "openai.safetyIdentifier"
    }

    init(defaults: UserDefaults = .standard, keychain: KeychainStore = KeychainStore()) {
        self.defaults = defaults
        self.keychain = keychain

        let bundleKey = Self.validBundleValue(for: "OPENAI_API_KEY") ?? ""
        bundledAPIKey = bundleKey
        apiKey = (try? keychain.readAPIKey()) ?? bundleKey

        let bundledModel = Self.validBundleValue(for: "OPENAI_MODEL")
        model = defaults.string(forKey: Keys.model)
            ?? bundledModel
            ?? "gpt-5.6-sol"

        autoSubmit = defaults.object(forKey: Keys.autoSubmit) as? Bool ?? true

        if let existing = defaults.string(forKey: Keys.safetyIdentifier), !existing.isEmpty {
            safetyIdentifier = existing
        } else {
            let identifier = UUID().uuidString.lowercased()
            defaults.set(identifier, forKey: Keys.safetyIdentifier)
            safetyIdentifier = identifier
        }
    }

    func save(apiKey newAPIKey: String, model newModel: String, autoSubmit newAutoSubmit: Bool) throws {
        let cleanKey = newAPIKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanModel = newModel.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !cleanModel.isEmpty else {
            throw SettingsError.emptyModel
        }

        // Keep the Keychain empty when the field still shows the key bundled from .env,
        // so a later `make configure` with a new key is not shadowed by a stale copy.
        if cleanKey.isEmpty || cleanKey == bundledAPIKey {
            try keychain.deleteAPIKey()
            apiKey = bundledAPIKey
        } else {
            try keychain.saveAPIKey(cleanKey)
            apiKey = cleanKey
        }

        model = cleanModel
        autoSubmit = newAutoSubmit
        defaults.set(cleanModel, forKey: Keys.model)
        defaults.set(newAutoSubmit, forKey: Keys.autoSubmit)
    }

    func clearStoredAPIKey() throws {
        try keychain.deleteAPIKey()
        apiKey = bundledAPIKey
    }

    private static func validBundleValue(for key: String) -> String? {
        guard let rawValue = Bundle.main.object(forInfoDictionaryKey: key) as? String else {
            return nil
        }
        let value = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty,
              !value.hasPrefix("$("),
              !value.contains("replace-with") else {
            return nil
        }
        return value
    }
}

enum SettingsError: LocalizedError {
    case emptyModel

    var errorDescription: String? {
        switch self {
        case .emptyModel:
            return "Tên model không được để trống."
        }
    }
}

