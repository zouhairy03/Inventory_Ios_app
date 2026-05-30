//
//  Notifications.swift
//  inventory app
//
//  Local low-stock / out-of-stock alerts. Fired by InventoryStore only when a
//  product's status gets worse, so the user isn't spammed on every sale.
//

import SwiftUI
import UserNotifications

enum NotificationManager {
    static let enabledKey = "lowStockAlertsEnabled"

    @discardableResult
    static func requestAuthorization() async -> Bool {
        let center = UNUserNotificationCenter.current()
        return (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }

    static func authorizationStatus() async -> UNAuthorizationStatus {
        await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
    }

    /// Post an alert when an item has dropped to/below its threshold.
    static func notifyLowStock(_ item: InventoryItem) {
        guard UserDefaults.standard.bool(forKey: enabledKey) else { return }

        let content = UNMutableNotificationContent()
        if item.quantity <= 0 {
            content.title = "Out of stock"
            content.body  = "\(item.name) is out of stock."
        } else {
            content.title = "Low stock"
            content.body  = "\(item.name) — only \(item.quantity) left (alert set at \(item.lowStockThreshold))."
        }
        content.sound = .default

        // One pending alert per product; re-firing replaces the previous one.
        let request = UNNotificationRequest(identifier: "lowstock-\(item.id.uuidString)",
                                            content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request)
    }
}

/// Lets low-stock banners appear even while the app is in the foreground.
final class NotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationDelegate()

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification) async
        -> UNNotificationPresentationOptions {
        [.banner, .sound, .list]
    }
}
