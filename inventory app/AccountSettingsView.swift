//
//  AccountSettingsView.swift
//  inventory app
//
//  Account management, pushed from the Settings menu: shows who's signed in,
//  lets the user change their password, log out, or delete the local account.
//

import SwiftUI

struct AccountSettingsView: View {
    @Environment(AccountManager.self) private var account

    @State private var current = ""
    @State private var newPass = ""
    @State private var confirmPass = ""
    @State private var message: String?
    @State private var isError = false

    @State private var showLogOutConfirm = false
    @State private var showDeleteConfirm = false

    var body: some View {
        Form {
            // Who's signed in
            Section {
                HStack(spacing: 12) {
                    Image(systemName: "person.crop.circle.fill")
                        .font(.system(size: 38))
                        .foregroundStyle(Theme.accent)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("account.signedInAs".loc)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text(account.name)
                            .font(.headline)
                    }
                }
                .padding(.vertical, 4)
            }

            // Change password
            Section {
                SecureField("account.currentPassword".loc, text: $current)
                SecureField("account.newPassword".loc, text: $newPass)
                SecureField("account.confirmNew".loc, text: $confirmPass)

                Button("account.update".loc) {
                    updatePassword()
                }
                .disabled(current.isEmpty || newPass.isEmpty || confirmPass.isEmpty)

                if let message {
                    Text(message)
                        .font(.caption)
                        .foregroundStyle(isError ? Color(hex: "EF4444") : Color(hex: "10B981"))
                }
            } header: {
                Text("account.changePassword".loc)
            }

            // Log out / delete
            Section {
                Button {
                    showLogOutConfirm = true
                } label: {
                    Label("account.logOut".loc, systemImage: "rectangle.portrait.and.arrow.right")
                }

                Button(role: .destructive) {
                    showDeleteConfirm = true
                } label: {
                    Label("account.deleteAccount".loc, systemImage: "person.crop.circle.badge.minus")
                }
            }
        }
        .navigationTitle("account.title".loc)
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog("account.logOutConfirm".loc,
                            isPresented: $showLogOutConfirm, titleVisibility: .visible) {
            Button("account.logOut".loc) { account.logOut() }
            Button("common.cancel".loc, role: .cancel) { }
        } message: {
            Text("account.logOutMessage".loc)
        }
        .confirmationDialog("account.deleteConfirm".loc,
                            isPresented: $showDeleteConfirm, titleVisibility: .visible) {
            Button("account.deleteAccount".loc, role: .destructive) { account.deleteAccount() }
            Button("common.cancel".loc, role: .cancel) { }
        } message: {
            Text("account.deleteMessage".loc)
        }
    }

    private func updatePassword() {
        message = nil
        guard newPass == confirmPass else {
            message = "auth.passwordsMismatch".loc; isError = true; return
        }
        if let err = account.changePassword(current: current, new: newPass) {
            message = err; isError = true
        } else {
            message = "account.updated".loc; isError = false
            current = ""; newPass = ""; confirmPass = ""
        }
    }
}

#Preview {
    NavigationStack {
        AccountSettingsView()
            .environment(AccountManager())
    }
}
