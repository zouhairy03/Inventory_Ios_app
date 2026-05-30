//
//  QuickScanView.swift
//  inventory app
//

import SwiftUI

struct QuickScanView: View {
    @Environment(InventoryStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @AppStorage("businessName") private var businessName = ""

    enum Mode: String, CaseIterable, Identifiable {
        case receive = "Receive"
        case sell    = "Sell"
        case check   = "Check"
        var id: String { rawValue }
        var tint: Color {
            switch self {
            case .receive: return Color(hex: "10B981")
            case .sell:    return Color(hex: "EF4444")
            case .check:   return Color(hex: "0EA5E9")
            }
        }
        var verb: String {
            switch self {
            case .receive: return "Receive"
            case .sell:    return "Sell"
            case .check:   return "Check"
            }
        }
        var reticleIcon: String {
            switch self {
            case .receive: return "plus"
            case .sell:    return "minus"
            case .check:   return "magnifyingglass"
            }
        }
    }

    struct ScanResult: Identifiable {
        let id = UUID()
        let name: String
        let change: Int
        let newQty: Int
    }

    // Mode / quick-step
    @State private var mode: Mode = .receive
    @State private var step = 1

    // Pending confirmation (receive / sell)
    @State private var pendingItem: InventoryItem?
    @State private var pendingQty = 1

    // Price-check
    @State private var checkItem: InventoryItem?

    @State private var showNotFound = false
    @State private var showSearch = false

    // Running session
    @State private var saleCart: [SaleLine] = []      // sell mode receipt
    @State private var receiveLog: [SaleLine] = []     // receive mode summary

    @State private var last: ScanResult?
    @State private var errorMessage: String?
    @State private var shareItem: ShareItem?

    /// Pause the camera while any prompt/sheet is on screen.
    private var scannerPaused: Bool {
        pendingItem != nil || checkItem != nil || showNotFound || showSearch || shareItem != nil
    }

    var body: some View {
        ZStack {
            QRScannerView(paused: scannerPaused,
                          onFound: handle,
                          onFail: { errorMessage = $0 })
                .ignoresSafeArea()

            // Dark gradient so controls stay readable over the camera feed.
            LinearGradient(colors: [.black.opacity(0.55), .clear, .black.opacity(0.65)],
                           startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()

            if let errorMessage {
                cameraError(errorMessage)
            } else {
                VStack(spacing: 0) {
                    controls
                    Spacer()
                    reticle
                    Spacer()
                    sessionSummary
                    resultCard
                }
                .padding()
                .animation(.spring(response: 0.4, dampingFraction: 0.8), value: saleCart.count)
                .animation(.spring(response: 0.4, dampingFraction: 0.8), value: receiveLog.count)

                if pendingItem != nil { confirmOverlay }
                if checkItem != nil { checkOverlay }
                if showNotFound { notFoundOverlay }
            }
        }
        .background(.black)
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: pendingItem?.id)
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: checkItem?.id)
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: showNotFound)
        .sheet(item: $shareItem) { ShareSheet(items: [$0.url]) }
        .sheet(isPresented: $showSearch) {
            ProductSearchSheet(items: store.items) { picked in
                showSearch = false
                if mode == .check { checkItem = picked; Haptics.success() }
                else { openConfirm(for: picked) }
            }
        }
    }

    // MARK: Top controls

    private var controls: some View {
        VStack(spacing: 14) {
            HStack {
                Text("Quick Scan").font(.headline).foregroundStyle(.white)
                Spacer()
                Button { showSearch = true; Haptics.tap() } label: {
                    Image(systemName: "magnifyingglass")
                        .font(.headline.weight(.bold)).foregroundStyle(.white)
                        .frame(width: 38, height: 38)
                        .background(.ultraThinMaterial, in: Circle())
                }
                Button { dismiss() } label: {
                    Image(systemName: "xmark")
                        .font(.headline.weight(.bold)).foregroundStyle(.white)
                        .frame(width: 38, height: 38)
                        .background(.ultraThinMaterial, in: Circle())
                }
            }

            Picker("Mode", selection: $mode) {
                ForEach(Mode.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)

            if mode != .check {
                HStack(spacing: 10) {
                    Text("Step").foregroundStyle(.white.opacity(0.8)).font(.subheadline)
                    ForEach([1, 5, 10], id: \.self) { value in
                        Button {
                            step = value; Haptics.tap()
                        } label: {
                            Text("\(value)")
                                .font(.subheadline.weight(.bold))
                                .frame(width: 44, height: 34)
                                .background(step == value ? AnyShapeStyle(mode.tint) : AnyShapeStyle(.ultraThinMaterial),
                                            in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .foregroundStyle(step == value ? .white : .white.opacity(0.9))
                        }
                    }
                    Text("default qty per scan")
                        .font(.caption2).foregroundStyle(.white.opacity(0.6))
                    Spacer()
                }
            } else {
                HStack {
                    Image(systemName: "info.circle")
                        .foregroundStyle(.white.opacity(0.8))
                    Text("Scan to see price & stock — nothing is changed.")
                        .font(.caption).foregroundStyle(.white.opacity(0.8))
                    Spacer()
                }
            }
        }
        .padding()
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    // MARK: Reticle

    private var reticle: some View {
        RoundedRectangle(cornerRadius: 24, style: .continuous)
            .stroke(mode.tint, lineWidth: 3)
            .frame(width: 230, height: 230)
            .overlay(
                Image(systemName: mode.reticleIcon)
                    .font(.system(size: 42, weight: .bold))
                    .foregroundStyle(mode.tint.opacity(0.9))
            )
            .shadow(color: mode.tint.opacity(0.5), radius: 16)
            .animation(.spring(response: 0.3), value: mode)
    }

    // MARK: Session summary (sell receipt OR receiving log)

    @ViewBuilder
    private var sessionSummary: some View {
        if mode == .sell, !saleCart.isEmpty {
            summaryBar(
                title: "Receipt",
                detail: "\(saleCart.reduce(0){$0+$1.quantity}) item(s)  •  \(saleCart.reduce(0){$0+$1.lineTotal}.asCurrency)",
                buttonTitle: "Share Receipt (PDF)",
                clear: { withAnimation { saleCart.removeAll() } },
                action: { sharePDF(kind: .sale, lines: saleCart) }
            )
            .padding(.bottom, 10)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        } else if mode == .receive, !receiveLog.isEmpty {
            summaryBar(
                title: "Received this session",
                detail: "\(receiveLog.count) product(s)  •  \(receiveLog.reduce(0){$0+$1.quantity}) unit(s)",
                buttonTitle: "Share Received (PDF)",
                clear: { withAnimation { receiveLog.removeAll() } },
                action: { sharePDF(kind: .receiving, lines: receiveLog) }
            )
            .padding(.bottom, 10)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }

    private func summaryBar(title: String, detail: String, buttonTitle: String,
                            clear: @escaping () -> Void, action: @escaping () -> Void) -> some View {
        VStack(spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                    Text(detail).font(.caption).foregroundStyle(.white.opacity(0.8))
                }
                Spacer()
                Button { clear(); Haptics.tap() } label: {
                    Image(systemName: "trash")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.white.opacity(0.9))
                        .frame(width: 38, height: 38)
                        .background(.ultraThinMaterial, in: Circle())
                }
            }
            Button(action: action) {
                Label(buttonTitle, systemImage: "square.and.arrow.up")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(Theme.brand, in: Capsule())
                    .foregroundStyle(.white)
            }
            .buttonStyle(PressableStyle())
        }
        .padding()
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    // MARK: Result card (last applied change)

    private var resultCard: some View {
        Group {
            if mode == .check {
                Text("Scan a code or tap search to check a product")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.85))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 18)
            } else if let last {
                HStack(spacing: 14) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.title).foregroundStyle(mode.tint)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(last.name)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white).lineLimit(1)
                        Text("\(last.change > 0 ? "+" : "")\(last.change)  •  now \(last.newQty) in stock")
                            .font(.caption).foregroundStyle(.white.opacity(0.8))
                    }
                    Spacer()
                }
                .padding()
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .transition(.move(edge: .bottom).combined(with: .opacity))
            } else {
                Text("Scan a code or tap search to add manually")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.85))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 18)
            }
        }
        .animation(.spring(response: 0.4, dampingFraction: 0.8), value: last?.id)
    }

    // MARK: Confirmation overlay (with editable quantity)

    private var confirmOverlay: some View {
        ZStack {
            Color.black.opacity(0.55).ignoresSafeArea()
                .onTapGesture { dismissKeyboard() }
            if let item = pendingItem { confirmCard(item) }
        }
        .transition(.opacity)
    }

    private func confirmCard(_ item: InventoryItem) -> some View {
        let resulting = mode == .receive ? item.quantity + pendingQty
                                         : max(0, item.quantity - pendingQty)
        let blocked = resulting == item.quantity

        return VStack(spacing: 18) {
            productIcon(item)

            VStack(spacing: 4) {
                Text(mode.verb).font(.subheadline.weight(.semibold)).foregroundStyle(mode.tint)
                Text(item.name).font(.title3.bold()).multilineTextAlignment(.center).lineLimit(2)
                Text(item.sku).font(.caption).foregroundStyle(.secondary)
            }

            // Editable quantity
            HStack(spacing: 18) {
                circleStep("minus") { pendingQty = max(1, pendingQty - 1) }
                TextField("", value: $pendingQty, format: .number)
                    .keyboardType(.numberPad)
                    .multilineTextAlignment(.center)
                    .font(.system(size: 36, weight: .bold, design: .rounded))
                    .frame(minWidth: 90)
                    .onChange(of: pendingQty) { _, v in if v < 1 { pendingQty = 1 } }
                circleStep("plus") { pendingQty += 1 }
            }

            HStack(spacing: 8) {
                ForEach([5, 10, 25, 50], id: \.self) { v in
                    Button { pendingQty = v; Haptics.tap() } label: {
                        Text("\(v)")
                            .font(.caption.weight(.bold))
                            .frame(width: 46, height: 30)
                            .background(Color(.tertiarySystemFill), in: Capsule())
                            .foregroundStyle(.primary)
                    }
                }
            }

            HStack(spacing: 18) {
                qtyPill("Now", value: item.quantity, highlight: false, tint: mode.tint)
                Image(systemName: "arrow.right").foregroundStyle(.secondary)
                qtyPill("After", value: resulting, highlight: true, tint: mode.tint)
            }

            if blocked {
                Text(mode == .sell ? "This product is already out of stock." : "No change to apply.")
                    .font(.caption).foregroundStyle(.secondary)
            }

            HStack(spacing: 12) {
                Button { cancelConfirm() } label: {
                    Text("Cancel")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity).padding(.vertical, 13)
                        .background(Color(.tertiarySystemFill), in: Capsule())
                        .foregroundStyle(.primary)
                }
                Button { confirm(item) } label: {
                    Text("\(mode.verb) \(mode == .receive ? "+" : "−")\(pendingQty)")
                        .font(.subheadline.weight(.bold))
                        .frame(maxWidth: .infinity).padding(.vertical, 13)
                        .background(mode.tint, in: Capsule())
                        .foregroundStyle(.white)
                        .opacity(blocked ? 0.5 : 1)
                }
                .disabled(blocked)
            }
            .buttonStyle(PressableStyle())
        }
        .padding(24)
        .frame(maxWidth: 340)
        .background(Color(.secondarySystemGroupedBackground),
                    in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .padding(.horizontal, 24)
        .transition(.scale(scale: 0.92).combined(with: .opacity))
    }

    // MARK: Price-check overlay

    private var checkOverlay: some View {
        ZStack {
            Color.black.opacity(0.55).ignoresSafeArea()
                .onTapGesture { checkItem = nil }
            if let item = checkItem { checkCard(item) }
        }
        .transition(.opacity)
    }

    private func checkCard(_ item: InventoryItem) -> some View {
        VStack(spacing: 18) {
            productIcon(item)

            VStack(spacing: 4) {
                Text(item.name).font(.title3.bold()).multilineTextAlignment(.center).lineLimit(2)
                Text(item.sku).font(.caption).foregroundStyle(.secondary)
            }

            // Big price
            VStack(spacing: 2) {
                Text(item.price.asCurrency)
                    .font(.system(size: 34, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.accent)
                Text("selling price").font(.caption2).foregroundStyle(.secondary)
            }

            HStack(spacing: 12) {
                checkTile("In stock", "\(item.quantity)", item.status.color, "cube.box.fill")
                checkTile("Cost", item.cost.asCurrency, Color(hex: "0EA5E9"), "arrow.down.circle.fill")
                checkTile("Margin", "\(Int(item.marginPercent * 100))%",
                          item.unitMargin >= 0 ? Color(hex: "10B981") : Color(hex: "EF4444"),
                          "chart.line.uptrend.xyaxis")
            }

            StatusBadge(status: item.status)

            Button { checkItem = nil; Haptics.tap() } label: {
                Text("Done")
                    .font(.subheadline.weight(.bold))
                    .frame(maxWidth: .infinity).padding(.vertical, 13)
                    .background(Theme.brand, in: Capsule())
                    .foregroundStyle(.white)
            }
            .buttonStyle(PressableStyle())
        }
        .padding(24)
        .frame(maxWidth: 340)
        .background(Color(.secondarySystemGroupedBackground),
                    in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .padding(.horizontal, 24)
        .transition(.scale(scale: 0.92).combined(with: .opacity))
    }

    private func checkTile(_ title: String, _ value: String, _ tint: Color, _ icon: String) -> some View {
        VStack(spacing: 6) {
            Image(systemName: icon).font(.subheadline).foregroundStyle(tint)
            Text(value).font(.subheadline.weight(.bold)).minimumScaleFactor(0.5).lineLimit(1)
            Text(title).font(.caption2).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .background(tint.opacity(0.10), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func productIcon(_ item: InventoryItem) -> some View {
        Group {
            if item.hasPhoto, let ui = PhotoStore.image(for: item.id, version: item.photoVersion) {
                Image(uiImage: ui).resizable().scaledToFill()
            } else {
                ZStack {
                    LinearGradient(colors: [item.category.color, item.category.color.opacity(0.7)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing)
                    Image(systemName: item.category.icon)
                        .font(.title.weight(.semibold)).foregroundStyle(.white)
                }
            }
        }
        .frame(width: 66, height: 66)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private func circleStep(_ icon: String, _ action: @escaping () -> Void) -> some View {
        Button { action(); Haptics.tap() } label: {
            Image(systemName: icon)
                .font(.title3.weight(.bold))
                .foregroundStyle(mode.tint)
                .frame(width: 48, height: 48)
                .background(mode.tint.opacity(0.15), in: Circle())
        }
        .buttonStyle(PressableStyle())
    }

    private func qtyPill(_ label: String, value: Int, highlight: Bool, tint: Color) -> some View {
        VStack(spacing: 2) {
            Text("\(value)").font(.title2.bold()).foregroundStyle(highlight ? tint : .primary)
            Text(label).font(.caption2).foregroundStyle(.secondary)
        }
        .frame(minWidth: 64)
    }

    // MARK: Not-found overlay

    private var notFoundOverlay: some View {
        ZStack {
            Color.black.opacity(0.55).ignoresSafeArea()
            VStack(spacing: 16) {
                Image(systemName: "questionmark.circle.fill")
                    .font(.system(size: 46)).foregroundStyle(.orange)
                Text("No matching product").font(.headline)
                Text("This code isn't in your inventory yet. Add the product first, then scan it again.")
                    .font(.subheadline).foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                Button { showNotFound = false; Haptics.tap() } label: {
                    Text("Scan Again")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity).padding(.vertical, 13)
                        .background(Theme.brand, in: Capsule())
                        .foregroundStyle(.white)
                }
                .buttonStyle(PressableStyle())
            }
            .padding(24)
            .frame(maxWidth: 330)
            .background(Color(.secondarySystemGroupedBackground),
                        in: RoundedRectangle(cornerRadius: 26, style: .continuous))
            .padding(.horizontal, 28)
            .transition(.scale(scale: 0.92).combined(with: .opacity))
        }
        .transition(.opacity)
    }

    private func cameraError(_ message: String) -> some View {
        VStack(spacing: 18) {
            Image(systemName: "camera.fill").font(.system(size: 44)).foregroundStyle(.white.opacity(0.8))
            Text(message).font(.headline).foregroundStyle(.white)
                .multilineTextAlignment(.center).padding(.horizontal, 40)
            Button {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            } label: {
                Text("Open Settings").font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 22).padding(.vertical, 12)
                    .background(Theme.brand, in: Capsule()).foregroundStyle(.white)
            }
            Button("Close") { dismiss() }.foregroundStyle(.white.opacity(0.8))
        }
    }

    // MARK: Logic

    /// A code was detected — open the right overlay for the current mode.
    private func handle(_ code: String) {
        guard !scannerPaused else { return }
        guard let item = store.item(forSKU: code) else {
            showNotFound = true; Haptics.tap(); return
        }
        if mode == .check {
            checkItem = item
            Haptics.success()
        } else {
            openConfirm(for: item)
        }
    }

    private func openConfirm(for item: InventoryItem) {
        pendingQty = max(1, step)
        pendingItem = item
    }

    private func cancelConfirm() {
        dismissKeyboard()
        pendingItem = nil
        Haptics.tap()
    }

    /// Apply the change only after the user confirms.
    private func confirm(_ item: InventoryItem) {
        dismissKeyboard()
        let delta = mode == .receive ? pendingQty : -pendingQty
        store.adjustQuantity(item, by: delta,
                             reason: mode == .receive ? .restock : .sale,
                             note: "Quick scan")
        let newQty = store.item(forSKU: item.sku)?.quantity ?? item.quantity
        let applied = newQty - item.quantity
        last = ScanResult(name: item.name, change: applied, newQty: newQty)

        if mode == .sell && applied < 0 {
            addLine(to: &saleCart, name: item.name, qty: -applied, price: item.price)
        } else if mode == .receive && applied > 0 {
            addLine(to: &receiveLog, name: item.name, qty: applied, price: item.price)
        }
        Haptics.success()
        pendingItem = nil
    }

    private func addLine(to list: inout [SaleLine], name: String, qty: Int, price: Double) {
        if let i = list.firstIndex(where: { $0.name == name }) {
            list[i].quantity += qty
        } else {
            list.append(SaleLine(name: name, quantity: qty, unitPrice: price))
        }
    }

    private func sharePDF(kind: DocKind, lines: [SaleLine]) {
        if let url = ReceiptPDF.make(kind: kind, business: businessName, lines: lines, date: Date()) {
            shareItem = ShareItem(url: url)
        }
        Haptics.tap()
    }

    private func dismissKeyboard() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder),
                                        to: nil, from: nil, for: nil)
    }
}

// MARK: - Product search sheet (add to scan flow without a barcode)

struct ProductSearchSheet: View {
    let items: [InventoryItem]
    let onPick: (InventoryItem) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    private var results: [InventoryItem] {
        guard !query.isEmpty else { return items }
        return items.filter {
            $0.name.localizedCaseInsensitiveContains(query) ||
            $0.sku.localizedCaseInsensitiveContains(query)
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                if results.isEmpty {
                    ContentUnavailableView("No products",
                                           systemImage: "magnifyingglass",
                                           description: Text("Try a different name or SKU."))
                } else {
                    List(results) { item in
                        Button { onPick(item) } label: {
                            HStack(spacing: 12) {
                                if item.hasPhoto,
                                   let ui = PhotoStore.image(for: item.id, version: item.photoVersion) {
                                    Image(uiImage: ui).resizable().scaledToFill()
                                        .frame(width: 40, height: 40)
                                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                } else {
                                    Image(systemName: item.category.icon)
                                        .foregroundStyle(item.category.color)
                                        .frame(width: 40, height: 40)
                                        .background(item.category.color.opacity(0.14),
                                                    in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                }
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.name).font(.subheadline.weight(.semibold)).lineLimit(1)
                                    Text("\(item.sku)  •  \(item.quantity) in stock")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Image(systemName: "plus.circle.fill")
                                    .foregroundStyle(Theme.accent)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .searchable(text: $query, prompt: "Search name or SKU")
            .navigationTitle("Add Product")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
    }
}
