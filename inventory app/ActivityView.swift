//
//  ActivityView.swift
//  inventory app
//

import SwiftUI

struct ActivityView: View {
    @Environment(InventoryStore.self) private var store
    @State private var confirmClear = false

    private var grouped: [(day: Date, moves: [StockMovement])] {
        Dictionary(grouping: store.movements) {
            Calendar.current.startOfDay(for: $0.date)
        }
        .map { (day: $0.key, moves: $0.value.sorted { $0.date > $1.date }) }
        .sorted { $0.day > $1.day }
    }

    var body: some View {
        NavigationStack {
            Group {
                if store.movements.isEmpty {
                    ContentUnavailableView("No activity yet",
                                           systemImage: "clock.arrow.circlepath",
                                           description: Text("Stock changes — restocks, sales and edits — will show up here."))
                } else {
                    List {
                        ForEach(grouped, id: \.day) { section in
                            Section(header: Text(sectionTitle(section.day))) {
                                ForEach(section.moves) { move in
                                    MovementRow(move: move)
                                }
                            }
                        }
                    }
                    .listStyle(.insetGrouped)
                    .scrollContentBackground(.hidden)
                    .background(Color(.systemGroupedBackground))
                }
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Activity")
            .toolbar {
                if !store.movements.isEmpty {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button(role: .destructive) { confirmClear = true } label: {
                            Image(systemName: "trash")
                        }
                    }
                }
            }
            .confirmationDialog("Clear all history?",
                                isPresented: $confirmClear, titleVisibility: .visible) {
                Button("Clear History", role: .destructive) { store.clearHistory() }
                Button("Cancel", role: .cancel) { }
            } message: {
                Text("This removes the movement log only. Your products and quantities are not affected.")
            }
        }
    }

    private func sectionTitle(_ day: Date) -> String {
        if Calendar.current.isDateInToday(day) { return "Today" }
        if Calendar.current.isDateInYesterday(day) { return "Yesterday" }
        return day.formatted(date: .abbreviated, time: .omitted)
    }
}

struct MovementRow: View {
    let move: StockMovement

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: move.reason.icon)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(move.reason.tint)
                .frame(width: 38, height: 38)
                .background(move.reason.tint.opacity(0.15), in: Circle())

            VStack(alignment: .leading, spacing: 2) {
                Text(move.itemName).font(.subheadline.weight(.semibold)).lineLimit(1)
                Text("\(move.reason.rawValue) • \(move.date.formatted(date: .omitted, time: .shortened))")
                    .font(.caption).foregroundStyle(.secondary)
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 2) {
                Text(move.changeLabel)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(move.changeColor)
                Text("→ \(move.resultingQuantity)")
                    .font(.caption2).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }
}

#Preview {
    ActivityView().environment(InventoryStore())
}
