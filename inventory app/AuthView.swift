//
//  AuthView.swift
//  inventory app
//
//  Login / Signup gate shown before the app when no session is active.
//  - First launch (no account): shows Sign Up.
//  - Returning (account exists): shows Log In, with a Face ID button.
//  Apple / Google buttons are shown for completeness but explain that they
//  require the cloud version (local accounts can't use external identity).
//

import SwiftUI

struct AuthView: View {
    @Environment(AccountManager.self) private var account

    @State private var mode: Mode = .login
    @State private var name = ""
    @State private var password = ""
    @State private var confirm = ""
    @State private var error: String?
    @State private var showProviderNote = false
    @State private var providerName = ""

    enum Mode { case login, signup }

    var body: some View {
        ZStack {
            Theme.brand.ignoresSafeArea()

            ScrollView {
                VStack(spacing: 22) {
                    Spacer(minLength: 40)
                    header
                    card
                    Spacer(minLength: 20)
                }
                .padding(.horizontal, 28)
                .frame(maxWidth: .infinity)
            }
        }
        .onAppear {
            // Returning users start on Login; brand-new users on Signup.
            mode = account.hasAccount ? .login : .signup
            // Offer Face ID immediately for returning users.
            if account.hasAccount && Biometrics.isAvailable {
                faceIDLogin()
            }
        }
    }

    // MARK: Header

    private var header: some View {
        VStack(spacing: 14) {
            Image(systemName: "shippingbox.fill")
                .font(.system(size: 44, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 84, height: 84)
                .background(.white.opacity(0.18), in: RoundedRectangle(cornerRadius: 22, style: .continuous))

            Text(mode == .signup ? "auth.createAccount".loc : "auth.welcomeBack".loc)
                .font(.title.bold())
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)

            Text(mode == .signup ? "auth.signupSubtitle".loc : "auth.loginSubtitle".loc)
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.85))
                .multilineTextAlignment(.center)
        }
    }

    // MARK: Card

    private var card: some View {
        VStack(spacing: 14) {
            if mode == .signup {
                field(icon: "person.fill", placeholder: "auth.name".loc, text: $name)
            }
            secureField(icon: "lock.fill", placeholder: "auth.password".loc, text: $password)
            if mode == .signup {
                secureField(icon: "lock.fill", placeholder: "auth.confirmPassword".loc, text: $confirm)
            }

            if let error {
                Text(error)
                    .font(.footnote)
                    .foregroundStyle(Color(hex: "EF4444"))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            primaryButton

            if mode == .login && account.hasAccount && Biometrics.isAvailable {
                faceIDButton
            }

            dividerRow

            providerButtons

            switchModeRow
        }
        .padding(20)
        .background(Color(.systemBackground), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .shadow(color: .black.opacity(0.15), radius: 20, y: 10)
    }

    // MARK: Fields

    private func field(icon: String, placeholder: String, text: Binding<String>) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon).foregroundStyle(.secondary).frame(width: 20)
            TextField(placeholder, text: text)
                .textInputAutocapitalization(.words)
                .autocorrectionDisabled()
        }
        .padding(14)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func secureField(icon: String, placeholder: String, text: Binding<String>) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon).foregroundStyle(.secondary).frame(width: 20)
            SecureField(placeholder, text: text)
        }
        .padding(14)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    // MARK: Buttons

    private var primaryButton: some View {
        Button {
            submit()
        } label: {
            Text(mode == .signup ? "auth.signUp".loc : "auth.logIn".loc)
                .fontWeight(.semibold)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 15)
                .background(Theme.brand, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .foregroundStyle(.white)
        }
        .buttonStyle(PressableStyle())
    }

    private var faceIDButton: some View {
        Button {
            faceIDLogin()
        } label: {
            HStack(spacing: 8) {
                Image(systemName: Biometrics.icon)
                Text(String(format: "auth.continueWith".loc, Biometrics.label))
                    .fontWeight(.semibold)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 15)
            .background(Theme.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .foregroundStyle(Theme.accent)
        }
        .buttonStyle(PressableStyle())
    }

    private var dividerRow: some View {
        HStack(spacing: 10) {
            Rectangle().fill(Color.secondary.opacity(0.3)).frame(height: 1)
            Text("auth.or".loc).font(.caption).foregroundStyle(.secondary)
            Rectangle().fill(Color.secondary.opacity(0.3)).frame(height: 1)
        }
    }

    private var providerButtons: some View {
        VStack(spacing: 10) {
            providerButton(title: String(format: "auth.continueWith".loc, "Apple"),
                           icon: "apple.logo", bg: .black, fg: .white) {
                providerName = "Apple"; showProviderNote = true
            }
            providerButton(title: String(format: "auth.continueWith".loc, "Google"),
                           icon: "g.circle.fill", bg: Color(.secondarySystemBackground), fg: .primary) {
                providerName = "Google"; showProviderNote = true
            }

            if showProviderNote {
                Text(String(format: "auth.providerNote".loc, providerName))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .transition(.opacity)
            }
        }
    }

    private func providerButton(title: String, icon: String, bg: Color, fg: Color,
                                action: @escaping () -> Void) -> some View {
        Button {
            withAnimation { action() }
            Haptics.tap()
        } label: {
            HStack(spacing: 8) {
                Image(systemName: icon)
                Text(title).fontWeight(.medium)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(bg, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .foregroundStyle(fg)
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Color.secondary.opacity(0.18), lineWidth: 1)
            )
        }
        .buttonStyle(PressableStyle())
    }

    private var switchModeRow: some View {
        HStack(spacing: 4) {
            Text(mode == .signup ? "auth.haveAccount".loc : "auth.noAccount".loc)
                .foregroundStyle(.secondary)
            Button(mode == .signup ? "auth.logIn".loc : "auth.signUp".loc) {
                withAnimation {
                    mode = (mode == .signup) ? .login : .signup
                    error = nil
                }
            }
            .fontWeight(.semibold)
            .foregroundStyle(Theme.accent)
        }
        .font(.footnote)
        .padding(.top, 2)
    }

    // MARK: Actions

    private func submit() {
        error = nil
        if mode == .signup {
            guard password == confirm else { error = "auth.passwordsMismatch".loc; return }
            if let e = account.signUp(name: name, password: password) { error = e }
        } else {
            if let e = account.logIn(password: password) { error = e }
        }
    }

    private func faceIDLogin() {
        Biometrics.authenticate(reason: "auth.faceIDReason".loc) { ok in
            if ok { account.grantSession() }
        }
    }
}

#Preview {
    AuthView()
        .environment(AccountManager())
}
