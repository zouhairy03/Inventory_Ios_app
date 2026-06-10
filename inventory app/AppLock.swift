//
//  AppLock.swift
//  inventory app
//
//  Biometric (Face ID / Touch ID) lock with device-passcode fallback.
//  ⚠️ Add the key "NSFaceIDUsageDescription" to the app's Info with a short
//  reason, e.g. "Unlock your inventory with Face ID." (Required by iOS.)
//

import SwiftUI
import LocalAuthentication

@Observable
final class AppLock {
    static let enabledKey = "appLockEnabled"

    var isUnlocked = false
    var isAuthenticating = false
    var lastError: String?

    /// Whether the lock is turned on (mirrors the Settings toggle).
    var isEnabled: Bool {
        get { UserDefaults.standard.bool(forKey: Self.enabledKey) }
        set { UserDefaults.standard.set(newValue, forKey: Self.enabledKey) }
    }

    /// "Face ID", "Touch ID", or "passcode" — for button/labels.
    var biometryLabel: String {
        let ctx = LAContext()
        _ = ctx.canEvaluatePolicy(.deviceOwnerAuthentication, error: nil)
        switch ctx.biometryType {
        case .faceID:  return "Face ID"
        case .touchID: return "Touch ID"
        default:       return "passcode"
        }
    }

    var biometryIcon: String {
        let ctx = LAContext()
        _ = ctx.canEvaluatePolicy(.deviceOwnerAuthentication, error: nil)
        return ctx.biometryType == .touchID ? "touchid" : "faceid"
    }

    /// Re-lock (called when the app leaves the foreground).
    func lock() { if isEnabled { isUnlocked = false } else { isUnlocked = true } }

    func authenticate() {
        guard isEnabled else { isUnlocked = true; return }
        guard !isAuthenticating else { return }

        let ctx = LAContext()
        ctx.localizedFallbackTitle = "Use Passcode"
        var error: NSError?
        let policy: LAPolicy = .deviceOwnerAuthentication   // biometrics + passcode fallback

        // If the device has no biometrics or passcode set, don't lock the user out.
        guard ctx.canEvaluatePolicy(policy, error: &error) else {
            isUnlocked = true
            return
        }

        isAuthenticating = true
        ctx.evaluatePolicy(policy, localizedReason: "Unlock your inventory") { ok, err in
            DispatchQueue.main.async {
                self.isAuthenticating = false
                if ok {
                    withAnimation(.easeOut(duration: 0.25)) { self.isUnlocked = true }
                    self.lastError = nil
                    Haptics.success()
                } else {
                    self.lastError = "Couldn't verify. Tap to try again."
                }
            }
        }
    }
}

// MARK: - Gate

/// Wraps app content. When the lock is enabled and not yet unlocked, it shows
/// a cover and prompts for Face ID. Re-locks when the app is backgrounded.
struct LockGateView<Content: View>: View {
    @Environment(\.scenePhase) private var scenePhase
    @State private var lock = AppLock()
    @State private var didBackground = false
    @ViewBuilder var content: () -> Content

    var body: some View {
        ZStack {
            content()
                .environment(lock)

            if lock.isEnabled && !lock.isUnlocked {
                lockScreen.transition(.opacity)
            }
        }
        .onAppear {
            lock.lock()
            if lock.isEnabled && !lock.isUnlocked { lock.authenticate() }
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .background:
                didBackground = true
                lock.lock()
            case .active:
                // Only re-prompt if we actually left the app — this avoids
                // re-triggering when the Face ID sheet itself dips us to .inactive.
                if didBackground {
                    didBackground = false
                    if lock.isEnabled && !lock.isUnlocked { lock.authenticate() }
                }
            default:
                break
            }
        }
    }

    private var lockScreen: some View {
        ZStack {
            Theme.brand.ignoresSafeArea()

            VStack(spacing: 22) {
                Spacer()

                Image(systemName: lock.biometryIcon)
                    .font(.system(size: 56, weight: .semibold))
                    .foregroundStyle(.white)

                VStack(spacing: 6) {
                    Text("lock.locked".loc)
                        .font(.title2.bold())
                        .foregroundStyle(.white)
                    Text(String(format: "lock.unlockWith".loc, lock.biometryLabel))
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.85))
                }

                if let err = lock.lastError {
                    Text(err)
                        .font(.footnote)
                        .foregroundStyle(.white.opacity(0.9))
                }

                Spacer()

                Button {
                    Haptics.tap()
                    lock.authenticate()
                } label: {
                    HStack(spacing: 8) {
                        if lock.isAuthenticating {
                            ProgressView().tint(Theme.accent)
                        } else {
                            Image(systemName: lock.biometryIcon)
                        }
                        Text(lock.isAuthenticating ? "Verifying…" : "Unlock")
                            .fontWeight(.semibold)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                    .background(.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .foregroundStyle(Theme.accent)
                }
                .disabled(lock.isAuthenticating)
                .padding(.horizontal, 32)
                .padding(.bottom, 40)
            }
        }
    }
}
