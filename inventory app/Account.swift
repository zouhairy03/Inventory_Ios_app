//
//  Account.swift
//  inventory app
//
//  A fully local account: name + password stored on-device (the password is
//  salted and SHA-256 hashed, never kept in plaintext). No server, no network.
//  After first signup, the user logs in with their password OR Face ID.
//
//  This is intentionally local-only — it gates access on this device. It is not
//  cloud identity; there are no Google/Apple accounts behind it.
//

import SwiftUI
import Foundation
import CryptoKit
import Observation

// MARK: - Stored profile

private struct StoredAccount: Codable {
    var name: String
    var salt: String          // random per-account
    var hash: String          // SHA256(salt + password)
    var createdAt: Date
}

@Observable
final class AccountManager {

    /// True once the user has logged in this session (gates the app).
    var isLoggedIn = false

    /// Convenience: does an account exist yet? Decides Login vs Signup screen.
    var hasAccount: Bool { stored != nil }

    /// The signed-up name (for greetings); empty if none.
    var name: String { stored?.name ?? "" }

    private static let key = "localAccount.v1"

    private var stored: StoredAccount? {
        get {
            guard let data = UserDefaults.standard.data(forKey: Self.key) else { return nil }
            return try? JSONDecoder().decode(StoredAccount.self, from: data)
        }
        set {
            if let v = newValue, let data = try? JSONEncoder().encode(v) {
                UserDefaults.standard.set(data, forKey: Self.key)
            } else {
                UserDefaults.standard.removeObject(forKey: Self.key)
            }
        }
    }

    // MARK: Hashing

    private func makeSalt() -> String {
        var bytes = [UInt8](repeating: 0, count: 16)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        return Data(bytes).base64EncodedString()
    }

    private func hash(_ password: String, salt: String) -> String {
        let digest = SHA256.hash(data: Data((salt + password).utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    // MARK: Actions

    /// Create the local account. Returns an error message, or nil on success.
    @discardableResult
    func signUp(name: String, password: String) -> String? {
        let trimmedName = name.trimmingCharacters(in: .whitespaces)
        guard trimmedName.count >= 2 else { return "Please enter your name." }
        guard password.count >= 4 else { return "Password must be at least 4 characters." }

        let salt = makeSalt()
        stored = StoredAccount(name: trimmedName,
                               salt: salt,
                               hash: hash(password, salt: salt),
                               createdAt: Date())
        isLoggedIn = true
        Haptics.success()
        return nil
    }

    /// Verify password against the stored hash. Returns an error message, or nil on success.
    @discardableResult
    func logIn(password: String) -> String? {
        guard let acct = stored else { return "No account found. Please sign up." }
        guard hash(password, salt: acct.salt) == acct.hash else {
            return "Incorrect password."
        }
        isLoggedIn = true
        Haptics.success()
        return nil
    }

    /// Mark the session authenticated (used after a successful Face ID unlock).
    func grantSession() {
        isLoggedIn = true
    }

    /// Change the password after verifying the current one.
    /// Returns an error message, or nil on success.
    @discardableResult
    func changePassword(current: String, new: String) -> String? {
        guard let acct = stored else { return "No account found." }
        guard hash(current, salt: acct.salt) == acct.hash else {
            return "Current password is incorrect."
        }
        guard new.count >= 4 else { return "New password must be at least 4 characters." }
        let salt = makeSalt()
        stored = StoredAccount(name: acct.name,
                               salt: salt,
                               hash: hash(new, salt: salt),
                               createdAt: acct.createdAt)
        Haptics.success()
        return nil
    }

    func logOut() {
        isLoggedIn = false
    }

    /// Wipe the account entirely (used by a "remove account" action).
    func deleteAccount() {
        stored = nil
        isLoggedIn = false
    }
}
