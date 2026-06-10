//
//  StockTakeView.swift
//  inventory app
//
//  Audit mode: scan (or search) each product, enter the physical count, and
//  the app shows discrepancies against the system figure. Apply all corrections
//  at once and optionally share a stock-take report PDF.
//

import SwiftUI

struct StockTakeView: View {
    @Environment(InventoryStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @AppStorage("businessName") private var businessName = ""

    struct CountEntry: Identifiable {
        let id: UUID            // == item id
        var item: InventoryItem
        var expected: Double    // system quantity at the time it was counted
        var counted: Double
        var diff: Double { counted - expected }
    }

    @State private var counts: [CountEntry] = []

    // Count-entry prompt
    @State private var pendingItem: InventoryItem?
    @State private var pendingCount = 0.0

    @State private var showNotFound = false
    @State private var showSearch = false
    @State private var showReview = false
    @State private var shareItem: ShareItem?
    @State private var errorMessage: String?

    private var scannerPaused: Bool {
        pendingItem != nil || showNotFound || showSearch || showReview || shareItem != nil
    }

    var body: some View {
        ZStack {
            QRScannerView(paused: scannerPaused,
                          onFound: handle,
                          onFail: { errorMessage = $0 })
                .ignoresSafeArea()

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
                    sessionBar
                }
                .padding()

                if pendingItem != nil { countOverlay }
                if showNotFound { notFoundOverlay }
            }
        }
        .background(.black)
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: pendingItem?.id)
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: showNotFound)
        .sheet(item: $shareItem) { ShareSheet(items: [$0.url]) }
        .sheet(isPresented: $showSearch) {
            ProductSearchSheet(items: store.items) { picked in
                showSearch = false
                openCount(for: picked)
            }
        }
        .sheet(isPresented: $showReview) { reviewSheet }
    }

    // MARK: Controls

    private var controls: some View {
        VStack(spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("stock.title".loc).font(.headline).foregroundStyle(.white)
                    Text("stock.subtitle".loc)
                        .font(.caption).foregroundStyle(.white.opacity(0.8))
                }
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
        }
        .padding()
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    // MARK: Reticle

    private var reticle: some View {
        RoundedRectangle(cornerRadius: 24, style: .continuous)
            .stroke(Theme.accent, lineWidth: 3)
            .frame(width: 230, height: 230)
            .overlay(
                Image(systemName: "checklist")
                    .font(.system(size: 40, weight: .bold))
                    .foregroundStyle(Theme.accent.opacity(0.9))
            )
            .shadow(color: Theme.accent.opacity(0.5), radius: 16)
    }

    // MARK: Session bar

    private var sessionBar: some View {
        Group {
            if counts.isEmpty {
                Text("stock.nothingCounted".loc)
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.85))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 18)
            } else {
                let discrepancies = counts.filter { $0.diff != 0 }.count
                VStack(spacing: 12) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(counts.count) \("stock.productsCounted".loc)")
                                .font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                            Text(discrepancies == 0
                                 ? "stock.allMatch".loc
                                 : "\(discrepancies) \(discrepancies == 1 ? "stock.discOne".loc : "stock.discMany".loc) \("stock.found".loc)")
                                .font(.caption)
                                .foregroundStyle(discrepancies == 0 ? .white.opacity(0.8) : Color(hex: "F59E0B"))
                        }
                        Spacer()
                        Button { withAnimation { counts.removeAll() }; Haptics.tap() } label: {
                            Image(systemName: "trash")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(.white.opacity(0.9))
                                .frame(width: 38, height: 38)
                                .background(.ultraThinMaterial, in: Circle())
                        }
                    }
                    Button { showReview = true; Haptics.tap() } label: {
                        Label("stock.reviewApply".loc, systemImage: "checkmark.circle.fill")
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
        }
        .animation(.spring(response: 0.4, dampingFraction: 0.8), value: counts.count)
    }

    // MARK: Count overlay

    private var countOverlay: some View {
        ZStack {
            Color.black.opacity(0.55).ignoresSafeArea()
                .onTapGesture { dismissKeyboard() }
            if let item = pendingItem { countCard(item) }
        }
        .transition(.opacity)
    }

    private func countCard(_ item: InventoryItem) -> some View {
        let diff = pendingCount - item.quantity
        return VStack(spacing: 18) {
            productIcon(item)

            VStack(spacing: 4) {
                Text(item.name).font(.title3.bold()).multilineTextAlignment(.center).lineLimit(2)
                Text("\("stock.systemShows".loc) \(item.formattedQuantity) \("stock.inStockWord".loc)")
                    .font(.caption).foregroundStyle(.secondary)
            }

            Text("stock.countedOnShelf".loc).font(.subheadline.weight(.semibold))

            HStack(spacing: 18) {
                circleStep("minus") { pendingCount = max(0, pendingCount - (item.unit == .kg ? 0.5 : 1)) }
                TextField("", value: $pendingCount, format: .number)
                    .keyboardType(item.unit == .kg ? .decimalPad : .numberPad)
                    .multilineTextAlignment(.center)
                    .font(.system(size: 36, weight: .bold, design: .rounded))
                    .frame(minWidth: 90)
                    .onChange(of: pendingCount) { _, v in if v < 0 { pendingCount = 0 } }
                circleStep("plus") { pendingCount += (item.unit == .kg ? 0.5 : 1) }
            }

            // Live difference
            Group {
                if diff == 0 {
                    Label("stock.matches".loc, systemImage: "checkmark.circle.fill")
                        .foregroundStyle(Color(hex: "10B981"))
                } else {
                    Label(diff > 0 ? "\(StockMovement.fmt(diff)) more than expected" : "\(StockMovement.fmt(-diff)) missing",
                          systemImage: diff > 0 ? "arrow.up.circle.fill" : "arrow.down.circle.fill")
                        .foregroundStyle(diff > 0 ? Color(hex: "10B981") : Color(hex: "EF4444"))
                }
            }
            .font(.caption.weight(.semibold))

            HStack(spacing: 12) {
                Button { dismissKeyboard(); pendingItem = nil; Haptics.tap() } label: {
                    Text("stock.cancel".loc)
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity).padding(.vertical, 13)
                        .background(Color(.tertiarySystemFill), in: Capsule())
                        .foregroundStyle(.primary)
                }
                Button { saveCount(item) } label: {
                    Text("stock.saveCount".loc)
                        .font(.subheadline.weight(.bold))
                        .frame(maxWidth: .infinity).padding(.vertical, 13)
                        .background(Theme.accent, in: Capsule())
                        .foregroundStyle(.white)
                }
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

    // MARK: Review sheet

    private var reviewSheet: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(counts) { entry in
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(entry.item.name).font(.subheadline.weight(.semibold)).lineLimit(1)
                                Text("\("stock.systemArrow".loc) \(StockMovement.fmt(entry.expected)) → \("stock.countedArrow".loc) \(StockMovement.fmt(entry.counted))")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(entry.diff == 0 ? "—" : (entry.diff > 0 ? "+\(StockMovement.fmt(entry.diff))" : StockMovement.fmt(entry.diff)))
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(entry.diff == 0 ? .secondary
                                                 : (entry.diff > 0 ? Color(hex: "10B981") : Color(hex: "EF4444")))
                        }
                    }
                    .onDelete { counts.remove(atOffsets: $0) }
                } header: {
                    let d = counts.filter { $0.diff != 0 }.count
                    Text("\(counts.count) \("stock.countedSuffix".loc) • \(d) \(d == 1 ? "stock.discOne".loc : "stock.discMany".loc)")
                }

                Section {
                    Button {
                        shareReport()
                    } label: {
                        Label("stock.shareReport".loc, systemImage: "square.and.arrow.up")
                    }
                    Button {
                        applyCorrections()
                    } label: {
                        Label("stock.applyCorrections".loc, systemImage: "checkmark.circle.fill")
                            .fontWeight(.semibold)
                    }
                    .disabled(counts.allSatisfy { $0.diff == 0 })
                } footer: {
                    Text("stock.applyHint".loc)
                }
            }
            .navigationTitle("stock.review".loc)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("stock.back".loc) { showReview = false }
                }
            }
        }
    }

    // MARK: Shared bits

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
                .foregroundStyle(Theme.accent)
                .frame(width: 48, height: 48)
                .background(Theme.accent.opacity(0.15), in: Circle())
        }
        .buttonStyle(PressableStyle())
    }

    private var notFoundOverlay: some View {
        ZStack {
            Color.black.opacity(0.55).ignoresSafeArea()
            VStack(spacing: 16) {
                Image(systemName: "questionmark.circle.fill")
                    .font(.system(size: 46)).foregroundStyle(.orange)
                Text("stock.noMatch".loc).font(.headline)
                Text("stock.noMatchHint".loc)
                    .font(.subheadline).foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                Button { showNotFound = false; Haptics.tap() } label: {
                    Text("stock.scanAgain".loc)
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
                Text("camera.openSettings".loc).font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 22).padding(.vertical, 12)
                    .background(Theme.brand, in: Capsule()).foregroundStyle(.white)
            }
            Button("common.close".loc) { dismiss() }.foregroundStyle(.white.opacity(0.8))
        }
    }

    // MARK: Logic

    private func handle(_ code: String) {
        guard !scannerPaused else { return }
        guard let item = store.item(forSKU: code) else {
            showNotFound = true; Haptics.tap(); return
        }
        openCount(for: item)
    }

    private func openCount(for item: InventoryItem) {
        // Re-counting a product? start from what was already entered.
        pendingCount = counts.first(where: { $0.id == item.id })?.counted ?? item.quantity
        pendingItem = item
    }

    private func saveCount(_ item: InventoryItem) {
        dismissKeyboard()
        let entry = CountEntry(id: item.id, item: item, expected: item.quantity, counted: max(0, pendingCount))
        if let idx = counts.firstIndex(where: { $0.id == item.id }) {
            counts[idx] = entry
        } else {
            counts.insert(entry, at: 0)
        }
        Haptics.success()
        pendingItem = nil
    }

    private func applyCorrections() {
        let payload = counts.map { (item: $0.item, counted: $0.counted) }
        let corrected = store.applyStockTake(payload)
        Haptics.success()
        showReview = false
        // Small delay so the sheet dismissal animation completes before closing.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            dismiss()
        }
        _ = corrected
    }

    private func shareReport() {
        let lines = counts.map {
            StockTakeLine(name: $0.item.name, sku: $0.item.sku,
                          expected: $0.expected, counted: $0.counted)
        }
        if let url = StockTakePDF.make(business: businessName, lines: lines, date: Date()) {
            shareItem = ShareItem(url: url)
        }
        Haptics.tap()
    }

    private func dismissKeyboard() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder),
                                        to: nil, from: nil, for: nil)
    }
}

#Preview {
    StockTakeView().environment(InventoryStore())
}
