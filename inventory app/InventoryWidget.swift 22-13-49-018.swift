//
//  InventoryWidget.swift
//  InventoryWidget (widget extension target)
//
//  ⚠️ TARGET MEMBERSHIP: this file belongs ONLY to the widget extension target.
//  It also needs WidgetShared.swift (shared with the app) on this target.
//  Do NOT add the app's other files here — the widget can't use InventoryStore.
//

import WidgetKit
import SwiftUI

// MARK: - Theme (self-contained; the widget can't see the app's Theme.swift)

private enum W {
    static let accent  = Color(red: 0x63/255, green: 0x66/255, blue: 0xF1/255) // 6366F1
    static let accent2 = Color(red: 0x8B/255, green: 0x5C/255, blue: 0xF6/255) // 8B5CF6
    static let green   = Color(red: 0x10/255, green: 0xB9/255, blue: 0x81/255) // 10B981
    static let amber   = Color(red: 0xF5/255, green: 0x9E/255, blue: 0x0B/255) // F59E0B
    static let red     = Color(red: 0xEF/255, green: 0x44/255, blue: 0x44/255) // EF4444

    static let brand = LinearGradient(colors: [accent, accent2],
                                      startPoint: .topLeading, endPoint: .bottomTrailing)

    static func money(_ v: Double) -> String {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.maximumFractionDigits = v >= 1000 ? 0 : 2
        let n = f.string(from: NSNumber(value: v)) ?? "0"
        return "\(n) MAD"
    }
}

// MARK: - Timeline

struct InventoryEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot
}

struct InventoryProvider: TimelineProvider {
    func placeholder(in context: Context) -> InventoryEntry {
        InventoryEntry(date: Date(), snapshot: WidgetSnapshot(takings: 1240, salesCount: 7,
                                                              lowCount: 3, outCount: 1, updated: Date()))
    }

    func getSnapshot(in context: Context, completion: @escaping (InventoryEntry) -> Void) {
        completion(InventoryEntry(date: Date(), snapshot: WidgetBridge.read()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<InventoryEntry>) -> Void) {
        let entry = InventoryEntry(date: Date(), snapshot: WidgetBridge.read())
        // Refresh after midnight so "today" rolls over even if the app stays closed.
        let tomorrow = Calendar.current.startOfDay(for: Date().addingTimeInterval(86_400))
        completion(Timeline(entries: [entry], policy: .after(tomorrow)))
    }
}

// MARK: - Views

struct InventoryWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: InventoryEntry

    var body: some View {
        switch family {
        case .systemSmall: smallView
        default:           mediumView
        }
    }

    private var snap: WidgetSnapshot { entry.snapshot }

    // Small: whole tile taps straight into the scanner.
    private var smallView: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Today", systemImage: "sun.max.fill")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)

            Text(W.money(snap.takingsToday))
                .font(.system(.title3, design: .rounded).weight(.bold))
                .minimumScaleFactor(0.6)
                .lineLimit(1)

            Text("\(snap.salesToday) sale\(snap.salesToday == 1 ? "" : "s")")
                .font(.caption2)
                .foregroundStyle(.secondary)

            Spacer(minLength: 0)

            HStack(spacing: 6) {
                countPill(value: snap.lowCount, label: "low", tint: W.amber)
                countPill(value: snap.outCount, label: "out", tint: W.red)
            }

            scanHint
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .widgetURL(DeepLink.scan)   // tap anywhere → open scanner
    }

    // Medium: stats on the left, a dedicated Scan button on the right.
    private var mediumView: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 8) {
                Label("Today's Takings", systemImage: "banknote.fill")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)

                Text(W.money(snap.takingsToday))
                    .font(.system(.title2, design: .rounded).weight(.bold))
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)

                Text("\(snap.salesToday) sale\(snap.salesToday == 1 ? "" : "s") today")
                    .font(.caption2)
                    .foregroundStyle(.secondary)

                Spacer(minLength: 0)

                HStack(spacing: 6) {
                    countPill(value: snap.lowCount, label: "low", tint: W.amber)
                    countPill(value: snap.outCount, label: "out", tint: W.red)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Link(destination: DeepLink.scan) {
                VStack(spacing: 8) {
                    Image(systemName: "barcode.viewfinder")
                        .font(.system(size: 30, weight: .semibold))
                    Text("Scan")
                        .font(.subheadline.weight(.bold))
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(W.brand, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
            .frame(width: 104)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .widgetURL(DeepLink.open)   // background tap → just open the app
    }

    private func countPill(value: Int, label: String, tint: Color) -> some View {
        HStack(spacing: 4) {
            Circle().fill(tint).frame(width: 7, height: 7)
            Text("\(value) \(label)")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.primary)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(tint.opacity(0.14), in: Capsule())
    }

    private var scanHint: some View {
        HStack(spacing: 4) {
            Image(systemName: "barcode.viewfinder")
            Text("Tap to scan")
        }
        .font(.caption2.weight(.semibold))
        .foregroundStyle(W.accent)
    }
}

// MARK: - Widget

struct InventoryWidget: Widget {
    let kind = "InventoryWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: InventoryProvider()) { entry in
            InventoryWidgetView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Inventory")
        .description("Today's takings, low-stock count, and quick scan.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

@main
struct InventoryWidgetBundle: WidgetBundle {
    var body: some Widget { InventoryWidget() }
}
