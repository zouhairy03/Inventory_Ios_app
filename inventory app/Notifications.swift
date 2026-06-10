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
            content.body  = "\(item.name) — only \(item.formattedQuantity) \(item.unit.labelKey.loc) left (alert set at \(InventoryItem.formatQty(item.lowStockThreshold, unit: item.unit)))."
        }
        content.sound = .default

        // One pending alert per product; re-firing replaces the previous one.
        let request = UNNotificationRequest(identifier: "lowstock-\(item.id.uuidString)",
                                            content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request)
    }

    // MARK: - Loan reminders

    private static func dueSoonID(_ id: UUID) -> String { "loan-soon-\(id.uuidString)" }
    private static func overdueID(_ id: UUID) -> String { "loan-over-\(id.uuidString)" }

    /// Schedule (or reschedule) reminders for one loan: one the morning before
    /// the due date, and one on the due date itself. Settled loans get cleared.
    static func scheduleLoanReminders(_ loan: Loan) {
        let center = UNUserNotificationCenter.current()
        // Always clear existing first so edits/payments don't stack duplicates.
        center.removePendingNotificationRequests(withIdentifiers: [dueSoonID(loan.id), overdueID(loan.id)])

        guard UserDefaults.standard.bool(forKey: enabledKey) else { return }
        guard !loan.isSettled else { return }   // nothing to remind about

        let cal = Calendar.current
        let who = loan.person.isEmpty ? "—" : loan.person
        let amount = Int(loan.remaining)
        let isOwedToMe = loan.direction == .theyOweMe

        // 1) Due-soon: 9am the day before the due date (only if in the future).
        if let dayBefore = cal.date(byAdding: .day, value: -1, to: loan.dueDate),
           let fireDate = cal.date(bySettingHour: 9, minute: 0, second: 0, of: dayBefore),
           fireDate > Date() {
            let content = UNMutableNotificationContent()
            content.title = "loan.notif.dueSoonTitle".loc
            content.body = isOwedToMe
                ? String(format: "loan.notif.dueSoonOwed".loc, who, "\(amount) \(Loc.currency)")
                : String(format: "loan.notif.dueSoonOwe".loc, who, "\(amount) \(Loc.currency)")
            content.sound = .default
            let comps = cal.dateComponents([.year, .month, .day, .hour, .minute], from: fireDate)
            let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
            center.add(UNNotificationRequest(identifier: dueSoonID(loan.id), content: content, trigger: trigger))
        }

        // 2) Overdue: 9am on the due date (only if in the future).
        if let fireDate = cal.date(bySettingHour: 9, minute: 0, second: 0, of: loan.dueDate),
           fireDate > Date() {
            let content = UNMutableNotificationContent()
            content.title = "loan.notif.overdueTitle".loc
            content.body = isOwedToMe
                ? String(format: "loan.notif.overdueOwed".loc, who, "\(amount) \(Loc.currency)")
                : String(format: "loan.notif.overdueOwe".loc, who, "\(amount) \(Loc.currency)")
            content.sound = .default
            let comps = cal.dateComponents([.year, .month, .day, .hour, .minute], from: fireDate)
            let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
            center.add(UNNotificationRequest(identifier: overdueID(loan.id), content: content, trigger: trigger))
        }
    }

    /// Remove a loan's pending reminders (on delete or full payment).
    static func cancelLoanReminders(_ id: UUID) {
        UNUserNotificationCenter.current()
            .removePendingNotificationRequests(withIdentifiers: [dueSoonID(id), overdueID(id)])
    }

    /// Reschedule reminders for all loans (e.g. after enabling notifications).
    static func rescheduleAllLoans(_ loans: [Loan]) {
        for loan in loans { scheduleLoanReminders(loan) }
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
