//
//  CSVManager.swift
//  inventory app
//

import Foundation

struct ImportedProduct {
    var name: String
    var sku: String
    var category: ItemCategory
    var quantity: Double
    var cost: Double
    var price: Double
    var threshold: Double
    var notes: String
    var supplierName: String
    var supplierContact: String
}

enum CSVManager {

    // MARK: - Export

    nonisolated static func productsCSV(_ items: [InventoryItem]) -> String {
        var out = "Name,SKU,Category,Quantity,Cost,Price,LowStockThreshold,Notes,Supplier,SupplierContact\n"
        for i in items {
            let cols = [i.name, i.sku, i.category.rawValue, trimmed(i.quantity),
                        trimmed(i.cost), trimmed(i.price), trimmed(i.lowStockThreshold), i.notes,
                        i.supplierName, i.supplierContact]
            out += cols.map(escape).joined(separator: ",") + "\n"
        }
        return out
    }

    nonisolated static func activityCSV(_ moves: [StockMovement]) -> String {
        let df = ISO8601DateFormatter()
        var out = "Date,Item,SKU,Reason,Change,ResultingQuantity,UnitPrice,UnitCost,Note\n"
        for m in moves {
            let cols = [df.string(from: m.date), m.itemName, m.sku, m.reason.rawValue,
                        trimmed(m.change), trimmed(m.resultingQuantity),
                        trimmed(m.unitPrice), trimmed(m.unitCost), m.note]
            out += cols.map(escape).joined(separator: ",") + "\n"
        }
        return out
    }

    /// Write a CSV string to a temp file (with a UTF-8 BOM so Excel keeps accents).
    static func writeTemp(_ csv: String, name: String) -> URL? {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        let withBOM = "\u{FEFF}" + csv
        do {
            try withBOM.data(using: .utf8)?.write(to: url, options: .atomic)
            return url
        } catch { return nil }
    }

    // MARK: - Import

    static func parseProducts(_ text: String) -> [ImportedProduct] {
        var rows = parseRows(text)
        guard !rows.isEmpty else { return [] }

        let header = rows.removeFirst().map { $0.lowercased().trimmingCharacters(in: .whitespaces) }
        func idx(_ names: [String]) -> Int? { header.firstIndex { names.contains($0) } }

        let nameI    = idx(["name", "product", "product name"])
        let skuI     = idx(["sku", "code", "barcode"])
        let catI     = idx(["category", "type"])
        let qtyI     = idx(["quantity", "qty", "stock"])
        let costI    = idx(["cost", "purchase price"])
        let priceI   = idx(["price", "selling price", "sell price"])
        let thrI     = idx(["lowstockthreshold", "threshold", "low stock", "min"])
        let noteI    = idx(["notes", "note", "description"])
        let supI     = idx(["supplier", "supplier name", "vendor"])
        let supConI  = idx(["suppliercontact", "supplier contact", "contact", "phone", "whatsapp"])

        func value(_ row: [String], _ i: Int?) -> String {
            guard let i, i < row.count else { return "" }
            return row[i].trimmingCharacters(in: .whitespaces)
        }

        return rows.compactMap { row in
            let name = value(row, nameI)
            guard !name.isEmpty else { return nil }
            let catRaw = value(row, catI)
            let category = ItemCategory.allCases.first {
                $0.rawValue.caseInsensitiveCompare(catRaw) == .orderedSame
            } ?? .other
            return ImportedProduct(
                name: name,
                sku: value(row, skuI),
                category: category,
                quantity: Double(value(row, qtyI)) ?? 0,
                cost: Double(value(row, costI)) ?? 0,
                price: Double(value(row, priceI)) ?? 0,
                threshold: Double(value(row, thrI)) ?? 5,
                notes: value(row, noteI),
                supplierName: value(row, supI),
                supplierContact: value(row, supConI)
            )
        }
    }

    // MARK: - Helpers

    nonisolated private static func trimmed(_ d: Double) -> String {
        d.truncatingRemainder(dividingBy: 1) == 0 ? "\(Int(d))" : "\(d)"
    }

    nonisolated private static func escape(_ field: String) -> String {
        if field.contains(",") || field.contains("\"") || field.contains("\n") {
            return "\"" + field.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        return field
    }

    /// Quote-aware CSV row splitter (handles commas/newlines inside quoted fields).
    private static func parseRows(_ text: String) -> [[String]] {
        var rows: [[String]] = []
        var row: [String] = []
        var field = ""
        var inQuotes = false
        let chars = Array(text)
        var i = 0

        while i < chars.count {
            let c = chars[i]
            if inQuotes {
                if c == "\"" {
                    if i + 1 < chars.count && chars[i + 1] == "\"" { field.append("\""); i += 2; continue }
                    inQuotes = false; i += 1
                } else { field.append(c); i += 1 }
            } else {
                switch c {
                case "\"": inQuotes = true; i += 1
                case ",":  row.append(field); field = ""; i += 1
                case "\r": i += 1
                case "\n": row.append(field); field = ""; rows.append(row); row = []; i += 1
                default:   field.append(c); i += 1
                }
            }
        }
        row.append(field)
        if !(row.count == 1 && row[0].isEmpty) { rows.append(row) }
        return rows
    }
}
