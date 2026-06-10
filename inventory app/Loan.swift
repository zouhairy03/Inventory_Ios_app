
//
//  Loan.swift
//  inventory app
//
//  Loans / debts: money you owe people, or money people owe you. Supports
//  partial payments and a computed status (pending / paid / overdue). Persisted.
//

import SwiftUI
import Observation

// MARK: - Direction & status

enum LoanDirection: String, Codable, CaseIterable, Identifiable {
    case theyOweMe       // a customer/person owes me
    case iOweThem        // I owe a supplier/person

    var id: String { rawValue }
    var labelKey: String { "loan.dir.\(rawValue)" }
    var icon: String { self == .theyOweMe ? "arrow.down.left.circle.fill" : "arrow.up.right.circle.fill" }
    var tintHex: String { self == .theyOweMe ? "10B981" : "EF4444" }
}

enum LoanStatus: String {
    case pending, paid, overdue

    var labelKey: String { "loan.status.\(rawValue)" }
    var tintHex: String {
        switch self {
        case .pending: return "F59E0B"
        case .paid:    return "10B981"
        case .overdue: return "EF4444"
        }
    }
    var icon: String {
        switch self {
        case .pending: return "clock.fill"
        case .paid:    return "checkmark.circle.fill"
        case .overdue: return "exclamationmark.triangle.fill"
        }
    }
}

// MARK: - Model

struct Loan: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var person: String
    var amount: Double
    var direction: LoanDirection
    var note: String = ""
    var dueDate: Date
    var createdAt: Date = Date()
    var paidAmount: Double = 0          // total paid so far (partial payments)
    var payments: [LoanPayment] = []    // individual payment records

    var remaining: Double { max(0, amount - paidAmount) }
    var isSettled: Bool { paidAmount >= amount }

    var status: LoanStatus {
        if isSettled { return .paid }
        if Date() > dueDate { return .overdue }
        return .pending
    }

    /// Due "soon" = within 2 days and not settled.
    var isDueSoon: Bool {
        guard !isSettled, Date() <= dueDate else { return false }
        let twoDays: TimeInterval = 2 * 24 * 60 * 60
        return dueDate.timeIntervalSinceNow <= twoDays
    }
}

struct LoanPayment: Codable, Hashable, Identifiable {
    var id: UUID = UUID()
    var amount: Double
    var date: Date
}

// MARK: - Store

@Observable
final class LoanStore {
    var loans: [Loan] = []

    private let url: URL = {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return docs.appendingPathComponent("loans.json")
    }()

    init() { load() }

    @discardableResult
    func add(person: String, amount: Double, direction: LoanDirection,
             note: String, dueDate: Date) -> Loan {
        let loan = Loan(person: person.trimmingCharacters(in: .whitespaces),
                        amount: amount, direction: direction, note: note, dueDate: dueDate)
        loans.insert(loan, at: 0)
        persist()
        NotificationManager.scheduleLoanReminders(loan)
        return loan
    }

    func delete(_ loan: Loan) {
        loans.removeAll { $0.id == loan.id }
        persist()
        NotificationManager.cancelLoanReminders(loan.id)
    }

    func replaceAll(_ list: [Loan]) {
        loans = list.sorted { $0.createdAt > $1.createdAt }
        persist()
        NotificationManager.rescheduleAllLoans(loans)
    }

    /// Record a payment toward a loan (partial or full).
    func addPayment(to loan: Loan, amount: Double) {
        guard let i = loans.firstIndex(where: { $0.id == loan.id }), amount > 0 else { return }
        let capped = min(amount, loans[i].remaining)
        guard capped > 0 else { return }
        loans[i].payments.append(LoanPayment(amount: capped, date: Date()))
        loans[i].paidAmount += capped
        persist()
        NotificationManager.scheduleLoanReminders(loans[i])   // clears if now settled
        Haptics.success()
    }

    /// Mark a loan fully paid in one step.
    func markPaid(_ loan: Loan) {
        guard let i = loans.firstIndex(where: { $0.id == loan.id }) else { return }
        let rest = loans[i].remaining
        if rest > 0 {
            loans[i].payments.append(LoanPayment(amount: rest, date: Date()))
            loans[i].paidAmount = loans[i].amount
        }
        persist()
        NotificationManager.cancelLoanReminders(loans[i].id)  // settled: no reminders
        Haptics.success()
    }

    // MARK: Derived

    var overdueCount: Int { loans.filter { $0.status == .overdue }.count }
    var dueSoonCount: Int { loans.filter { $0.isDueSoon }.count }

    /// Outstanding totals (unsettled remaining), split by direction.
    var owedToMe: Double {
        loans.filter { $0.direction == .theyOweMe && !$0.isSettled }.reduce(0) { $0 + $1.remaining }
    }
    var iOwe: Double {
        loans.filter { $0.direction == .iOweThem && !$0.isSettled }.reduce(0) { $0 + $1.remaining }
    }

    /// Loans created within a period (for the daily export).
    func created(in period: ReportPeriod) -> [Loan] {
        let cal = Calendar.current
        let now = Date()
        return loans.filter { l in
            switch period {
            case .today: return cal.isDateInToday(l.createdAt)
            case .week:
                guard let weekAgo = cal.date(byAdding: .day, value: -7, to: now) else { return true }
                return l.createdAt >= weekAgo
            case .month:
                guard let monthAgo = cal.date(byAdding: .month, value: -1, to: now) else { return true }
                return l.createdAt >= monthAgo
            }
        }
    }

    // MARK: Persistence

    private func persist() {
        if let data = try? JSONEncoder().encode(loans) {
            try? data.write(to: url, options: [.atomic])
        }
    }

    private func load() {
        guard let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode([Loan].self, from: data) else { return }
        loans = decoded
    }
}
