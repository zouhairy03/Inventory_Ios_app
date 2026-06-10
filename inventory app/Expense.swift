//
//  Expense.swift
//  inventory app
//
//  Operational expenses (transport, market fees, utilities, other) so the app
//  can show real NET profit = revenue − cost of goods − expenses, not just
//  gross margin. One-off entries, persisted to disk.
//

import SwiftUI
import Observation

// MARK: - Category

enum ExpenseCategory: String, Codable, CaseIterable, Identifiable {
    case transport
    case marketFees
    case utilities
    case other

    var id: String { rawValue }

    var nameKey: String { "expense.cat.\(rawValue)" }

    var icon: String {
        switch self {
        case .transport:  return "truck.box.fill"
        case .marketFees: return "building.columns.fill"
        case .utilities:  return "bolt.fill"
        case .other:      return "ellipsis.circle.fill"
        }
    }

    var tintHex: String {
        switch self {
        case .transport:  return "0EA5E9"
        case .marketFees: return "A855F7"
        case .utilities:  return "F59E0B"
        case .other:      return "64748B"
        }
    }
}

// MARK: - Model

struct Expense: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var amount: Double
    var category: ExpenseCategory
    var note: String
    var date: Date
}

// MARK: - Store

@Observable
final class ExpenseStore {
    var expenses: [Expense] = []

    private let url: URL = {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return docs.appendingPathComponent("expenses.json")
    }()

    init() { load() }

    @discardableResult
    func add(amount: Double, category: ExpenseCategory, note: String, date: Date) -> Expense {
        let e = Expense(amount: amount, category: category, note: note, date: date)
        expenses.insert(e, at: 0)
        persist()
        return e
    }

    func delete(_ expense: Expense) {
        expenses.removeAll { $0.id == expense.id }
        persist()
    }

    func replaceAll(_ list: [Expense]) {
        expenses = list.sorted { $0.date > $1.date }
        persist()
    }

    /// Total expenses within a period (matching the sales report periods).
    func total(in period: ReportPeriod) -> Double {
        filtered(period).reduce(0) { $0 + $1.amount }
    }

    /// Expenses within a period, newest first.
    func filtered(_ period: ReportPeriod) -> [Expense] {
        let cal = Calendar.current
        let now = Date()
        return expenses.filter { e in
            switch period {
            case .today: return cal.isDateInToday(e.date)
            case .week:
                guard let weekAgo = cal.date(byAdding: .day, value: -7, to: now) else { return true }
                return e.date >= weekAgo
            case .month:
                guard let monthAgo = cal.date(byAdding: .month, value: -1, to: now) else { return true }
                return e.date >= monthAgo
            }
        }
    }

    /// Breakdown by category within a period (for the summary).
    func breakdown(in period: ReportPeriod) -> [(category: ExpenseCategory, total: Double)] {
        let items = filtered(period)
        return ExpenseCategory.allCases.compactMap { cat in
            let sum = items.filter { $0.category == cat }.reduce(0) { $0 + $1.amount }
            return sum > 0 ? (cat, sum) : nil
        }
    }

    // MARK: Persistence

    private func persist() {
        if let data = try? JSONEncoder().encode(expenses) {
            try? data.write(to: url, options: [.atomic])
        }
    }

    private func load() {
        guard let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode([Expense].self, from: data) else { return }
        expenses = decoded
    }
}
