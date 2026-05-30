//
//  WidgetShared.swift
//  inventory app
//
//  ⚠️ TARGET MEMBERSHIP: add this ONE file to BOTH targets — the main app
//  AND the widget extension (File Inspector ▸ Target Membership, tick both).
//  It is the only thing the two processes share.
//

import Foundation
#if canImport(WidgetKit)
import WidgetKit
#endif

// MARK: - App Group

enum AppGroup {
    /// ⚠️ Must EXACTLY match the App Group you enable under
    /// Signing & Capabilities on BOTH targets. Rename here if you use another.
    static let id = "group.com.zouhair.inventoryapp"

    static var defaults: UserDefaults? { UserDefaults(suiteName: id) }
}

// MARK: - Deep links (widget → app)

enum DeepLink {
    /// ⚠️ Register this scheme on the app target: Info ▸ URL Types ▸ URL Schemes = "inventoryapp".
    static let scheme = "inventoryapp"
    static let scan = URL(string: "\(scheme)://scan")!
    static let open = URL(string: "\(scheme)://open")!
}

// MARK: - Snapshot shared with the widget

/// A tiny summary the app writes after every change and the widget reads.
struct WidgetSnapshot: Codable {
    var takings: Double = 0      // today's sales revenue (MAD)
    var salesCount: Int = 0      // number of sales today
    var lowCount: Int = 0        // low-stock products
    var outCount: Int = 0        // out-of-stock products
    var updated: Date = .distantPast

    static let key = "widgetSnapshot"
    static var empty: WidgetSnapshot { WidgetSnapshot() }

    /// Takings/sales only count if the snapshot was written today; otherwise
    /// it's a new day and the widget should show zero until the app refreshes.
    var takingsToday: Double { Calendar.current.isDateInToday(updated) ? takings : 0 }
    var salesToday: Int { Calendar.current.isDateInToday(updated) ? salesCount : 0 }
}

// MARK: - Bridge (read in widget, write in app)

enum WidgetBridge {
    static func write(_ snap: WidgetSnapshot) {
        guard let d = AppGroup.defaults,
              let data = try? JSONEncoder().encode(snap) else { return }
        d.set(data, forKey: WidgetSnapshot.key)
        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadAllTimelines()
        #endif
    }

    static func read() -> WidgetSnapshot {
        guard let d = AppGroup.defaults,
              let data = d.data(forKey: WidgetSnapshot.key),
              let snap = try? JSONDecoder().decode(WidgetSnapshot.self, from: data)
        else { return .empty }
        return snap
    }
}
