//
//  Biometrics.swift
//  inventory app
//
//  A small Face ID / Touch ID helper for the login screen, separate from the
//  in-app AppLock gate. Returns success/failure via a completion handler.
//  ⚠️ Needs NSFaceIDUsageDescription in the app's Info (already required by AppLock).
//

import Foundation
import LocalAuthentication

enum Biometrics {

    /// "Face ID", "Touch ID", or "passcode".
    static var label: String {
        let ctx = LAContext()
        _ = ctx.canEvaluatePolicy(.deviceOwnerAuthentication, error: nil)
        switch ctx.biometryType {
        case .faceID:  return "Face ID"
        case .touchID: return "Touch ID"
        default:       return "passcode"
        }
    }

    static var icon: String {
        let ctx = LAContext()
        _ = ctx.canEvaluatePolicy(.deviceOwnerAuthentication, error: nil)
        return ctx.biometryType == .touchID ? "touchid" : "faceid"
    }

    /// Is any biometric/passcode auth available on this device?
    static var isAvailable: Bool {
        LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: nil)
    }

    /// Prompt for biometrics (with passcode fallback). Calls back on the main thread.
    static func authenticate(reason: String, completion: @escaping (Bool) -> Void) {
        let ctx = LAContext()
        ctx.localizedFallbackTitle = "Use Passcode"
        var error: NSError?
        let policy: LAPolicy = .deviceOwnerAuthentication

        guard ctx.canEvaluatePolicy(policy, error: &error) else {
            DispatchQueue.main.async { completion(false) }
            return
        }
        ctx.evaluatePolicy(policy, localizedReason: reason) { ok, _ in
            DispatchQueue.main.async { completion(ok) }
        }
    }
}
