//
//  AIKeyStore.swift
//  inventory app
//
//  Securely stores the user's AI API key in the iOS Keychain (never in code,
//  UserDefaults, or the backup). The key stays on this device only.
//

import Foundation
import Security
import Observation

@Observable
final class AIKeyStore {
    private let service = "com.zouhair.inventoryapp.ai"
    private let account = "anthropic-api-key"

    /// Whether a key is currently saved.
    var hasKey: Bool { (key?.isEmpty == false) }

    /// Published mirror so SwiftUI updates when the key changes.
    private(set) var keyPresent: Bool = false

    init() { keyPresent = hasKey }

    /// Read the stored key (nil if none).
    var key: String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data,
              let str = String(data: data, encoding: .utf8) else { return nil }
        return str
    }

    /// Save (or replace) the key.
    func save(_ newKey: String) {
        let trimmed = newKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let data = trimmed.data(using: .utf8) else { return }

        // Delete any existing, then add fresh.
        delete(silent: true)
        let attrs: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        ]
        SecItemAdd(attrs as CFDictionary, nil)
        keyPresent = hasKey
    }

    /// Remove the stored key.
    func delete(silent: Bool = false) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)
        if !silent { keyPresent = hasKey }
    }
}
