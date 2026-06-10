//
//  inventory_appApp.swift
//  inventory app
//
//  Created by Zouhair Youssef on 28/5/2026.
//

import SwiftUI
import UserNotifications

@main
struct inventory_appApp: App {
    // A single source of truth shared across the whole app.
    @State private var store = InventoryStore()
    @State private var theme = ThemeManager()
    @State private var loc = LocalizationManager()
    @State private var account = AccountManager()
    @State private var receipts = ReceiptStore()
    @State private var expenses = ExpenseStore()
    @State private var loans = LoanStore()
    @State private var aiKey = AIKeyStore()

    init() {
        // Show low-stock banners even while the app is open.
        UNUserNotificationCenter.current().delegate = NotificationDelegate.shared
        // Seed the non-View accessor so currency/PDF code can localize too.
        Loc.shared = LocalizationManager()
    }

    var body: some Scene {
        WindowGroup {
            Group {
                if account.isLoggedIn {
                    LockGateView {
                        ContentView()
                            .environment(store)
                            .environment(theme)
                            .environment(loc)
                            .environment(receipts)
                            .environment(expenses)
                            .environment(loans)
                            .environment(aiKey)
                            .tint(theme.theme.accent)
                            .preferredColorScheme(theme.mode.colorScheme)
                            .environment(\.locale, loc.language.locale)
                            .environment(\.layoutDirection, loc.language.layoutDirection)
                            // Re-render the whole tree when language changes so every
                            // .loc lookup refreshes and RTL flips cleanly.
                            .id(loc.language.rawValue)
                            .onChange(of: loc.language) { _, newValue in
                                Loc.shared.language = newValue   // keep non-View accessor in sync
                            }
                    }
                    .environment(account)
                } else {
                    AuthView()
                        .environment(account)
                        .environment(theme)
                        .environment(loc)
                        .tint(theme.theme.accent)
                        .preferredColorScheme(theme.mode.colorScheme)
                        .environment(\.locale, loc.language.locale)
                        .environment(\.layoutDirection, loc.language.layoutDirection)
                        .id(loc.language.rawValue)
                }
            }
        }
    }
}
