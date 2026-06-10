//
//  LoansView.swift
//  inventory app
//
//  Loans UI shown inside the Expenses tab: outstanding totals, a list of loans
//  with status, add-loan, and per-loan detail with partial payments.
//

import SwiftUI

// MARK: - Loans section (embedded in Expenses tab)

struct LoansSection: View {
    @Environment(LoanStore.self) private var loanStore
    @State private var showAdd = false
    @State private var detail: Loan?

    var body: some View {
        Group {
            // Outstanding totals
            Section {
                HStack(spacing: 12) {
                    totalTile("loan.owedToMe".loc, loanStore.owedToMe, Color(hex: "10B981"), "arrow.down.left")
                    totalTile("loan.iOwe".loc, loanStore.iOwe, Color(hex: "EF4444"), "arrow.up.right")
                }
                .listRowInsets(EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 12))
            } header: {
                HStack {
                    Text("loan.title".loc)
                    Spacer()
                    Button {
                        showAdd = true; Haptics.tap()
                    } label: {
                        Label("loan.add".loc, systemImage: "plus.circle.fill").font(.caption)
                    }
                }
            }

            if loanStore.loans.isEmpty {
                Section {
                    ContentUnavailableView("loan.empty".loc, systemImage: "person.2.fill",
                                           description: Text("loan.emptyHint".loc))
                }
            } else {
                Section("loan.all".loc) {
                    ForEach(loanStore.loans) { loan in
                        Button { detail = loan } label: { loanRow(loan) }
                            .buttonStyle(.plain)
                    }
                    .onDelete { idx in
                        idx.map { loanStore.loans[$0] }.forEach { loanStore.delete($0) }
                    }
                }
            }
        }
        .sheet(isPresented: $showAdd) {
            AddLoanView().environment(loanStore)
        }
        .sheet(item: $detail) { loan in
            LoanDetailView(loan: loan).environment(loanStore)
        }
    }

    private func totalTile(_ title: String, _ value: Double, _ tint: Color, _ icon: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: icon).foregroundStyle(tint)
            Text(value.asCurrency).font(.subheadline.weight(.bold)).minimumScaleFactor(0.6).lineLimit(1)
            Text(title).font(.caption2).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(tint.opacity(0.10), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func loanRow(_ loan: Loan) -> some View {
        HStack(spacing: 12) {
            Image(systemName: loan.direction.icon)
                .foregroundStyle(Color(hex: loan.direction.tintHex))
                .frame(width: 30, height: 30)
                .background(Color(hex: loan.direction.tintHex).opacity(0.15), in: Circle())
            VStack(alignment: .leading, spacing: 3) {
                Text(loan.person.isEmpty ? "—" : loan.person)
                    .font(.subheadline.weight(.semibold)).lineLimit(1)
                HStack(spacing: 6) {
                    statusTag(loan.status)
                    Text(loan.dueDate.formatted(Date.FormatStyle(date: .abbreviated, time: .omitted).locale(Loc.locale)))
                        .font(.caption2).foregroundStyle(.secondary)
                }
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(loan.remaining.asCurrency).font(.subheadline.weight(.bold))
                if loan.paidAmount > 0 && !loan.isSettled {
                    Text("\("loan.of".loc) \(loan.amount.asCurrency)")
                        .font(.caption2).foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, 2)
    }

    private func statusTag(_ status: LoanStatus) -> some View {
        Text(status.labelKey.loc)
            .font(.caption2.weight(.bold))
            .padding(.horizontal, 6).padding(.vertical, 2)
            .background(Color(hex: status.tintHex).opacity(0.15), in: Capsule())
            .foregroundStyle(Color(hex: status.tintHex))
    }
}

// MARK: - Add loan

struct AddLoanView: View {
    @Environment(LoanStore.self) private var loanStore
    @Environment(\.dismiss) private var dismiss

    @State private var person = ""
    @State private var amount: Double?
    @State private var direction: LoanDirection = .theyOweMe
    @State private var note = ""
    @State private var dueDate = Calendar.current.date(byAdding: .day, value: 7, to: Date()) ?? Date()

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("loan.direction".loc, selection: $direction) {
                        ForEach(LoanDirection.allCases) { d in
                            Text(d.labelKey.loc).tag(d)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                Section("loan.person".loc) {
                    TextField("loan.personPlaceholder".loc, text: $person)
                        .textInputAutocapitalization(.words)
                }

                Section("loan.amount".loc) {
                    HStack {
                        TextField("0.00", value: $amount, format: .number)
                            .keyboardType(.decimalPad)
                            .font(.title3.weight(.semibold))
                        Text(Loc.currency).foregroundStyle(.secondary)
                    }
                }

                Section {
                    DatePicker("loan.dueDate".loc, selection: $dueDate, displayedComponents: .date)
                }

                Section("loan.note".loc) {
                    TextField("loan.notePlaceholder".loc, text: $note, axis: .vertical)
                        .lineLimit(1...3)
                }
            }
            .navigationTitle("loan.add".loc)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("common.cancel".loc) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("common.save".loc) { save() }
                        .disabled((amount ?? 0) <= 0 || person.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }

    private func save() {
        guard let amt = amount, amt > 0 else { return }
        loanStore.add(person: person, amount: amt, direction: direction, note: note, dueDate: dueDate)
        // Ask for notification permission, then (re)schedule so the very first
        // loan's reminders register even though permission was just granted.
        Task {
            _ = await NotificationManager.requestAuthorization()
            await MainActor.run { NotificationManager.rescheduleAllLoans(loanStore.loans) }
        }
        Haptics.success()
        dismiss()
    }
}

// MARK: - Loan detail (with partial payments)

struct LoanDetailView: View {
    let loan: Loan
    @Environment(LoanStore.self) private var loanStore
    @Environment(\.dismiss) private var dismiss

    @State private var payAmount: Double?

    // Re-fetch live so payments update the view.
    private var live: Loan { loanStore.loans.first { $0.id == loan.id } ?? loan }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent("loan.person".loc, value: live.person)
                    LabeledContent("loan.direction".loc, value: live.direction.labelKey.loc)
                    HStack {
                        Text("loan.statusLabel".loc)
                        Spacer()
                        Label(live.status.labelKey.loc, systemImage: live.status.icon)
                            .foregroundStyle(Color(hex: live.status.tintHex))
                            .font(.subheadline.weight(.semibold))
                    }
                    LabeledContent("loan.dueDate".loc,
                                   value: live.dueDate.formatted(Date.FormatStyle(date: .abbreviated, time: .omitted).locale(Loc.locale)))
                    if !live.note.isEmpty {
                        LabeledContent("loan.note".loc, value: live.note)
                    }
                }

                Section("loan.balance".loc) {
                    LabeledContent("loan.amount".loc, value: live.amount.asCurrency)
                    LabeledContent("loan.paid".loc, value: live.paidAmount.asCurrency)
                    HStack {
                        Text("loan.remaining".loc).fontWeight(.bold)
                        Spacer()
                        Text(live.remaining.asCurrency).fontWeight(.bold)
                            .foregroundStyle(live.isSettled ? Color(hex: "10B981") : .primary)
                    }
                }

                if !live.isSettled {
                    Section("loan.recordPayment".loc) {
                        HStack {
                            TextField("0.00", value: $payAmount, format: .number)
                                .keyboardType(.decimalPad)
                            Text(Loc.currency).foregroundStyle(.secondary)
                        }
                        Button("loan.addPayment".loc) {
                            if let amt = payAmount, amt > 0 {
                                loanStore.addPayment(to: live, amount: amt)
                                payAmount = nil
                            }
                        }
                        .disabled((payAmount ?? 0) <= 0)
                        Button("loan.markPaid".loc) {
                            loanStore.markPaid(live)
                        }
                        .foregroundStyle(Color(hex: "10B981"))
                    }
                }

                if !live.payments.isEmpty {
                    Section("loan.payments".loc) {
                        ForEach(live.payments) { p in
                            HStack {
                                Text(p.date.formatted(Date.FormatStyle(date: .abbreviated, time: .shortened).locale(Loc.locale)))
                                    .font(.subheadline)
                                Spacer()
                                Text(p.amount.asCurrency).fontWeight(.semibold)
                            }
                        }
                    }
                }
            }
            .navigationTitle(live.remaining.asCurrency)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("settings.done".loc) { dismiss() }
                }
            }
        }
    }
}
