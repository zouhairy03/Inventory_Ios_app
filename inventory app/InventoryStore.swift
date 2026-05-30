//
//  InventoryStore.swift
//  inventory app
//

import SwiftUI
import Observation

enum ReportPeriod: String, CaseIterable, Identifiable {
    case today = "Today"
    case week  = "This Week"
    case month = "This Month"
    var id: String { rawValue }
}

@Observable
final class InventoryStore {

    var items: [InventoryItem] = []
    var movements: [StockMovement] = []

    private let itemsURL: URL = InventoryStore.docURL("inventory.json")
    private let movesURL: URL = InventoryStore.docURL("movements.json")

    private static func docURL(_ name: String) -> URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return docs.appendingPathComponent(name)
    }

    init() { load() }

    // MARK: - Derived stats

    var totalItems: Int { items.reduce(0) { $0 + $1.quantity } }
    var totalValue: Double { items.reduce(0) { $0 + $1.totalValue } }     // retail value
    var totalCostValue: Double { items.reduce(0) { $0 + $1.totalCost } }  // money invested
    var potentialProfit: Double { items.reduce(0) { $0 + $1.potentialProfit } }
    var skuCount: Int { items.count }
    var lowStockItems: [InventoryItem] { items.filter { $0.status != .inStock } }

    func valueByCategory() -> [(category: ItemCategory, value: Double)] {
        ItemCategory.allCases.compactMap { cat in
            let value = items.filter { $0.category == cat }.reduce(0) { $0 + $1.totalValue }
            return value > 0 ? (cat, value) : nil
        }.sorted { $0.value > $1.value }
    }

    func quantityByCategory() -> [(category: ItemCategory, qty: Int)] {
        ItemCategory.allCases.compactMap { cat in
            let qty = items.filter { $0.category == cat }.reduce(0) { $0 + $1.quantity }
            return qty > 0 ? (cat, qty) : nil
        }.sorted { $0.qty > $1.qty }
    }

    func item(forSKU sku: String) -> InventoryItem? {
        let trimmed = sku.trimmingCharacters(in: .whitespacesAndNewlines)
        return items.first { $0.sku.caseInsensitiveCompare(trimmed) == .orderedSame }
    }

    /// True if another product already uses this SKU (used to warn on duplicates).
    func skuExists(_ sku: String, excluding id: UUID? = nil) -> Bool {
        let trimmed = sku.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        return items.contains {
            $0.id != id && $0.sku.caseInsensitiveCompare(trimmed) == .orderedSame
        }
    }

    /// Next free auto SKU for a category, e.g. "ELC-1003".
    /// Finds the highest number already used with that prefix and adds one;
    /// starts at 1001. Guaranteed not to collide with an existing SKU.
    func nextSKU(for category: ItemCategory) -> String {
        let prefix = category.skuPrefix
        let used: [Int] = items.compactMap { item in
            let parts = item.sku.uppercased().split(separator: "-")
            guard parts.count == 2, parts[0] == prefix,
                  let n = Int(parts[1]) else { return nil }
            return n
        }
        var next = (used.max() ?? 1000) + 1
        // Belt-and-braces: skip any number that somehow already exists.
        while skuExists("\(prefix)-\(next)") { next += 1 }
        return "\(prefix)-\(next)"
    }

    func history(for item: InventoryItem) -> [StockMovement] {
        movements.filter { $0.itemID == item.id }
    }

    // MARK: - Reorder (low/out items grouped by supplier)

    static let unassignedSupplier = "Unassigned supplier"

    /// All products that are low or out of stock, grouped by supplier name.
    func reorderGroups() -> [(supplier: String, items: [InventoryItem])] {
        let low = lowStockItems
        let groups = Dictionary(grouping: low) { item -> String in
            let name = item.supplierName.trimmingCharacters(in: .whitespaces)
            return name.isEmpty ? InventoryStore.unassignedSupplier : name
        }
        return groups
            .map { (supplier: $0.key, items: $0.value.sorted { $0.name < $1.name }) }
            .sorted { lhs, rhs in
                // Push "Unassigned" to the bottom, otherwise alphabetical.
                if lhs.supplier == InventoryStore.unassignedSupplier { return false }
                if rhs.supplier == InventoryStore.unassignedSupplier { return true }
                return lhs.supplier < rhs.supplier
            }
    }

    // MARK: - Sales report (from logged sale movements)

    struct SalesStats {
        var revenue: Double = 0
        var profit: Double = 0
        var units: Int = 0
        var sales: Int = 0
    }

    func salesStats(_ period: ReportPeriod) -> SalesStats {
        let cal = Calendar.current
        let now = Date()
        let sales = movements.filter { $0.reason == .sale && inPeriod($0.date, period, cal, now) }
        var s = SalesStats()
        for m in sales {
            let qty = abs(m.change)
            s.units   += qty
            s.revenue += Double(qty) * m.unitPrice
            s.profit  += Double(qty) * (m.unitPrice - m.unitCost)
            s.sales   += 1
        }
        return s
    }

    private func inPeriod(_ date: Date, _ period: ReportPeriod, _ cal: Calendar, _ now: Date) -> Bool {
        switch period {
        case .today: return cal.isDate(date, inSameDayAs: now)
        case .week:  return cal.isDate(date, equalTo: now, toGranularity: .weekOfYear)
        case .month: return cal.isDate(date, equalTo: now, toGranularity: .month)
        }
    }

    // MARK: - CRUD

    func add(_ item: InventoryItem) {
        items.insert(item, at: 0)
        saveItems()
        if item.quantity != 0 {
            log(item, change: item.quantity, resulting: item.quantity, reason: .initialStock)
        }
    }

    func update(_ item: InventoryItem) {
        guard let idx = items.firstIndex(where: { $0.id == item.id }) else { return }
        let beforeStatus = items[idx].status
        let oldQty = items[idx].quantity
        items[idx] = item
        saveItems()
        let delta = item.quantity - oldQty
        if delta != 0 {
            log(item, change: delta, resulting: item.quantity, reason: .correction)
        }
        // Notify if the edit pushed the product into a worse stock state.
        if items[idx].status.rank > beforeStatus.rank {
            NotificationManager.notifyLowStock(items[idx])
        }
    }

    func delete(_ item: InventoryItem) {
        items.removeAll { $0.id == item.id }
        PhotoStore.delete(for: item.id)
        saveItems()
        // Movement history is kept for the audit trail.
    }

    func delete(at offsets: IndexSet, from list: [InventoryItem]) {
        let ids = offsets.map { list[$0].id }
        items.removeAll { ids.contains($0.id) }
        ids.forEach { PhotoStore.delete(for: $0) }
        saveItems()
    }

    /// Adjust an item's quantity (clamped to zero) and record the movement.
    func adjustQuantity(_ item: InventoryItem,
                        by delta: Int,
                        reason: MovementReason = .adjustment,
                        note: String = "") {
        guard let idx = items.firstIndex(where: { $0.id == item.id }) else { return }
        let beforeStatus = items[idx].status
        let newQty = max(0, items[idx].quantity + delta)
        let applied = newQty - items[idx].quantity        // real change after clamping
        items[idx].quantity = newQty
        saveItems()
        if applied != 0 {
            log(items[idx], change: applied, resulting: newQty, reason: reason, note: note)
            // Only alert when stock gets worse (in-stock → low/out, or low → out).
            if items[idx].status.rank > beforeStatus.rank {
                NotificationManager.notifyLowStock(items[idx])
            }
        }
    }

    /// Stock-take: set each product's quantity to the counted value, logging a
    /// correction for every product whose count differs from the system figure.
    @discardableResult
    func applyStockTake(_ counts: [(item: InventoryItem, counted: Int)]) -> Int {
        var corrected = 0
        for entry in counts {
            guard let idx = items.firstIndex(where: { $0.id == entry.item.id }) else { continue }
            let target = max(0, entry.counted)
            let delta = target - items[idx].quantity
            guard delta != 0 else { continue }
            let beforeStatus = items[idx].status
            items[idx].quantity = target
            log(items[idx], change: delta, resulting: target, reason: .correction, note: "Stock take")
            if items[idx].status.rank > beforeStatus.rank {
                NotificationManager.notifyLowStock(items[idx])
            }
            corrected += 1
        }
        if corrected > 0 { saveItems() }
        return corrected
    }

    // MARK: - Movement log

    private func log(_ item: InventoryItem, change: Int, resulting: Int,
                     reason: MovementReason, note: String = "") {
        let m = StockMovement(itemID: item.id, itemName: item.name, sku: item.sku,
                              change: change, resultingQuantity: resulting,
                              reason: reason, unitPrice: item.price, unitCost: item.cost,
                              note: note)
        movements.insert(m, at: 0)
        if movements.count > 1000 { movements = Array(movements.prefix(1000)) }
        saveMovements()
    }

    func clearHistory() {
        movements.removeAll()
        saveMovements()
    }

    /// Bulk import: update existing products by SKU, add the rest. Returns counts.
    @discardableResult
    func applyImport(_ rows: [ImportedProduct]) -> (added: Int, updated: Int) {
        var added = 0, updated = 0
        for r in rows where !r.name.isEmpty {
            if !r.sku.isEmpty,
               let idx = items.firstIndex(where: { $0.sku.caseInsensitiveCompare(r.sku) == .orderedSame }) {
                items[idx].name = r.name
                items[idx].category = r.category
                items[idx].quantity = r.quantity
                items[idx].cost = r.cost
                items[idx].price = r.price
                items[idx].lowStockThreshold = r.threshold
                items[idx].notes = r.notes
                items[idx].supplierName = r.supplierName
                items[idx].supplierContact = r.supplierContact
                updated += 1
            } else {
                let new = InventoryItem(
                    name: r.name,
                    sku: r.sku.isEmpty ? "SKU-\(Int.random(in: 1000...9999))" : r.sku,
                    category: r.category, quantity: r.quantity, cost: r.cost,
                    price: r.price, lowStockThreshold: r.threshold, notes: r.notes,
                    supplierName: r.supplierName, supplierContact: r.supplierContact
                )
                items.insert(new, at: 0)
                added += 1
            }
        }
        saveItems()
        return (added, updated)
    }

    // MARK: - Persistence

    /// Push a fresh summary to the home-screen widget after any data change.
    private func publishWidget() {
        let s = salesStats(.today)
        let snap = WidgetSnapshot(
            takings: s.revenue,
            salesCount: s.sales,
            lowCount: lowStockItems.count,
            outCount: items.filter { $0.status == .out }.count,
            updated: Date()
        )
        WidgetBridge.write(snap)
    }

    private func saveItems() {
        if let data = try? JSONEncoder().encode(items) {
            try? data.write(to: itemsURL, options: [.atomic])
        }
        publishWidget()
    }

    private func saveMovements() {
        if let data = try? JSONEncoder().encode(movements) {
            try? data.write(to: movesURL, options: [.atomic])
        }
        publishWidget()
    }

    private func load() {
        if let data = try? Data(contentsOf: itemsURL),
           let decoded = try? JSONDecoder().decode([InventoryItem].self, from: data) {
            items = decoded
        } else {
            items = InventoryItem.samples
            saveItems()
        }

        if let data = try? Data(contentsOf: movesURL),
           let decoded = try? JSONDecoder().decode([StockMovement].self, from: data) {
            movements = decoded
        }

        publishWidget()   // seed the widget on launch
    }

    // MARK: - Backup & Restore

    /// One self-contained backup file: products, full activity history, and
    /// every product photo embedded as base64 — so a single .json restores
    /// everything, even on a new phone. Versioned for forward compatibility.
    struct BackupFile: Codable {
        var schema = 1
        var createdAt = Date()
        var appVersion: String = BackupFile.currentAppVersion
        var items: [InventoryItem]
        var movements: [StockMovement]
        var photos: [String: String] = [:]   // itemID.uuidString : base64 JPEG

        static var currentAppVersion: String {
            (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "1.0"
        }
    }

    /// A short human summary of what's inside a backup, for the confirm dialog.
    struct BackupSummary {
        var items: Int
        var movements: Int
        var photos: Int
        var createdAt: Date
    }

    /// Build a backup and write it to a temp file; returns the URL to share.
    /// Filename carries the date, e.g. "Inventory-Backup-2026-05-30.json".
    func makeBackupFile() -> URL? {
        var photos: [String: String] = [:]
        for item in items where item.hasPhoto {
            if let img = PhotoStore.image(for: item.id, version: item.photoVersion),
               let data = img.jpegData(compressionQuality: 0.8) {
                photos[item.id.uuidString] = data.base64EncodedString()
            }
        }

        let backup = BackupFile(items: items, movements: movements, photos: photos)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(backup) else { return nil }

        let df = DateFormatter(); df.dateFormat = "yyyy-MM-dd"
        let name = "Inventory-Backup-\(df.string(from: Date())).json"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        do { try data.write(to: url, options: [.atomic]); return url }
        catch { return nil }
    }

    /// Decode a backup file for inspection (used to preview before restoring).
    func inspectBackup(at url: URL) -> BackupSummary? {
        guard let backup = decodeBackup(at: url) else { return nil }
        return BackupSummary(items: backup.items.count,
                             movements: backup.movements.count,
                             photos: backup.photos.count,
                             createdAt: backup.createdAt)
    }

    /// Replace ALL current data with the backup's contents (full restore).
    /// Returns true on success. Photos are rewritten to disk too.
    @discardableResult
    func restore(from url: URL) -> Bool {
        guard let backup = decodeBackup(at: url) else { return false }

        // Swap data in.
        items = backup.items
        movements = backup.movements

        // Rewrite photos: clear existing, then write the embedded ones back.
        for item in items { PhotoStore.delete(for: item.id) }
        for (idString, b64) in backup.photos {
            guard let id = UUID(uuidString: idString),
                  let data = Data(base64Encoded: b64),
                  let img = UIImage(data: data) else { continue }
            _ = PhotoStore.save(img, for: id)
        }

        saveItems()
        saveMovements()
        publishWidget()
        return true
    }

    private func decodeBackup(at url: URL) -> BackupFile? {
        // Handle security-scoped URLs coming from the Files app.
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }

        guard let data = try? Data(contentsOf: url) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(BackupFile.self, from: data)
    }
}
