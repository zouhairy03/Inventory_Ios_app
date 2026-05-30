//
//  InventoryItem.swift
//  inventory app
//

import SwiftUI

// MARK: - Category

enum ItemCategory: String, Codable, CaseIterable, Identifiable {
    case electronics = "Electronics"
    case clothing    = "Clothing"
    case food        = "Food & Beverage"
    case office      = "Office"
    case tools       = "Tools"
    case beauty      = "Beauty"
    case other       = "Other"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .electronics: return "cpu"
        case .clothing:    return "tshirt.fill"
        case .food:        return "fork.knife"
        case .office:      return "paperclip"
        case .tools:       return "wrench.and.screwdriver.fill"
        case .beauty:      return "sparkles"
        case .other:       return "shippingbox.fill"
        }
    }

    var color: Color {
        switch self {
        case .electronics: return Color(hex: "6366F1")
        case .clothing:    return Color(hex: "EC4899")
        case .food:        return Color(hex: "F59E0B")
        case .office:      return Color(hex: "0EA5E9")
        case .tools:       return Color(hex: "10B981")
        case .beauty:      return Color(hex: "A855F7")
        case .other:       return Color(hex: "64748B")
        }
    }

    /// Short code used as the leading part of an auto-generated SKU
    /// (e.g. Electronics → "ELC-1001"). Matches the convention in .samples.
    var skuPrefix: String {
        switch self {
        case .electronics: return "ELC"
        case .clothing:    return "CLO"
        case .food:        return "FOD"
        case .office:      return "OFF"
        case .tools:       return "TOL"
        case .beauty:      return "BTY"
        case .other:       return "GEN"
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
    var quantity: Int
    var cost: Double                 // what you pay (purchase price)
    var price: Double                // what you sell for
    var lowStockThreshold: Int
    var notes: String = ""
    var supplierName: String = ""    // where you reorder this from
    var supplierContact: String = "" // phone / WhatsApp / email
    var dateAdded: Date = Date()

    // Photo metadata (the image itself lives on disk via PhotoStore).
    var hasPhoto: Bool = false       // a product photo is saved for this item
    var photoVersion: Int = 0        // bumps on each photo change to refresh views/cache

    // MARK: Derived values

    var totalValue: Double { Double(quantity) * price }     // retail value of stock
    var totalCost: Double  { Double(quantity) * cost }      // money tied up in stock
    var unitMargin: Double { price - cost }                 // profit per unit
    var marginPercent: Double { price > 0 ? (price - cost) / price : 0 }
    var potentialProfit: Double { Double(quantity) * unitMargin }

    var status: StockStatus {
        if quantity <= 0 { return .out }
        if quantity <= lowStockThreshold { return .low }
        return .inStock
    }

    var stockFraction: Double {
        let ceiling = max(lowStockThreshold * 2, 1)
        return min(Double(quantity) / Double(ceiling), 1)
    }

    /// Suggested quantity to order to bring stock back up to a healthy level.
    /// Targets roughly double the low-stock threshold. Zero when not low/out.
    var suggestedReorderQty: Int {
        guard status != .inStock else { return 0 }
        let target = max(lowStockThreshold * 2, lowStockThreshold + 1)
        return max(1, target - quantity)
    }
}

// MARK: - Codable (graceful migration: older saves had no cost/photo/supplier fields)

extension InventoryItem {
    enum CodingKeys: String, CodingKey {
        case id, name, sku, category, quantity, cost, price, lowStockThreshold, notes
        case supplierName, supplierContact, dateAdded
        case hasPhoto, photoVersion
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id                = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name              = try c.decode(String.self, forKey: .name)
        sku               = try c.decode(String.self, forKey: .sku)
        category          = try c.decodeIfPresent(ItemCategory.self, forKey: .category) ?? .other
        quantity          = try c.decodeIfPresent(Int.self, forKey: .quantity) ?? 0
        cost              = try c.decodeIfPresent(Double.self, forKey: .cost) ?? 0
        price             = try c.decodeIfPresent(Double.self, forKey: .price) ?? 0
        lowStockThreshold = try c.decodeIfPresent(Int.self, forKey: .lowStockThreshold) ?? 5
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
        .init(name: "Wireless Earbuds Pro", sku: "ELC-1001", category: .electronics,
              quantity: 42, cost: 520, price: 899, lowStockThreshold: 10, notes: "Best seller",
              supplierName: "TechSource MA", supplierContact: "+212600112233"),
        .init(name: "USB-C Cable 2m",       sku: "ELC-1002", category: .electronics,
              quantity: 6,  cost: 30,  price: 79,  lowStockThreshold: 15,
              supplierName: "TechSource MA", supplierContact: "+212600112233"),
        .init(name: "Cotton T-Shirt",       sku: "CLO-2001", category: .clothing,
              quantity: 120, cost: 60, price: 149, lowStockThreshold: 20,
              supplierName: "Atlas Textiles"),
        .init(name: "Running Sneakers",     sku: "CLO-2002", category: .clothing,
              quantity: 0,  cost: 320, price: 599, lowStockThreshold: 5,
              supplierName: "Atlas Textiles"),
        .init(name: "Espresso Beans 1kg",   sku: "FOD-3001", category: .food,
              quantity: 28, cost: 120, price: 220, lowStockThreshold: 10,
              supplierName: "Café Imports"),
        .init(name: "A4 Notebook",          sku: "OFF-4001", category: .office,
              quantity: 8,  cost: 12,  price: 35,  lowStockThreshold: 12),
        .init(name: "Cordless Drill",       sku: "TOL-5001", category: .tools,
              quantity: 15, cost: 780, price: 1290, lowStockThreshold: 4),
        .init(name: "Hydrating Serum",      sku: "BTY-6001", category: .beauty,
              quantity: 33, cost: 130, price: 310, lowStockThreshold: 8)
    ]
}
