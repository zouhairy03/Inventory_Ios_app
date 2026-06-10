//
//  ReceiptStore.swift
//  inventory app
//
//  Saves every wholesale sale receipt to disk so they can be browsed in a
//  history list and looked up by scanning their QR code.
//

import SwiftUI
import Observation

// MARK: - Saved receipt model

/// Whether a saved document is a sale (stock out, to a buyer) or a receive
/// (stock in, from a supplier). Both live in one Receipts list, tagged.
enum ReceiptKind: String, Codable, CaseIterable, Identifiable {
    case sale
    case receive
    var id: String { rawValue }

    var titleKey: String { self == .sale ? "receipts.sale" : "receipts.receive" }
    var icon: String { self == .sale ? "arrow.up.circle.fill" : "arrow.down.circle.fill" }
    var tintHex: String { self == .sale ? "10B981" : "0EA5E9" }
}

struct SavedReceiptLine: Codable, Hashable {
    var name: String
    var quantity: Double
    var unitPrice: Double
    var unitLabel: String = ""        // "kg", "caisse", etc.
    var lineTotal: Double { quantity * unitPrice }
    var qtyText: String {
        quantity == quantity.rounded() ? String(Int(quantity))
            : String(format: "%.2f", quantity)
                .replacingOccurrences(of: #"0+$"#, with: "", options: .regularExpression)
                .replacingOccurrences(of: #"\.$"#, with: "", options: .regularExpression)
    }
}

struct SavedReceipt: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var number: Int                 // human-friendly running number
    var kind: ReceiptKind = .sale   // sale (out) or receive (in)
    var business: String
    var buyer: String               // buyer (sale) or supplier (receive)
    var lines: [SavedReceiptLine]
    var date: Date

    var totalUnits: Double { lines.reduce(0) { $0 + $1.quantity } }
    var totalAmount: Double { lines.reduce(0) { $0 + $1.lineTotal } }

    /// Short reference like "#0042".
    var reference: String { String(format: "#%04d", number) }
}

// MARK: - Store

@Observable
final class ReceiptStore {
    var receipts: [SavedReceipt] = []

    private let url: URL = {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return docs.appendingPathComponent("receipts.json")
    }()

    init() { load() }

    /// Next running receipt number (1-based).
    private var nextNumber: Int { (receipts.map(\.number).max() ?? 0) + 1 }

    /// Save a receipt built from sale/receive lines; returns the saved record.
    @discardableResult
    func save(kind: ReceiptKind, business: String, buyer: String,
              lines: [SaleLine], date: Date) -> SavedReceipt {
        let savedLines = lines.map {
            SavedReceiptLine(name: $0.name, quantity: $0.quantity,
                             unitPrice: $0.unitPrice, unitLabel: $0.unitLabel)
        }
        let receipt = SavedReceipt(number: nextNumber, kind: kind, business: business,
                                   buyer: buyer, lines: savedLines, date: date)
        receipts.insert(receipt, at: 0)
        if receipts.count > 2000 { receipts = Array(receipts.prefix(2000)) }
        persist()
        return receipt
    }

    func delete(_ receipt: SavedReceipt) {
        receipts.removeAll { $0.id == receipt.id }
        persist()
    }

    /// Replace all receipts (used when restoring a backup).
    func replaceAll(_ list: [SavedReceipt]) {
        receipts = list.sorted { $0.date > $1.date }
        persist()
    }

    /// Find a receipt from a scanned QR payload (matches the compact format
    /// produced by WholesaleReceipt.qrPayload, keyed on the timestamp + total).
    func match(qrPayload: String) -> SavedReceipt? {
        // Pull N:<number>, D:<timestamp>, T:<total> out of the payload.
        var num: Int?
        var ts: Int?
        var total: Int?
        for part in qrPayload.split(separator: "|") {
            if part.hasPrefix("N:") { num = Int(part.dropFirst(2)) }
            if part.hasPrefix("D:") { ts = Int(part.dropFirst(2)) }
            if part.hasPrefix("T:") { total = Int(part.dropFirst(2)) }
        }
        // 1) Best: match on the unique running number.
        if let num, let hit = receipts.first(where: { $0.number == num }) {
            return hit
        }
        // 2) Fallback (older QRs without a number): match timestamp within a small
        //    tolerance, confirmed by total when available.
        if let ts {
            return receipts.first {
                abs(Int($0.date.timeIntervalSince1970) - ts) <= 2
                    && (total == nil || Int($0.totalAmount) == total)
            }
        }
        return nil
    }

    // MARK: Persistence

    private func persist() {
        if let data = try? JSONEncoder().encode(receipts) {
            try? data.write(to: url, options: [.atomic])
        }
    }

    private func load() {
        guard let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode([SavedReceipt].self, from: data) else { return }
        receipts = decoded
    }
}
