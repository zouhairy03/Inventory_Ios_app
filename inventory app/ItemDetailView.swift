//
//  ItemDetailView.swift
//  inventory app
//

import SwiftUI

struct ItemDetailView: View {
    @Environment(InventoryStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let item: InventoryItem
    @State private var showingEdit = false
    @State private var showingQR = false

    /// Always read the freshest copy from the store so quantity edits reflect live.
    private var current: InventoryItem {
        store.items.first(where: { $0.id == item.id }) ?? item
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                hero
                quantityCard

                HStack(spacing: 14) {
                    miniStat("Unit Price", current.price.asCurrency, "tag.fill")
                    miniStat("Total Value", current.totalValue.asCurrency, "banknote.fill")
                }

                qrCard

                detailsCard

                historyCard
            }
            .padding()
            .padding(.bottom, 24)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle(current.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("common.edit".loc) { showingEdit = true }
            }
        }
        .sheet(isPresented: $showingEdit) {
            AddEditItemView(editing: current)
        }
        .sheet(isPresented: $showingQR) {
            QRLabelSheet(item: current)
        }
    }

    // MARK: QR card

    private var qrCard: some View {
        Button {
            showingQR = true
            Haptics.tap()
        } label: {
            HStack(spacing: 16) {
                QRCodeView(string: current.sku, size: 72)
                    .padding(8)
                    .background(.white, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                VStack(alignment: .leading, spacing: 4) {
                    Text("detail.qrTitle".loc).font(.subheadline.weight(.semibold))
                    Text("detail.qrSubtitle".loc)
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.tertiary)
            }
        }
        .buttonStyle(.plain)
        .card()
    }

    // MARK: Hero

    private var hero: some View {
        VStack(spacing: 14) {
            Group {
                if current.hasPhoto, let ui = PhotoStore.image(for: current.id, version: current.photoVersion) {
                    Image(uiImage: ui)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 92, height: 92)
                        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
                } else {
                    Image(systemName: current.category.icon)
                        .font(.system(size: 44, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 92, height: 92)
                        .background(
                            LinearGradient(colors: [current.category.color,
                                                    current.category.color.opacity(0.7)],
                                           startPoint: .topLeading, endPoint: .bottomTrailing),
                            in: RoundedRectangle(cornerRadius: 26, style: .continuous)
                        )
                }
            }
            .shadow(color: current.category.color.opacity(0.4), radius: 14, y: 8)

            VStack(spacing: 6) {
                Text(current.name).font(.title3.bold()).multilineTextAlignment(.center)
                Text(current.sku).font(.caption).foregroundStyle(.secondary)
            }

            HStack(spacing: 8) {
                CategoryBadge(category: current.category)
                StatusBadge(status: current.status)
            }
        }
        .frame(maxWidth: .infinity)
        .card(padding: 22)
    }

    // MARK: Quantity controls

    private var quantityCard: some View {
        VStack(spacing: 16) {
            Text("detail.stockLevel".loc).font(.headline).frame(maxWidth: .infinity, alignment: .leading)

            HStack(spacing: 24) {
                stepperButton("minus", color: Color(hex: "EF4444")) {
                    store.adjustQuantity(current, by: current.unit == .kg ? -0.5 : -1)
                }

                VStack(spacing: 2) {
                    Text(current.formattedQuantity)
                        .font(.system(size: 46, weight: .bold, design: .rounded))
                        .contentTransition(.numericText(value: current.quantity))
                        .animation(.spring(response: 0.4, dampingFraction: 0.7),
                                   value: current.quantity)
                    Text(current.unit.labelKey.loc).font(.caption).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)

                stepperButton("plus", color: Color(hex: "10B981")) {
                    store.adjustQuantity(current, by: current.unit == .kg ? 0.5 : 1)
                }
            }

            // Threshold line
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color(.tertiarySystemFill))
                    Capsule()
                        .fill(current.status.color)
                        .frame(width: max(8, geo.size.width * current.stockFraction))
                        .animation(.spring, value: current.quantity)
                }
            }
            .frame(height: 8)

            Text("Low-stock alert set at \(InventoryItem.formatQty(current.lowStockThreshold, unit: current.unit)) \(current.unit.labelKey.loc)")
                .font(.caption).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .card()
    }

    private func stepperButton(_ icon: String, color: Color, action: @escaping () -> Void) -> some View {
        Button {
            action()
            Haptics.tap()
        } label: {
            Image(systemName: icon)
                .font(.title2.weight(.bold))
                .foregroundStyle(color)
                .frame(width: 56, height: 56)
                .background(color.opacity(0.15), in: Circle())
        }
        .buttonStyle(PressableStyle())
    }

    // MARK: Mini stat

    private func miniStat(_ title: String, _ value: String, _ icon: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: icon).foregroundStyle(Theme.accent)
            Text(value).font(.headline).minimumScaleFactor(0.6).lineLimit(1)
            Text(title).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    // MARK: Details

    private var detailsCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("detail.information".loc).font(.headline)
            row("detail.category".loc, current.category.nameKey.loc)
            Divider()
            row("detail.costPerUnit".loc, current.cost.asCurrency)
            row("detail.sellingPrice".loc, current.price.asCurrency)
            HStack {
                Text("detail.margin".loc).foregroundStyle(.secondary)
                Spacer()
                Text("\(current.unitMargin.asCurrency)  (\(Int(current.marginPercent * 100))%)")
                    .fontWeight(.semibold)
                    .foregroundStyle(current.unitMargin >= 0 ? Color(hex: "10B981") : Color(hex: "EF4444"))
            }
            .font(.subheadline)
            row("detail.potentialProfit".loc, current.potentialProfit.asCurrency)

            if !current.supplierName.trimmingCharacters(in: .whitespaces).isEmpty
                || !current.supplierContact.trimmingCharacters(in: .whitespaces).isEmpty {
                Divider()
                supplierRows
            }

            Divider()
            row("detail.dateAdded".loc, current.dateAdded.formatted(Date.FormatStyle(date: .abbreviated, time: .omitted).locale(Loc.locale)))
            if !current.notes.isEmpty {
                Divider()
                VStack(alignment: .leading, spacing: 4) {
                    Text("detail.notes".loc).font(.subheadline).foregroundStyle(.secondary)
                    Text(current.notes).font(.subheadline)
                }
            }

            Button(role: .destructive) {
                store.delete(current)
                Haptics.tap()
                dismiss()
            } label: {
                Label("detail.deleteProduct".loc, systemImage: "trash")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(Color(hex: "EF4444").opacity(0.12), in: Capsule())
                    .foregroundStyle(Color(hex: "EF4444"))
            }
            .buttonStyle(PressableStyle())
            .padding(.top, 4)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    @ViewBuilder
    private var supplierRows: some View {
        let name = current.supplierName.trimmingCharacters(in: .whitespaces)
        let contact = current.supplierContact.trimmingCharacters(in: .whitespaces)
        if !name.isEmpty { row("detail.supplier".loc, name) }
        if !contact.isEmpty {
            HStack {
                Text("detail.contact".loc).foregroundStyle(.secondary)
                Spacer()
                if WhatsApp.looksLikePhone(contact),
                   let url = WhatsApp.url(phone: contact,
                                          text: "Hello, I'd like to order \(current.name).") {
                    Link(destination: url) {
                        HStack(spacing: 5) {
                            Text(contact).fontWeight(.medium)
                            Image(systemName: "arrow.up.right.circle.fill")
                        }
                        .foregroundStyle(Color(hex: "10B981"))
                    }
                } else {
                    Text(contact).fontWeight(.medium)
                }
            }
            .font(.subheadline)
        }
    }

    // MARK: History

    private var historyCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("detail.stockHistory".loc).font(.headline)
            let moves = store.history(for: current)
            if moves.isEmpty {
                Text("detail.noMovements".loc)
                    .font(.subheadline).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                ForEach(moves.prefix(8)) { move in
                    HStack(spacing: 12) {
                        Image(systemName: move.reason.icon)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(move.reason.tint)
                            .frame(width: 32, height: 32)
                            .background(move.reason.tint.opacity(0.15), in: Circle())
                        VStack(alignment: .leading, spacing: 1) {
                            Text(move.reason.rawValue).font(.subheadline.weight(.medium))
                            Text(move.date.formatted(Date.FormatStyle(date: .abbreviated, time: .shortened).locale(Loc.locale)))
                                .font(.caption2).foregroundStyle(.secondary)
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 1) {
                            Text(move.changeLabel)
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(move.changeColor)
                            // Show the actual price for sales/restocks so the
                            // history reminds you what each sale went for.
                            if move.reason == .sale && move.unitPrice > 0 {
                                Text("@ \(Int(move.unitPrice)) \(Loc.currency)")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    if move.id != moves.prefix(8).last?.id { Divider() }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private func row(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title).foregroundStyle(.secondary)
            Spacer()
            Text(value).fontWeight(.medium)
        }
        .font(.subheadline)
    }
}
