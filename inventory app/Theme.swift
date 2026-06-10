//
//  Theme.swift
//  inventory app
//

import SwiftUI

// MARK: - Theme tokens
//
// These stay as `Theme.accent` / `Theme.brand` so every existing call site keeps
// working, but they now read from the user's selected preset (see ThemeManager).
// ThemeManager updates `Theme.current` whenever the choice changes.

enum Theme {
    /// The live preset, mirrored from ThemeManager. Defaults to the original look.
    static var current: AppTheme = .indigo

    static var accent:  Color { current.accent }
    static var accent2: Color { current.accent2 }
    static var brand:   LinearGradient { current.gradient }

    static let corner: CGFloat = 22
}

// MARK: - Hex color init

extension Color {
    init(hex: String) {
        let s = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: s).scanHexInt64(&int)
        let r = Double((int >> 16) & 0xFF) / 255
        let g = Double((int >> 8) & 0xFF) / 255
        let b = Double(int & 0xFF) / 255
        self.init(.sRGB, red: r, green: g, blue: b, opacity: 1)
    }
}

// MARK: - Currency formatting (MAD — change "MAD" if needed)

extension Double {
    var asCurrency: String {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.maximumFractionDigits = self.truncatingRemainder(dividingBy: 1) == 0 ? 0 : 2
        let number = f.string(from: NSNumber(value: self)) ?? "0"
        return "\(number) \(Loc.currency)"
    }

    /// Number only (no currency label), decimals shown only when present.
    /// e.g. 13.5 -> "13.5", 15 -> "15". Use where the unit/currency is shown separately.
    var asNumber: String {
        if self == self.rounded() { return String(Int(self)) }
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.maximumFractionDigits = 2
        f.minimumFractionDigits = 0
        return f.string(from: NSNumber(value: self)) ?? String(self)
    }
}

// MARK: - Card modifier

struct CardModifier: ViewModifier {
    var padding: CGFloat = 16
    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: Theme.corner, style: .continuous)
                    .fill(Color(.secondarySystemGroupedBackground))
            )
            .shadow(color: .black.opacity(0.06), radius: 12, x: 0, y: 6)
    }
}

extension View {
    func card(padding: CGFloat = 16) -> some View {
        modifier(CardModifier(padding: padding))
    }
}

// MARK: - Animated counting text (rolling numbers)

struct CountingText: View {
    let target: Double
    var isCurrency: Bool = false
    @State private var shown: Double = 0

    var body: some View {
        Text(isCurrency ? shown.asCurrency : "\(Int(shown))")
            .contentTransition(.numericText(value: shown))
            .onAppear {
                withAnimation(.easeOut(duration: 0.9)) { shown = target }
            }
            .onChange(of: target) { _, newValue in
                withAnimation(.spring(response: 0.5, dampingFraction: 0.8)) { shown = newValue }
            }
    }
}

// MARK: - Category pill / chip

struct CategoryBadge: View {
    let category: ItemCategory
    var compact: Bool = false

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: category.icon)
                .font(.caption2.weight(.bold))
            if !compact {
                Text(category.nameKey.loc).font(.caption.weight(.semibold))
            }
        }
        .foregroundStyle(category.color)
        .padding(.horizontal, compact ? 8 : 10)
        .padding(.vertical, 6)
        .background(category.color.opacity(0.14), in: Capsule())
    }
}

// MARK: - Status badge

struct StatusBadge: View {
    let status: StockStatus
    var body: some View {
        Text(status.label)
            .font(.caption2.weight(.bold))
            .foregroundStyle(status.color)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(status.color.opacity(0.15), in: Capsule())
    }
}

// MARK: - Press scale (tactile button feel)

struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .opacity(configuration.isPressed ? 0.9 : 1)
            .animation(.spring(response: 0.3, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

// MARK: - Light haptic helper

enum Haptics {
    static func tap() {
        #if canImport(UIKit)
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        #endif
    }
    static func success() {
        #if canImport(UIKit)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        #endif
    }
}

// MARK: - Product thumbnail (photo when available, else category icon)

/// Shows a product's photo if it has one; otherwise a tinted category icon.
/// Used in lists, dashboard rows, and insights so every product is recognizable.
struct ProductThumb: View {
    let item: InventoryItem
    var size: CGFloat = 34
    var corner: CGFloat = 10

    var body: some View {
        if item.hasPhoto, let ui = PhotoStore.image(for: item.id, version: item.photoVersion) {
            Image(uiImage: ui)
                .resizable()
                .scaledToFill()
                .frame(width: size, height: size)
                .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
        } else {
            Image(systemName: item.category.icon)
                .font(.system(size: size * 0.45))
                .foregroundStyle(item.category.color)
                .frame(width: size, height: size)
                .background(item.category.color.opacity(0.14),
                            in: RoundedRectangle(cornerRadius: corner, style: .continuous))
        }
    }
}
