//
//  FastSellView.swift
//  inventory app
//
//  The fast wholesale sell pad. Built for speed at the market: pick a product,
//  type the quantity and the agreed price (negotiated per buyer / per day),
//  confirm, and the stock count drops live. Each buyer's sales collect into a
//  cart you can turn into a QR receipt at the end.
//
//  Boxes-left is front and centre (the #1 thing to see while selling).
//

import SwiftUI

struct FastSellView: View {
    @Environment(InventoryStore.self) private var store
    @Environment(ReceiptStore.self) private var receiptStore
    @Environment(\.dismiss) private var dismiss
    @AppStorage("businessName") private var businessName = ""

    // The product currently being sold.
    @State private var selected: InventoryItem?
    @State private var qtyText = ""
    @State private var priceText = ""

    // The current buyer's running cart (each confirmed line).
    @State private var cart: [SaleLine] = []
    @State private var buyer = ""

    @State private var search = ""
    @State private var receiptItem: ShareItem?
    @State private var flash: String?

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if let item = boundSelected {
                    sellPad(for: item)
                } else {
                    productGrid
                }

                if !cart.isEmpty {
                    cartBar
                }
            }
            .navigationTitle("sell.title".loc)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("settings.done".loc) { dismiss() }
                }
            }
            .sheet(item: $receiptItem) { item in
                ShareSheet(items: [item.url])
            }
            .overlay(alignment: .top) {
                if let flash {
                    Text(flash)
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 16).padding(.vertical, 10)
                        .background(Color(hex: "10B981"), in: Capsule())
                        .foregroundStyle(.white)
                        .padding(.top, 8)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
        }
    }

    // Re-fetch the live item from the store so its quantity stays current.
    private var boundSelected: InventoryItem? {
        guard let sel = selected else { return nil }
        return store.items.first { $0.id == sel.id }
    }

    // MARK: Product grid (pick what to sell)

    private var productGrid: some View {
        ScrollView {
            let cols = [GridItem(.adaptive(minimum: 150), spacing: 12)]
            LazyVGrid(columns: cols, spacing: 12) {
                ForEach(filtered) { item in
                    Button {
                        pick(item)
                    } label: {
                        productTile(item)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(16)
        }
        .searchable(text: $search, prompt: "sell.searchProducts".loc)
    }

    private var filtered: [InventoryItem] {
        let q = search.trimmingCharacters(in: .whitespaces).lowercased()
        let base = store.items.sorted { $0.name < $1.name }
        guard !q.isEmpty else { return base }
        return base.filter { $0.name.lowercased().contains(q) || $0.sku.lowercased().contains(q) }
    }

    private func productTile(_ item: InventoryItem) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: item.category.icon)
                    .foregroundStyle(item.category.color)
                    .frame(width: 34, height: 34)
                    .background(item.category.color.opacity(0.15), in: RoundedRectangle(cornerRadius: 9))
                Spacer()
                StatusBadge(status: item.status)
            }
            Text(item.name).font(.subheadline.weight(.semibold)).lineLimit(1)

            // Boxes left — the headline number.
            HStack(spacing: 4) {
                Text("\(item.quantity)")
                    .font(.title2.weight(.bold))
                    .foregroundStyle(item.status.color)
                Text(item.unit.labelKey.loc)
                    .font(.caption).foregroundStyle(.secondary)
                Text("sell.left".loc).font(.caption).foregroundStyle(.secondary)
            }
            Text("\("sell.suggested".loc) \(item.price.asCurrency)")
                .font(.caption2).foregroundStyle(.secondary)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    // MARK: Sell pad (enter qty + price for the selected product)

    private func sellPad(for item: InventoryItem) -> some View {
        ScrollView {
            VStack(spacing: 18) {
                // Header: product + live stock.
                VStack(spacing: 6) {
                    Text(item.name).font(.title2.bold())
                    HStack(spacing: 5) {
                        Text("sell.inStock".loc).font(.subheadline).foregroundStyle(.secondary)
                        Text("\(item.quantity)")
                            .font(.title3.weight(.bold)).foregroundStyle(item.status.color)
                        Text(item.unit.labelKey.loc).font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                .padding(.top, 10)

                // Quantity + price inputs.
                HStack(spacing: 12) {
                    inputBox(title: "sell.quantity".loc, text: $qtyText,
                             placeholder: "0", suffix: item.unit.labelKey.loc)
                    inputBox(title: "sell.unitPrice".loc, text: $priceText,
                             placeholder: "\(Int(item.price))",
                             suffix: "\(Loc.currency)/\(item.unit.labelKey.loc)")
                }
                .padding(.horizontal, 16)

                // Live line total.
                if let total = lineTotal {
                    Text("\("sell.lineTotal".loc): \(total.asCurrency)")
                        .font(.headline)
                        .foregroundStyle(Theme.accent)
                }

                // Quick price chips (suggested + common rounding).
                quickPrices(for: item)

                // Add-to-cart / confirm.
                Button {
                    addLine(for: item)
                } label: {
                    Label("sell.addToReceipt".loc, systemImage: "plus.circle.fill")
                        .fontWeight(.semibold)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 15)
                        .background(canAdd ? Theme.brand : LinearGradient(colors: [.gray, .gray], startPoint: .leading, endPoint: .trailing),
                                    in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .foregroundStyle(.white)
                }
                .disabled(!canAdd)
                .padding(.horizontal, 16)

                Button {
                    withAnimation { selected = nil; qtyText = ""; priceText = "" }
                } label: {
                    Text("sell.backToProducts".loc).font(.subheadline)
                }
                .padding(.top, 4)
            }
            .padding(.bottom, 20)
        }
    }

    private func inputBox(title: String, text: Binding<String>, placeholder: String, suffix: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            HStack {
                TextField(placeholder, text: text)
                    .keyboardType(.decimalPad)
                    .font(.title3.weight(.semibold))
                Text(suffix).font(.subheadline).foregroundStyle(.secondary)
            }
            .padding(12)
            .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
        }
    }

    private func quickPrices(for item: InventoryItem) -> some View {
        let base = item.price
        let options = [base, (base/5).rounded()*5, (base+5), (base+10)]
            .filter { $0 > 0 }
        let unique = Array(Set(options)).sorted()
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(unique, id: \.self) { p in
                    Button {
                        priceText = "\(Int(p))"; Haptics.tap()
                    } label: {
                        Text(p.asCurrency)
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 12).padding(.vertical, 7)
                            .background(Theme.accent.opacity(0.12), in: Capsule())
                            .foregroundStyle(Theme.accent)
                    }
                }
            }
            .padding(.horizontal, 16)
        }
    }

    // MARK: Cart bar (current buyer's receipt in progress)

    private var cartBar: some View {
        VStack(spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(cartUnits) \("sell.itemsInCart".loc)")
                        .font(.caption).foregroundStyle(.secondary)
                    Text(cartTotal.asCurrency).font(.title3.bold())
                }
                Spacer()
                Button {
                    finishReceipt()
                } label: {
                    Label("sell.receipt".loc, systemImage: "qrcode")
                        .fontWeight(.semibold)
                        .padding(.horizontal, 16).padding(.vertical, 12)
                        .background(Theme.brand, in: RoundedRectangle(cornerRadius: 12))
                        .foregroundStyle(.white)
                }
            }
            TextField("sell.buyerName".loc, text: $buyer)
                .font(.subheadline)
                .padding(10)
                .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 10))
        }
        .padding(14)
        .background(.ultraThinMaterial)
    }

    // MARK: Logic

    private var lineTotal: Double? {
        guard let q = Int(qtyText), q > 0, let p = Double(priceText), p > 0 else { return nil }
        return Double(q) * p
    }

    private var canAdd: Bool {
        guard let item = boundSelected, let q = Int(qtyText), q > 0,
              let p = Double(priceText), p > 0 else { return false }
        return q <= item.quantity
    }

    private var cartUnits: Int { cart.reduce(0) { $0 + $1.quantity } }
    private var cartTotal: Double { cart.reduce(0) { $0 + $1.lineTotal } }

    private func pick(_ item: InventoryItem) {
        withAnimation { selected = item }
        qtyText = ""
        priceText = "\(Int(item.price))"   // prefill the suggested price; editable
        Haptics.tap()
    }

    private func addLine(for item: InventoryItem) {
        guard let q = Int(qtyText), q > 0, let p = Double(priceText), p > 0 else { return }
        // Commit the sale to the store now (stock drops live).
        guard store.sell(item, qty: q, unitPrice: p, buyer: buyer) != nil else { return }
        cart.append(SaleLine(name: item.name, quantity: q, unitPrice: p))
        showFlash("\("sell.sold".loc) \(q)× \(item.name)")
        withAnimation { selected = nil; qtyText = ""; priceText = "" }
    }

    private func finishReceipt() {
        let now = Date()
        // Persist to history first so it can be looked up later by QR.
        receiptStore.save(business: businessName, buyer: buyer, lines: cart, date: now)

        let receipt = WholesaleReceipt(business: businessName, buyer: buyer,
                                       lines: cart, date: now)
        if let url = WholesaleReceiptPDF.make(receipt) {
            receiptItem = ShareItem(url: url)
        }
        // Clear the cart for the next buyer after sharing.
        cart.removeAll()
        buyer = ""
    }

    private func showFlash(_ msg: String) {
        withAnimation { flash = msg }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) {
            withAnimation { flash = nil }
        }
    }
}

#Preview {
    FastSellView()
        .environment(InventoryStore())
        .environment(ReceiptStore())
}
