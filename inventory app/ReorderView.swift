//
//  ReorderView.swift
//  inventory app
//
//  Bundles every low/out-of-stock product into a purchase order, grouped by
//  supplier. Each group can be shared as a PDF or sent straight to the
//  supplier's WhatsApp with a prefilled order message.
//

import SwiftUI

struct ReorderView: View {
    @Environment(InventoryStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @AppStorage("businessName") private var businessName = ""

    /// Editable order quantity per product (defaults to the suggested amount).
    @State private var orderQty: [UUID: Double] = [:]
    @State private var shareItem: ShareItem?

    private var groups: [(supplier: String, items: [InventoryItem])] {
        store.reorderGroups()
    }

    var body: some View {
        NavigationStack {
            Group {
                if groups.isEmpty {
                    ContentUnavailableView {
                        Label("reorder.allStocked".loc, systemImage: "checkmark.seal.fill")
                    } description: {
                        Text("reorder.allStockedHint".loc)
                    }
                } else {
                    list
                }
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("reorder.title".loc)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("settings.done".loc) { dismiss() }
                }
                if !groups.isEmpty {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            shareAll()
                        } label: {
                            Label("reorder.shareAll".loc, systemImage: "square.and.arrow.up")
                        }
                    }
                }
            }
            .sheet(item: $shareItem) { ShareSheet(items: [$0.url]) }
            .onAppear(perform: seedQuantities)
        }
    }

    private var list: some View {
        List {
            ForEach(groups, id: \.supplier) { group in
                Section {
                    ForEach(group.items) { item in
                        reorderRow(item)
                    }
                    actionRow(for: group)
                } header: {
                    HStack {
                        Text(group.supplier)
                        Spacer()
                        Text("\(group.items.count) \("reorder.items".loc)")
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(Color(.systemGroupedBackground))
    }

    // MARK: Rows

    private func reorderRow(_ item: InventoryItem) -> some View {
        let qty = orderQty[item.id] ?? item.suggestedReorderQty
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Image(systemName: item.category.icon)
                    .foregroundStyle(item.category.color)
                    .frame(width: 34, height: 34)
                    .background(item.category.color.opacity(0.14), in: Circle())
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.name).font(.subheadline.weight(.semibold)).lineLimit(1)
                    Text("\(item.formattedQuantity) \("reorder.inStock".loc)  •  \("reorder.alertAt".loc) \(InventoryItem.formatQty(item.lowStockThreshold, unit: item.unit))")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                StatusBadge(status: item.status)
            }

            HStack(spacing: 14) {
                Text("reorder.order".loc).font(.caption).foregroundStyle(.secondary)
                Spacer()
                stepButton("minus") {
                    orderQty[item.id] = max(0, qty - (item.unit == .kg ? 0.5 : 1))
                }
                Text(InventoryItem.formatQty(qty, unit: item.unit))
                    .font(.headline.weight(.bold))
                    .frame(minWidth: 46)
                    .contentTransition(.numericText(value: qty))
                stepButton("plus") {
                    orderQty[item.id] = qty + (item.unit == .kg ? 0.5 : 1)
                }
            }
        }
        .padding(.vertical, 4)
    }

    private func stepButton(_ icon: String, _ action: @escaping () -> Void) -> some View {
        Button {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) { action() }
            Haptics.tap()
        } label: {
            Image(systemName: icon)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(Theme.accent)
                .frame(width: 34, height: 34)
                .background(Theme.accent.opacity(0.14), in: Circle())
        }
        .buttonStyle(.plain)
    }

    private func actionRow(for group: (supplier: String, items: [InventoryItem])) -> some View {
        let contact = group.items.first(where: { WhatsApp.looksLikePhone($0.supplierContact) })?.supplierContact ?? ""
        return HStack(spacing: 12) {
            Button {
                shareGroup(group)
            } label: {
                Label("reorder.sharePO".loc, systemImage: "doc.fill")
                    .font(.caption.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(Theme.accent.opacity(0.14), in: Capsule())
                    .foregroundStyle(Theme.accent)
            }
            .buttonStyle(.plain)

            if WhatsApp.looksLikePhone(contact) {
                Button {
                    sendWhatsApp(group, contact: contact)
                } label: {
                    Label("reorder.whatsapp".loc, systemImage: "paperplane.fill")
                        .font(.caption.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(Color(hex: "10B981").opacity(0.15), in: Capsule())
                        .foregroundStyle(Color(hex: "10B981"))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.vertical, 4)
    }

    // MARK: Building the order

    private func seedQuantities() {
        for group in groups {
            for item in group.items where orderQty[item.id] == nil {
                orderQty[item.id] = item.suggestedReorderQty
            }
        }
    }

    private func poGroup(from group: (supplier: String, items: [InventoryItem])) -> POGroup {
        let contact = group.items.first(where: { !$0.supplierContact.trimmingCharacters(in: .whitespaces).isEmpty })?.supplierContact ?? ""
        let lines = group.items.compactMap { item -> POItem? in
            let qty = orderQty[item.id] ?? item.suggestedReorderQty
            guard qty > 0 else { return nil }      // skip anything set to 0
            return POItem(name: item.name, sku: item.sku, inStock: item.quantity, orderQty: qty)
        }
        return POGroup(supplier: group.supplier, supplierContact: contact, items: lines)
    }

    private func shareGroup(_ group: (supplier: String, items: [InventoryItem])) {
        let po = poGroup(from: group)
        guard !po.items.isEmpty,
              let url = PurchaseOrderPDF.make(business: businessName, groups: [po], date: Date())
        else { return }
        shareItem = ShareItem(url: url)
        Haptics.tap()
    }

    private func shareAll() {
        let pos = groups.map(poGroup(from:)).filter { !$0.items.isEmpty }
        guard !pos.isEmpty,
              let url = PurchaseOrderPDF.make(business: businessName, groups: pos, date: Date())
        else { return }
        shareItem = ShareItem(url: url)
        Haptics.tap()
    }

    private func sendWhatsApp(_ group: (supplier: String, items: [InventoryItem]), contact: String) {
        let po = poGroup(from: group)
        guard !po.items.isEmpty else { return }

        let biz = businessName.trimmingCharacters(in: .whitespaces)
        var text = biz.isEmpty ? "Order request:\n\n" : "*\(biz)* — order request:\n\n"
        for it in po.items {
            text += "• \(it.name) ×\(StockMovement.fmt(it.orderQty))\n"
        }
        let total = po.items.reduce(0) { $0 + $1.orderQty }
        text += "\nTotal: \(StockMovement.fmt(total))\nThanks!"

        if let url = WhatsApp.url(phone: contact, text: text) {
            UIApplication.shared.open(url)
            Haptics.tap()
        }
    }
}

#Preview {
    ReorderView().environment(InventoryStore())
}
