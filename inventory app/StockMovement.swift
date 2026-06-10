//
//  StockMovement.swift
//  inventory app
//

import SwiftUI

enum MovementReason: String, Codable, CaseIterable, Identifiable {
    case initialStock = "Initial Stock"
    case restock      = "Restock"
    case sale         = "Sale"
    case adjustment   = "Adjustment"
    case correction   = "Edit Correction"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .initialStock: return "shippingbox.fill"
        case .restock:      return "arrow.down.circle.fill"
        case .sale:         return "cart.fill"
        case .adjustment:   return "slider.horizontal.3"
        case .correction:   return "pencil"
        }
    }

    var tint: Color {
        switch self {
        case .initialStock: return Color(hex: "64748B")
        case .restock:      return Color(hex: "10B981")
        case .sale:         return Color(hex: "EF4444")
        case .adjustment:   return Color(hex: "6366F1")
        case .correction:   return Color(hex: "F59E0B")
        }
    }
}

struct StockMovement: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var itemID: UUID
    var itemName: String          // cached so the feed renders even if item is deleted
    var sku: String
    var change: Double            // signed: +received / -removed
    var resultingQuantity: Double
    var reason: MovementReason
    var unitPrice: Double = 0      // price at the time of this movement
    var unitCost: Double = 0       // cost at the time of this movement
    var note: String = ""
    var date: Date = Date()

    var changeColor: Color {
        if change > 0 { return Color(hex: "10B981") }
        if change < 0 { return Color(hex: "EF4444") }
        return Color(hex: "64748B")
    }

    /// Signed change formatted without trailing ".0" (e.g. "+5.5", "-12").
    var changeLabel: String {
        let n = StockMovement.fmt(abs(change))
        if change > 0 { return "+\(n)" }
        if change < 0 { return "-\(n)" }
        return n
    }

    static func fmt(_ v: Double) -> String {
        if v == v.rounded() { return String(Int(v)) }
        return String(format: "%.2f", v)
            .replacingOccurrences(of: #"0+$"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"\.$"#, with: "", options: .regularExpression)
    }
}

// MARK: - Codable (migration-safe: older saves lacked unitPrice/unitCost)

extension StockMovement {
    enum CodingKeys: String, CodingKey {
        case id, itemID, itemName, sku, change, resultingQuantity, reason, unitPrice, unitCost, note, date
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id                = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        itemID            = try c.decode(UUID.self, forKey: .itemID)
        itemName          = try c.decodeIfPresent(String.self, forKey: .itemName) ?? ""
        sku               = try c.decodeIfPresent(String.self, forKey: .sku) ?? ""
        change            = try c.decodeIfPresent(Double.self, forKey: .change) ?? 0
        resultingQuantity = try c.decodeIfPresent(Double.self, forKey: .resultingQuantity) ?? 0
        reason            = try c.decodeIfPresent(MovementReason.self, forKey: .reason) ?? .adjustment
        unitPrice         = try c.decodeIfPresent(Double.self, forKey: .unitPrice) ?? 0
        unitCost          = try c.decodeIfPresent(Double.self, forKey: .unitCost) ?? 0
        note              = try c.decodeIfPresent(String.self, forKey: .note) ?? ""
        date              = try c.decodeIfPresent(Date.self, forKey: .date) ?? Date()
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(itemID, forKey: .itemID)
        try c.encode(itemName, forKey: .itemName)
        try c.encode(sku, forKey: .sku)
        try c.encode(change, forKey: .change)
        try c.encode(resultingQuantity, forKey: .resultingQuantity)
        try c.encode(reason, forKey: .reason)
        try c.encode(unitPrice, forKey: .unitPrice)
        try c.encode(unitCost, forKey: .unitCost)
        try c.encode(note, forKey: .note)
        try c.encode(date, forKey: .date)
    }
}
