//
//  InventoryItem.swift
//  inventory app
//

import SwiftUI

// MARK: - Category

enum ItemCategory: String, Codable, CaseIterable, Identifiable {
    case fruits     = "Fruits"
    case vegetables = "Vegetables"
    case grains     = "Grains & Legumes"
    case dairy      = "Dairy & Eggs"
    case meat       = "Meat & Fish"
    case herbs      = "Herbs & Spices"
    case other      = "Other"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .fruits:     return "applelogo"
        case .vegetables: return "carrot.fill"
        case .grains:     return "leaf.fill"
        case .dairy:      return "drop.fill"
        case .meat:       return "fish.fill"
        case .herbs:      return "sparkles"
        case .other:      return "shippingbox.fill"
        }
    }

    var color: Color {
        switch self {
        case .fruits:     return Color(hex: "F59E0B")
        case .vegetables: return Color(hex: "10B981")
        case .grains:     return Color(hex: "D97706")
        case .dairy:      return Color(hex: "0EA5E9")
        case .meat:       return Color(hex: "EF4444")
        case .herbs:      return Color(hex: "A855F7")
        case .other:      return Color(hex: "64748B")
        }
    }

    /// Short code used as the leading part of an auto-generated SKU
    /// (e.g. Fruits → "FRU-1001").
    var skuPrefix: String {
        switch self {
        case .fruits:     return "FRU"
        case .vegetables: return "VEG"
        case .grains:     return "GRN"
        case .dairy:      return "DRY"
        case .meat:       return "MET"
        case .herbs:      return "HRB"
        case .other:      return "GEN"
        }
    }

    /// Localization key for the display name.
    var nameKey: String { "category.\(rawValue.prefix(3).lowercased())" }
}

// MARK: - Sell unit

/// How a product is measured and sold. Wholesale produce is sold either by
/// weight (kilograms, allowing decimals like 23.5) or by container (a crate /
/// caisse, counted in whole numbers).
enum SellUnit: String, Codable, CaseIterable, Identifiable {
    case kg      = "kg"
    case caisse  = "caisse"
    case sac     = "sac"
    case piece   = "piece"

    var id: String { rawValue }

    /// Localization key for the unit's short label.
    var labelKey: String { "unit.\(rawValue)" }

    /// Does this unit allow fractional amounts? (kg yes; counted containers no.)
    var allowsDecimals: Bool { self == .kg }

    var icon: String {
        switch self {
        case .kg:     return "scalemass.fill"
        case .caisse: return "shippingbox.fill"
        case .sac:    return "bag.fill"
        case .piece:  return "number"
        }
    }
}

// MARK: - Stock status

enum StockStatus {
    case inStock, low, out

    var label: String {
        switch self {
        case .inStock: return "In Stock"
        case .low:     return "Low Stock"
        case .out:     return "Out of Stock"
        }
    }

    var color: Color {
        switch self {
        case .inStock: return Color(hex: "10B981")
        case .low:     return Color(hex: "F59E0B")
        case .out:     return Color(hex: "EF4444")
        }
    }

    /// Severity ranking — used to detect when stock gets *worse* (for alerts).
    var rank: Int {
        switch self {
        case .inStock: return 0
        case .low:     return 1
        case .out:     return 2
        }
    }
}

// MARK: - Item

struct InventoryItem: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var name: String
    var sku: String
    var category: ItemCategory
    var unit: SellUnit = .kg         // how this product is sold (kg / caisse / sac / piece)
    var quantity: Double             // supports fractional weight (e.g. 5.5 kg)
    var cost: Double                 // what you pay (purchase price)
    var price: Double                // what you sell for
    var lowStockThreshold: Double
    var notes: String = ""
    var supplierName: String = ""    // where you reorder this from
    var supplierContact: String = "" // phone / WhatsApp / email
    var dateAdded: Date = Date()

    // Photo metadata (the image itself lives on disk via PhotoStore).
    var hasPhoto: Bool = false       // a product photo is saved for this item
    var photoVersion: Int = 0        // bumps on each photo change to refresh views/cache

    // MARK: Derived values

    var totalValue: Double { quantity * price }     // retail value of stock
    var totalCost: Double  { quantity * cost }      // money tied up in stock
    var unitMargin: Double { price - cost }                 // profit per unit
    var marginPercent: Double { price > 0 ? (price - cost) / price : 0 }
    var potentialProfit: Double { quantity * unitMargin }

    /// Quantity shown the right way for this unit: kg may show a decimal
    /// (e.g. "5.5"), countable units (caisse/sac/piece) always show whole.
    var formattedQuantity: String { InventoryItem.formatQty(quantity, unit: unit) }

    static func formatQty(_ q: Double, unit: SellUnit) -> String {
        if unit == .kg {
            // Up to 2 decimals, trailing zeros trimmed: "5.5", "12", "0.75".
            if q == q.rounded() { return String(Int(q)) }
            return String(format: "%.2f", q)
                .replacingOccurrences(of: #"0+$"#, with: "", options: .regularExpression)
                .replacingOccurrences(of: #"\.$"#, with: "", options: .regularExpression)
        }
        return String(Int(q.rounded()))   // countable units: whole numbers
    }

    var status: StockStatus {
        if quantity <= 0 { return .out }
        if quantity <= lowStockThreshold { return .low }
        return .inStock
    }

    var stockFraction: Double {
        let ceiling = max(lowStockThreshold * 2, 1)
        return min(quantity / ceiling, 1)
    }

    /// Suggested quantity to order to bring stock back up to a healthy level.
    /// Targets roughly double the low-stock threshold. Zero when not low/out.
    var suggestedReorderQty: Double {
        guard status != .inStock else { return 0 }
        let target = max(lowStockThreshold * 2, lowStockThreshold + 1)
        return max(1, target - quantity)
    }
}

// MARK: - Codable (graceful migration: older saves had no cost/photo/supplier fields)

extension InventoryItem {
    enum CodingKeys: String, CodingKey {
        case id, name, sku, category, unit, quantity, cost, price, lowStockThreshold, notes
        case supplierName, supplierContact, dateAdded
        case hasPhoto, photoVersion
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id                = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name              = try c.decode(String.self, forKey: .name)
        sku               = try c.decode(String.self, forKey: .sku)
        category          = try c.decodeIfPresent(ItemCategory.self, forKey: .category) ?? .other
        unit              = try c.decodeIfPresent(SellUnit.self, forKey: .unit) ?? .kg
        quantity          = try c.decodeIfPresent(Double.self, forKey: .quantity) ?? 0
        cost              = try c.decodeIfPresent(Double.self, forKey: .cost) ?? 0
        price             = try c.decodeIfPresent(Double.self, forKey: .price) ?? 0
        lowStockThreshold = try c.decodeIfPresent(Double.self, forKey: .lowStockThreshold) ?? 5
        notes             = try c.decodeIfPresent(String.self, forKey: .notes) ?? ""
        supplierName      = try c.decodeIfPresent(String.self, forKey: .supplierName) ?? ""
        supplierContact   = try c.decodeIfPresent(String.self, forKey: .supplierContact) ?? ""
        dateAdded         = try c.decodeIfPresent(Date.self, forKey: .dateAdded) ?? Date()
        hasPhoto          = try c.decodeIfPresent(Bool.self, forKey: .hasPhoto) ?? false
        photoVersion      = try c.decodeIfPresent(Int.self, forKey: .photoVersion) ?? 0
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(name, forKey: .name)
        try c.encode(sku, forKey: .sku)
        try c.encode(category, forKey: .category)
        try c.encode(unit, forKey: .unit)
        try c.encode(quantity, forKey: .quantity)
        try c.encode(cost, forKey: .cost)
        try c.encode(price, forKey: .price)
        try c.encode(lowStockThreshold, forKey: .lowStockThreshold)
        try c.encode(notes, forKey: .notes)
        try c.encode(supplierName, forKey: .supplierName)
        try c.encode(supplierContact, forKey: .supplierContact)
        try c.encode(dateAdded, forKey: .dateAdded)
        try c.encode(hasPhoto, forKey: .hasPhoto)
        try c.encode(photoVersion, forKey: .photoVersion)
    }
}

// MARK: - Sample data (shown on first launch)

extension InventoryItem {
    static let samples: [InventoryItem] = [
        .init(name: "Tomates", sku: "VEG-1001", category: .vegetables, unit: .caisse,
              quantity: 40, cost: 35, price: 55, lowStockThreshold: 10, notes: "Caisse ~20kg",
              supplierName: "Souss Primeurs", supplierContact: "+212600112233"),
        .init(name: "Pommes de terre", sku: "VEG-1002", category: .vegetables, unit: .sac,
              quantity: 8, cost: 180, price: 240, lowStockThreshold: 15,
              supplierName: "Ferme El Jadida", supplierContact: "+212600112233"),
        .init(name: "Oignons", sku: "VEG-1003", category: .vegetables, unit: .sac,
              quantity: 25, cost: 120, price: 170, lowStockThreshold: 10,
              supplierName: "Ferme El Jadida"),
        .init(name: "Oranges", sku: "FRU-2001", category: .fruits, unit: .caisse,
              quantity: 0, cost: 60, price: 95, lowStockThreshold: 8,
              supplierName: "Agrumes Berkane"),
        .init(name: "Bananes", sku: "FRU-2002", category: .fruits, unit: .caisse,
              quantity: 18, cost: 110, price: 150, lowStockThreshold: 6,
              supplierName: "Import Agadir"),
        .init(name: "Pommes", sku: "FRU-2003", category: .fruits, unit: .kg,
              quantity: 320, cost: 7, price: 11, lowStockThreshold: 50,
              supplierName: "Atlas Fruits"),
        .init(name: "Lentilles", sku: "GRN-3001", category: .grains, unit: .sac,
              quantity: 12, cost: 420, price: 520, lowStockThreshold: 5),
        .init(name: "Menthe", sku: "HRB-4001", category: .herbs, unit: .caisse,
              quantity: 6, cost: 25, price: 45, lowStockThreshold: 8)
    ]
}
