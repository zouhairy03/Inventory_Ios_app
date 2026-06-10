//
//  ExpensesView.swift
//  inventory app
//
//  The Expenses tab. Shows the real net-profit summary (revenue − cost of goods
//  − expenses) for a period, lets you log one-off expenses, and lists them.
//

import SwiftUI

struct ExpensesView: View {
    @Environment(InventoryStore.self) private var store
    @Environment(ExpenseStore.self) private var expenseStore
    @Environment(LoanStore.self) private var loanStore

    @State private var period: ReportPeriod = .today
    @State private var showAdd = false

    var body: some View {
        NavigationStack {
            List {
                periodPicker
                netProfitSummary
                expenseBreakdown
                expenseList
                LoansSection()
            }
            .navigationTitle("expense.title".loc)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showAdd = true; Haptics.tap() } label: {
                        Image(systemName: "plus")
                    }
                }
            }
            .sheet(isPresented: $showAdd) {
                AddExpenseView()
                    .environment(expenseStore)
            }
        }
    }

    // MARK: Period

    private var periodPicker: some View {
        Section {
            Picker("expense.period".loc, selection: $period) {
                ForEach(ReportPeriod.allCases) { p in
                    Text(periodLabel(p)).tag(p)
                }
            }
            .pickerStyle(.segmented)
        }
        .listRowBackground(Color.clear)
    }

    private func periodLabel(_ p: ReportPeriod) -> String {
        switch p {
        case .today: return "period.today".loc
        case .week:  return "period.week".loc
        case .month: return "period.month".loc
        }
    }

    // MARK: Net profit summary

    private var stats: InventoryStore.SalesStats { store.salesStats(period) }
    private var expensesTotal: Double { expenseStore.total(in: period) }
    private var netProfit: Double { stats.profit - expensesTotal }

    private var netProfitSummary: some View {
        Section {
            summaryRow("expense.revenue".loc, stats.revenue, Color(hex: "10B981"))
            summaryRow("expense.costOfGoods".loc, -costOfGoods, Color(hex: "EF4444"))
            summaryRow("expense.grossProfit".loc, stats.profit, Color(hex: "0EA5E9"), bold: true)
            summaryRow("expense.expenses".loc, -expensesTotal, Color(hex: "F59E0B"))

            HStack {
                Text("expense.netProfit".loc).font(.headline)
                Spacer()
                Text(netProfit.asCurrency)
                    .font(.title3.weight(.bold))
                    .foregroundStyle(netProfit >= 0 ? Color(hex: "10B981") : Color(hex: "EF4444"))
            }
            .padding(.vertical, 2)
        } header: {
            Text("expense.summary".loc)
        } footer: {
            Text("expense.summaryHint".loc)
        }
    }

    // Cost of goods = revenue − gross profit (derived from per-sale stats).
    private var costOfGoods: Double { stats.revenue - stats.profit }

    private func summaryRow(_ title: String, _ value: Double, _ color: Color, bold: Bool = false) -> some View {
        HStack {
            Text(title).fontWeight(bold ? .semibold : .regular)
            Spacer()
            Text(value.asCurrency)
                .fontWeight(bold ? .bold : .regular)
                .foregroundStyle(color)
        }
    }

    // MARK: Breakdown

    @ViewBuilder
    private var expenseBreakdown: some View {
        let rows = expenseStore.breakdown(in: period)
        if !rows.isEmpty {
            Section("expense.byCategory".loc) {
                ForEach(rows, id: \.category) { row in
                    HStack {
                        Image(systemName: row.category.icon)
                            .foregroundStyle(Color(hex: row.category.tintHex))
                            .frame(width: 28)
                        Text(row.category.nameKey.loc)
                        Spacer()
                        Text(row.total.asCurrency).foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    // MARK: List

    @ViewBuilder
    private var expenseList: some View {
        let items = expenseStore.filtered(period)
        if items.isEmpty {
            Section {
                ContentUnavailableView("expense.empty".loc,
                                       systemImage: "tray",
                                       description: Text("expense.emptyHint".loc))
            }
        } else {
            Section("expense.recent".loc) {
                ForEach(items) { e in
                    HStack(spacing: 12) {
                        Image(systemName: e.category.icon)
                            .foregroundStyle(Color(hex: e.category.tintHex))
                            .frame(width: 30, height: 30)
                            .background(Color(hex: e.category.tintHex).opacity(0.15), in: Circle())
                        VStack(alignment: .leading, spacing: 2) {
                            Text(e.category.nameKey.loc).font(.subheadline.weight(.semibold))
                            if !e.note.isEmpty {
                                Text(e.note).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                            }
                            Text(e.date.formatted(Date.FormatStyle(date: .abbreviated, time: .shortened).locale(Loc.locale)))
                                .font(.caption2).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(e.amount.asCurrency).font(.subheadline.weight(.bold))
                    }
                    .padding(.vertical, 2)
                }
                .onDelete { idx in
                    idx.map { items[$0] }.forEach { expenseStore.delete($0) }
                }
            }
        }
    }
}

// MARK: - Add expense

struct AddExpenseView: View {
    @Environment(ExpenseStore.self) private var expenseStore
    @Environment(\.dismiss) private var dismiss

    @State private var amount: Double?
    @State private var category: ExpenseCategory = .transport
    @State private var note = ""
    @State private var date = Date()

    var body: some View {
        NavigationStack {
            Form {
                Section("expense.amount".loc) {
                    HStack {
                        TextField("0.00", value: $amount, format: .number)
                            .keyboardType(.decimalPad)
                            .font(.title3.weight(.semibold))
                        Text(Loc.currency).foregroundStyle(.secondary)
                    }
                }

                Section("expense.category".loc) {
                    Picker("expense.category".loc, selection: $category) {
                        ForEach(ExpenseCategory.allCases) { c in
                            Label(c.nameKey.loc, systemImage: c.icon).tag(c)
                        }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                }

                Section("expense.note".loc) {
                    TextField("expense.notePlaceholder".loc, text: $note, axis: .vertical)
                        .lineLimit(1...3)
                }

                Section {
                    DatePicker("expense.date".loc, selection: $date,
                               displayedComponents: [.date, .hourAndMinute])
                }
            }
            .navigationTitle("expense.add".loc)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("common.cancel".loc) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("common.save".loc) { save() }
                        .disabled((amount ?? 0) <= 0)
                }
            }
        }
    }

    private func save() {
        guard let amt = amount, amt > 0 else { return }
        expenseStore.add(amount: amt, category: category, note: note, date: date)
        Haptics.success()
        dismiss()
    }
}

#Preview {
    ExpensesView()
        .environment(InventoryStore())
        .environment(ExpenseStore())
        .environment(LoanStore())
}
