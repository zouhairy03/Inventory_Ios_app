//
//  QuickScanView.swift
//  inventory app
//

import SwiftUI

struct QuickScanView: View {
    @Environment(InventoryStore.self) private var store
    @Environment(ReceiptStore.self) private var receiptStore
    @Environment(AIKeyStore.self) private var aiKey
    @Environment(\.dismiss) private var dismiss

    @AppStorage("businessName") private var businessName = ""

    // AI price suggestion (sell mode)
    @State private var suggestingPrice = false
    @State private var priceSuggestionWhy: String?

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
        let change: Double
        let newQty: Double
    }

    // Mode / quick-step
    @State private var mode: Mode
    @State private var step: Double = 1
    @FocusState private var priceFocused: Bool
    @State private var keyboardHeight: CGFloat = 0

    /// Guided sell flow: scanning → just added an item → finished (success).
    enum SellStep { case scanning, added, success }
    @State private var sellStep: SellStep = .scanning
    @State private var lastAddedLine: SaleLine?     // for the "Added ✓" screen

    init(initialMode: Mode = .receive) {
        _mode = State(initialValue: initialMode)
    }

    // Pending confirmation (receive / sell)
    @State private var pendingItem: InventoryItem?
    @State private var pendingQty: Double = 1
    @State private var pendingPrice: Double = 0     // negotiated price per unit

    // Who the document is for (buyer for sell, supplier for receive)
    @State private var partyName = ""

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
            || (mode != .check && sellStep != .scanning)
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
                if mode != .check && sellStep == .added { addedOverlay }
                if mode != .check && sellStep == .success { successOverlay }
            }
        }
        .background(.black)
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: pendingItem?.id)
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: checkItem?.id)
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: showNotFound)
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: sellStep)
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
                Text("scan.quickScan".loc).font(.headline).foregroundStyle(.white)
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
                    Text("scan.stepLabel".loc).foregroundStyle(.white.opacity(0.8)).font(.subheadline)
                    ForEach([1, 5, 10], id: \.self) { value in
                        Button {
                            step = Double(value); Haptics.tap()
                        } label: {
                            Text("\(value)")
                                .font(.subheadline.weight(.bold))
                                .frame(width: 44, height: 34)
                                .background(Int(step) == value ? AnyShapeStyle(mode.tint) : AnyShapeStyle(.ultraThinMaterial),
                                            in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .foregroundStyle(Int(step) == value ? .white : .white.opacity(0.9))
                        }
                    }
                    Text("scan.defaultQty".loc)
                        .font(.caption2).foregroundStyle(.white.opacity(0.6))
                    Spacer()
                }
            } else {
                HStack {
                    Image(systemName: "info.circle")
                        .foregroundStyle(.white.opacity(0.8))
                    Text("scan.checkHint".loc)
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
                title: "sell.receipt".loc,
                detail: "\(StockMovement.fmt(saleCart.reduce(0){$0+$1.quantity})) item(s)  •  \(saleCart.reduce(0){$0+$1.lineTotal}.asCurrency)",
                buttonTitle: "scan.finish".loc,
                clear: { withAnimation { saleCart.removeAll(); partyName = "" } },
                action: { finishSale() }
            )
            .padding(.bottom, 10)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        } else if mode == .receive, !receiveLog.isEmpty {
            summaryBar(
                title: "scan.receivedSession".loc,
                detail: "\(receiveLog.count) product(s)  •  \(StockMovement.fmt(receiveLog.reduce(0){$0+$1.quantity})) unit(s)",
                buttonTitle: "scan.finish".loc,
                clear: { withAnimation { receiveLog.removeAll(); partyName = "" } },
                action: { finishSale() }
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
            TextField(mode == .sell ? "sell.buyerName".loc : "scan.supplierName".loc, text: $partyName)
                .font(.subheadline)
                .padding(10)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 10))
                .foregroundStyle(.white)
            Button(action: action) {
                Label(buttonTitle, systemImage: "doc.badge.plus")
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
                Text("scan.checkEmpty".loc)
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
                        Text("\(last.change > 0 ? "+" : "")\(StockMovement.fmt(last.change))  •  now \(StockMovement.fmt(last.newQty)) in stock")
                            .font(.caption).foregroundStyle(.white.opacity(0.8))
                    }
                    Spacer()
                }
                .padding()
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .transition(.move(edge: .bottom).combined(with: .opacity))
            } else {
                Text("scan.addEmpty".loc)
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
            if let item = pendingItem {
                // Scrollable so the full card (price field, AI button, actions)
                // stays reachable when the keyboard pushes up. We pad the bottom
                // by the keyboard height so the action buttons clear it.
                ScrollViewReader { proxy in
                    ScrollView {
                        confirmCard(item)
                            .padding(.vertical, 24)
                            .padding(.bottom, keyboardHeight)
                            .frame(maxWidth: .infinity)
                    }
                    .scrollDismissesKeyboard(.interactively)
                    .scrollBounceBehavior(.basedOnSize)
                    .onChange(of: keyboardHeight) { _, h in
                        if h > 0 {
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                                withAnimation { proxy.scrollTo("confirmActions", anchor: .bottom) }
                            }
                        }
                    }
                }
            }
        }
        .transition(.opacity)
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { note in
            if let frame = note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect {
                withAnimation(.easeOut(duration: 0.25)) { keyboardHeight = frame.height }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            withAnimation(.easeOut(duration: 0.25)) { keyboardHeight = 0 }
        }
    }

    private func confirmCard(_ item: InventoryItem) -> some View {
        let resulting = mode == .receive ? item.quantity + pendingQty
                                         : item.quantity - pendingQty
        // Sell: block if nothing entered, or if asking for more than we have in
        // stock (can't sell what you don't have). Receive: block only if nothing.
        let notEnoughStock = mode == .sell && pendingQty > item.quantity
        let blocked = pendingQty <= 0 || notEnoughStock

        return VStack(spacing: 18) {
            productIcon(item)

            VStack(spacing: 4) {
                Text(mode.verb).font(.subheadline.weight(.semibold)).foregroundStyle(mode.tint)
                Text(item.name).font(.title3.bold()).multilineTextAlignment(.center).lineLimit(2)
                Text(item.sku).font(.caption).foregroundStyle(.secondary)
            }

            // Editable quantity (decimals allowed for kg)
            HStack(spacing: 18) {
                circleStep("minus") { pendingQty = max(stepUnit, pendingQty - stepUnit) }
                TextField("", value: $pendingQty, format: .number)
                    .keyboardType(item.unit == .kg ? .decimalPad : .numberPad)
                    .multilineTextAlignment(.center)
                    .font(.system(size: 36, weight: .bold, design: .rounded))
                    .frame(minWidth: 90)
                    .onChange(of: pendingQty) { _, v in if v < 0 { pendingQty = 0 } }
                circleStep("plus") { pendingQty += stepUnit }
            }
            Text(item.unit.labelKey.loc)
                .font(.caption).foregroundStyle(.secondary)

            HStack(spacing: 8) {
                ForEach([5, 10, 25, 50], id: \.self) { v in
                    Button { pendingQty = Double(v); Haptics.tap() } label: {
                        Text("\(v)")
                            .font(.caption.weight(.bold))
                            .frame(width: 46, height: 30)
                            .background(Color(.tertiarySystemFill), in: Capsule())
                            .foregroundStyle(.primary)
                    }
                }
            }

            // Negotiated price per unit (editable — we haggle every sale).
            HStack {
                Text(mode == .sell ? "sell.unitPrice".loc : "scan.costEach".loc)
                    .font(.subheadline).foregroundStyle(.secondary)
                Spacer()
                TextField("\(Int(mode == .receive ? item.cost : item.price))", value: $pendingPrice, format: .number)
                    .keyboardType(.decimalPad)
                    .focused($priceFocused)
                    .multilineTextAlignment(.trailing)
                    .font(.title3.weight(.semibold))
                    .frame(maxWidth: 110)
                Text("\(Loc.currency)/\(item.unit.labelKey.loc)")
                    .font(.caption).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 4)

            // In sell mode, show the buy cost as a reminder + live margin, so
            // you know what you paid while negotiating the sale price.
            if mode == .sell {
                HStack {
                    Text("\("scan.yourCost".loc): \(item.cost.asNumber) \(Loc.currency)/\(item.unit.labelKey.loc)")
                        .font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    if pendingPrice > 0 {
                        let margin = pendingPrice - item.cost
                        Text("\("scan.margin".loc): \(margin.asNumber) \(Loc.currency)")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(margin >= 0 ? Color(hex: "10B981") : Color(hex: "EF4444"))
                    }
                }
                .padding(.horizontal, 4)

                // AI price suggestion — backup during negotiation.
                if aiKey.hasKey {
                    Button {
                        suggestPrice(for: item)
                    } label: {
                        HStack(spacing: 6) {
                            if suggestingPrice {
                                ProgressView().controlSize(.small)
                            } else {
                                Image(systemName: "sparkles")
                            }
                            Text(suggestingPrice ? "price.thinking".loc : "price.askAI".loc)
                                .font(.caption.weight(.semibold))
                        }
                        .padding(.horizontal, 12).padding(.vertical, 7)
                        .background(Color(hex: "A855F7").opacity(0.14), in: Capsule())
                        .foregroundStyle(Color(hex: "A855F7"))
                    }
                    .disabled(suggestingPrice)
                    .padding(.horizontal, 4)

                    if let why = priceSuggestionWhy {
                        Text(why)
                            .font(.caption2).foregroundStyle(.secondary)
                            .padding(.horizontal, 4)
                            .transition(.opacity)
                    }
                }
            }

            if pendingPrice > 0 {
                Text("\("sell.lineTotal".loc): \((Double(pendingQty) * pendingPrice).asCurrency)")
                    .font(.subheadline.weight(.semibold)).foregroundStyle(mode.tint)
            }

            HStack(spacing: 18) {
                qtyPill("Now", value: item.quantity, highlight: false, tint: mode.tint)
                Image(systemName: "arrow.right").foregroundStyle(.secondary)
                qtyPill("After", value: max(0, resulting), highlight: true, tint: mode.tint)
            }

            if notEnoughStock {
                Text(String(format: "scan.notEnough".loc,
                            "\(item.formattedQuantity) \(item.unit.labelKey.loc)"))
                    .font(.caption.weight(.semibold)).foregroundStyle(Color(hex: "EF4444"))
                    .multilineTextAlignment(.center)
            } else if blocked {
                Text(mode == .sell ? "scan.outOfStock".loc : "scan.noChange".loc)
                    .font(.caption).foregroundStyle(.secondary)
            }

            HStack(spacing: 12) {
                Button { cancelConfirm() } label: {
                    Text("common.cancel".loc)
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity).padding(.vertical, 13)
                        .background(Color(.tertiarySystemFill), in: Capsule())
                        .foregroundStyle(.primary)
                }
                Button { confirm(item) } label: {
                    Text("\(mode.verb) \(mode == .receive ? "+" : "−")\(InventoryItem.formatQty(pendingQty, unit: item.unit))")
                        .font(.subheadline.weight(.bold))
                        .frame(maxWidth: .infinity).padding(.vertical, 13)
                        .background(mode.tint, in: Capsule())
                        .foregroundStyle(.white)
                        .opacity(blocked ? 0.5 : 1)
                }
                .disabled(blocked)
            }
            .buttonStyle(PressableStyle())
            .id("confirmActions")
            .padding(.bottom, priceFocused ? 12 : 0)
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
                Text("scan.sellingPrice".loc).font(.caption2).foregroundStyle(.secondary)
            }

            HStack(spacing: 12) {
                checkTile("In stock", "\(item.formattedQuantity)", item.status.color, "cube.box.fill")
                checkTile("Cost", item.cost.asCurrency, Color(hex: "0EA5E9"), "arrow.down.circle.fill")
                checkTile("Margin", "\(Int(item.marginPercent * 100))%",
                          item.unitMargin >= 0 ? Color(hex: "10B981") : Color(hex: "EF4444"),
                          "chart.line.uptrend.xyaxis")
            }

            StatusBadge(status: item.status)

            Button { checkItem = nil; Haptics.tap() } label: {
                Text("common.done".loc)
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

    private func qtyPill(_ label: String, value: Double, highlight: Bool, tint: Color) -> some View {
        VStack(spacing: 2) {
            Text(StockMovement.fmt(value)).font(.title2.bold()).foregroundStyle(highlight ? tint : .primary)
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
                Text("scan.noMatch".loc).font(.headline)
                Text("scan.noMatchBody".loc)
                    .font(.subheadline).foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                Button { showNotFound = false; Haptics.tap() } label: {
                    Text("scan.scanAgain".loc)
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

    // MARK: Step: "Added ✓" — scan another or finish

    private var addedOverlay: some View {
        ZStack {
            Color.black.opacity(0.6).ignoresSafeArea()
            VStack(spacing: 16) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 54)).foregroundStyle(Color(hex: "10B981"))
                Text("scan.added".loc).font(.title3.bold())

                // Full list of everything added so far — tap any row to fix it or
                // remove it (not just the last one).
                let items = mode == .sell ? saleCart : receiveLog
                if !items.isEmpty {
                    ScrollView {
                        VStack(spacing: 8) {
                            ForEach(Array(items.enumerated()), id: \.offset) { idx, line in
                                addedItemRow(line, index: idx)
                            }
                        }
                    }
                    .frame(maxHeight: 220)
                }

                // Running tally so far (receipt for sell, goods for receive).
                Text(stepTally)
                    .font(.caption).foregroundStyle(.secondary)

                // Optional name — buyer (sell) or supplier (receive).
                TextField(mode == .sell ? "sell.buyerName".loc : "scan.supplierName".loc, text: $partyName)
                    .textInputAutocapitalization(.words)
                    .font(.subheadline)
                    .padding(11)
                    .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 11))

                Button {
                    withAnimation { sellStep = .scanning }     // back to camera
                    Haptics.tap()
                } label: {
                    Label("scan.scanAnother".loc, systemImage: "qrcode.viewfinder")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity).padding(.vertical, 14)
                        .background(Theme.brand, in: Capsule())
                        .foregroundStyle(.white)
                }
                .buttonStyle(PressableStyle())

                Button {
                    finishSale()
                } label: {
                    Label("scan.finish".loc, systemImage: "checkmark.seal.fill")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity).padding(.vertical, 14)
                        .background(Color(hex: "10B981"), in: Capsule())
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
        .transition(.opacity)
    }

    // A row in the "Added" list: item summary + Fix (re-enter) and Remove buttons.
    private func addedItemRow(_ line: SaleLine, index: Int) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(line.qtyText)\(line.unitLabel.isEmpty ? "" : " \(line.unitLabel)") × \(line.name)")
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                Text(line.lineTotal.asCurrency)
                    .font(.caption).foregroundStyle(Theme.accent)
            }
            Spacer()
            Button {
                fixItem(at: index)
            } label: {
                Image(systemName: "pencil")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Color(hex: "F59E0B"))
                    .frame(width: 34, height: 34)
                    .background(Color(hex: "F59E0B").opacity(0.14), in: Circle())
            }
            Button {
                removeItem(at: index)
            } label: {
                Image(systemName: "trash")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Color(hex: "EF4444"))
                    .frame(width: 34, height: 34)
                    .background(Color(hex: "EF4444").opacity(0.14), in: Circle())
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 12))
    }

    /// Reverse an item's stock change and remove it from the cart/log.
    /// Returns the product (refreshed) and the line that was removed.
    @discardableResult
    private func reverseItem(at index: Int) -> (item: InventoryItem, line: SaleLine)? {
        let list = mode == .sell ? saleCart : receiveLog
        guard index >= 0, index < list.count else { return nil }
        let line = list[index]
        guard let item = store.items.first(where: { $0.name == line.name }) else { return nil }
        // Sale removed stock → add back; receive added stock → take back out.
        let reverseDelta = mode == .sell ? line.quantity : -line.quantity
        store.adjustQuantity(item, by: reverseDelta, reason: .adjustment, note: "Edit scan")
        if mode == .sell { saleCart.remove(at: index) } else { receiveLog.remove(at: index) }
        let fresh = store.items.first(where: { $0.name == line.name }) ?? item
        return (fresh, line)
    }

    /// Fix an item: reverse it, then reopen its confirm card prefilled to re-enter.
    private func fixItem(at index: Int) {
        guard let (item, line) = reverseItem(at: index) else { return }
        pendingQty = line.quantity
        pendingPrice = line.unitPrice
        priceSuggestionWhy = nil
        pendingItem = item
        withAnimation { sellStep = .scanning }
        Haptics.tap()
    }

    /// Remove an item entirely (reverse stock, drop the line). If the list becomes
    /// empty, go back to the camera.
    private func removeItem(at index: Int) {
        reverseItem(at: index)
        let list = mode == .sell ? saleCart : receiveLog
        if list.isEmpty { withAnimation { sellStep = .scanning } }
        Haptics.tap()
    }

    // Running tally line for the "Added ✓" step, per mode.
    private var stepTally: String {
        if mode == .sell {
            return "\(StockMovement.fmt(saleCart.reduce(0){$0+$1.quantity})) \("sell.itemsInCart".loc)  •  \(saleCart.reduce(0){$0+$1.lineTotal}.asCurrency)"
        } else {
            return "\(receiveLog.count) \("scan.products".loc)  •  \(StockMovement.fmt(receiveLog.reduce(0){$0+$1.quantity})) \("scan.units".loc)"
        }
    }

    // MARK: Step: success summary (after Finish)

    private var successOverlay: some View {
        ZStack {
            Color.black.opacity(0.7).ignoresSafeArea()
            VStack(spacing: 16) {
                Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: 58)).foregroundStyle(Color(hex: "10B981"))
                Text(mode == .sell ? "scan.saleComplete".loc : "scan.receiveComplete".loc)
                    .font(.title2.bold())
                if !partyName.trimmingCharacters(in: .whitespaces).isEmpty {
                    Text(partyName).font(.subheadline).foregroundStyle(.secondary)
                }

                // Summary lines (sell shows money totals, receive shows quantities).
                VStack(spacing: 8) {
                    ForEach(activeLines) { line in
                        HStack {
                            Text("\(line.qtyText)\(line.unitLabel.isEmpty ? "" : " \(line.unitLabel)") × \(line.name)")
                                .font(.subheadline)
                            Spacer()
                            if mode == .sell {
                                Text(line.lineTotal.asCurrency).font(.subheadline.weight(.semibold))
                            }
                        }
                    }
                    Divider()
                    HStack {
                        Text(mode == .sell ? "receipt.total".loc : "scan.totalUnits".loc).font(.headline)
                        Spacer()
                        if mode == .sell {
                            Text(saleCart.reduce(0){$0+$1.lineTotal}.asCurrency)
                                .font(.headline).foregroundStyle(Color(hex: "10B981"))
                        } else {
                            Text("\(StockMovement.fmt(receiveLog.reduce(0){$0+$1.quantity}))")
                                .font(.headline).foregroundStyle(Color(hex: "0EA5E9"))
                        }
                    }
                }
                .padding(.vertical, 4)

                Button {
                    sharePDFForCompletedSale()
                } label: {
                    Label("scan.shareReceipt".loc, systemImage: "square.and.arrow.up")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity).padding(.vertical, 14)
                        .background(Theme.brand, in: Capsule())
                        .foregroundStyle(.white)
                }
                .buttonStyle(PressableStyle())

                Button {
                    startNextBuyer()
                } label: {
                    Text(mode == .sell ? "scan.newSale".loc : "scan.newReceive".loc)
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity).padding(.vertical, 13)
                        .background(Color(.tertiarySystemFill), in: Capsule())
                        .foregroundStyle(.primary)
                }
                .buttonStyle(PressableStyle())

                Button { dismiss() } label: {
                    Text("scan.done".loc).font(.subheadline).foregroundStyle(.secondary)
                }
            }
            .padding(24)
            .frame(maxWidth: 360)
            .background(Color(.secondarySystemGroupedBackground),
                        in: RoundedRectangle(cornerRadius: 26, style: .continuous))
            .padding(.horizontal, 20)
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
                Text("common.openSettings".loc).font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 22).padding(.vertical, 12)
                    .background(Theme.brand, in: Capsule()).foregroundStyle(.white)
            }
            Button("common.close".loc) { dismiss() }.foregroundStyle(.white.opacity(0.8))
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
        // Sell uses the selling price; receive uses the cost paid to the supplier.
        pendingPrice = mode == .receive ? item.cost : item.price
        priceSuggestionWhy = nil
        // On receive, pre-fill the supplier from the product if we have one saved
        // and the user hasn't already typed a name for this batch.
        if mode == .receive,
           partyName.trimmingCharacters(in: .whitespaces).isEmpty,
           !item.supplierName.trimmingCharacters(in: .whitespaces).isEmpty {
            partyName = item.supplierName
        }
        pendingItem = item
    }

    /// Increment for the +/- steppers: 0.5 for kg (loose weight), 1 otherwise.
    private var stepUnit: Double {
        (pendingItem?.unit == .kg) ? 0.5 : 1
    }

    /// Ask the AI to suggest a sale price for this product, then fill it in.
    private func suggestPrice(for item: InventoryItem) {
        guard let key = aiKey.key, !suggestingPrice else { return }
        suggestingPrice = true
        priceSuggestionWhy = nil
        dismissKeyboard()

        let recent = AIChatService.recentSalePrices(for: item, store: store)
        let prompt = AIChatService.pricePrompt(
            productName: item.name, cost: item.cost,
            unit: item.unit.labelKey.loc, currency: Loc.currency,
            defaultPrice: item.price, recentPrices: recent)
        let service = AIChatService(apiKey: key)
        let convo = [ChatMessage(role: .user, text: "Suggest a price.")]

        Task {
            do {
                let reply = try await service.send(history: convo, systemPrompt: prompt)
                await MainActor.run {
                    if let parsed = AIChatService.parsePrice(reply) {
                        withAnimation {
                            pendingPrice = parsed.price
                            priceSuggestionWhy = parsed.why.isEmpty ? nil : parsed.why
                        }
                        Haptics.success()
                    } else {
                        priceSuggestionWhy = "price.failed".loc
                    }
                    suggestingPrice = false
                }
            } catch {
                await MainActor.run {
                    priceSuggestionWhy = error.localizedDescription
                    suggestingPrice = false
                }
            }
        }
    }

    private func cancelConfirm() {
        dismissKeyboard()
        pendingItem = nil
        Haptics.tap()
    }

    /// Apply the change only after the user confirms.
    private func confirm(_ item: InventoryItem) {
        dismissKeyboard()
        // Safety: never sell more than is in stock, and never apply zero.
        guard pendingQty > 0 else { return }
        if mode == .sell, pendingQty > item.quantity { Haptics.tap(); return }
        let delta = mode == .receive ? pendingQty : -pendingQty
        let fallback = mode == .receive ? item.cost : item.price
        let price = pendingPrice > 0 ? pendingPrice : fallback
        // Sell: the entered price is the SALE price (unitPrice).
        // Receive: the entered price is the COST paid (unitCost).
        store.adjustQuantity(item, by: delta,
                             reason: mode == .receive ? .restock : .sale,
                             note: "Quick scan",
                             unitPrice: mode == .sell ? price : nil,
                             unitCost: mode == .receive ? price : nil)
        let newQty = store.item(forSKU: item.sku)?.quantity ?? item.quantity
        let applied = newQty - item.quantity
        last = ScanResult(name: item.name, change: applied, newQty: newQty)

        if mode == .sell && applied < 0 {
            let line = SaleLine(name: item.name, quantity: -applied, unitPrice: price,
                                unitLabel: item.unit.labelKey.loc)
            addLine(to: &saleCart, name: item.name, qty: -applied, price: price,
                    unit: item.unit.labelKey.loc)
            lastAddedLine = line
            pendingItem = nil
            withAnimation { sellStep = .added }      // → "Added ✓" step
            Haptics.success()
            return
        } else if mode == .receive && applied > 0 {
            let line = SaleLine(name: item.name, quantity: applied, unitPrice: price,
                                unitLabel: item.unit.labelKey.loc)
            addLine(to: &receiveLog, name: item.name, qty: applied, price: price,
                    unit: item.unit.labelKey.loc)
            lastAddedLine = line
            pendingItem = nil
            withAnimation { sellStep = .added }      // same guided flow for receive
            Haptics.success()
            return
        }
        Haptics.success()
        pendingItem = nil
    }

    private func addLine(to list: inout [SaleLine], name: String, qty: Double, price: Double, unit: String) {
        if let i = list.firstIndex(where: { $0.name == name }) {
            list[i].quantity += qty
        } else {
            list.append(SaleLine(name: name, quantity: qty, unitPrice: price, unitLabel: unit))
        }
    }

    // MARK: Guided finish (sell + receive)

    private var activeLines: [SaleLine] { mode == .sell ? saleCart : receiveLog }

    /// Finish: save the document (sale or receive) to the Receipts page, then
    /// show the success summary (does NOT clear yet — the summary needs it).
    private func finishSale() {
        guard !activeLines.isEmpty else { return }
        receiptStore.save(kind: mode == .sell ? .sale : .receive,
                          business: businessName, buyer: partyName,
                          lines: activeLines, date: Date())
        withAnimation { sellStep = .success }
        Haptics.success()
    }

    /// Share/print the completed document's PDF from the success screen.
    private func sharePDFForCompletedSale() {
        let now = Date()
        if mode == .sell {
            let receipt = WholesaleReceipt(business: businessName, buyer: partyName,
                                           lines: saleCart, date: now)
            if let url = WholesaleReceiptPDF.make(receipt) { shareItem = ShareItem(url: url) }
        } else {
            let receipt = WholesaleReceipt(business: businessName, buyer: partyName,
                                           lines: receiveLog, date: now, isReceive: true)
            if let url = WholesaleReceiptPDF.make(receipt) { shareItem = ShareItem(url: url) }
        }
        Haptics.tap()
    }

    /// Reset everything for the next buyer/supplier and return to scanning.
    private func startNextBuyer() {
        withAnimation {
            saleCart.removeAll()
            receiveLog.removeAll()
            partyName = ""
            lastAddedLine = nil
            sellStep = .scanning
        }
        Haptics.tap()
    }

    /// Save the session as a receipt (Sale or Receive) into the Receipts page,
    /// then offer the PDF to share. Clears the session afterward.
    private func finishDocument(kind: ReceiptKind, lines: [SaleLine]) {
        guard !lines.isEmpty else { return }
        let now = Date()
        receiptStore.save(kind: kind, business: businessName,
                          buyer: partyName, lines: lines, date: now)

        // On receive: remember the supplier on each product so it auto-fills next
        // time. We save it when the product has no supplier yet, or it changed.
        if kind == .receive {
            let supplier = partyName.trimmingCharacters(in: .whitespaces)
            if !supplier.isEmpty {
                for line in lines {
                    if var prod = store.items.first(where: { $0.name == line.name }),
                       prod.supplierName.trimmingCharacters(in: .whitespaces) != supplier {
                        prod.supplierName = supplier
                        store.update(prod)
                    }
                }
            }
        }

        // Build a shareable PDF — both sale and receive get price + QR + total.
        if kind == .sale {
            let receipt = WholesaleReceipt(business: businessName, buyer: partyName,
                                           lines: lines, date: now)
            if let url = WholesaleReceiptPDF.make(receipt) { shareItem = ShareItem(url: url) }
        } else {
            let receipt = WholesaleReceipt(business: businessName, buyer: partyName,
                                           lines: lines, date: now, isReceive: true)
            if let url = WholesaleReceiptPDF.make(receipt) { shareItem = ShareItem(url: url) }
        }

        withAnimation {
            saleCart.removeAll(); receiveLog.removeAll(); partyName = ""
        }
        Haptics.success()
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
                                           description: Text("scan.tryDifferent".loc))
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
                                    Text("\(item.sku)  •  \(item.formattedQuantity) in stock")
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
            .navigationTitle("add.title".loc)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("common.cancel".loc) { dismiss() }
                }
            }
        }
    }
}
