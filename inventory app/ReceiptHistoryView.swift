//
//  ReceiptHistoryView.swift
//  inventory app
//
//  Browse saved receipts, re-share any as a PDF, and scan a receipt's QR to
//  look it up (shows that buyer's invoice).
//

import SwiftUI

struct ReceiptHistoryView: View {
    @Environment(ReceiptStore.self) private var receiptStore
    @AppStorage("businessName") private var businessName = ""

    @State private var showScanner = false
    @State private var scanResult: SavedReceipt?
    @State private var scanMiss = false
    @State private var detail: SavedReceipt?
    @State private var shareItem: ShareItem?
    @State private var filter: ReceiptFilter = .all

    enum ReceiptFilter: String, CaseIterable, Identifiable {
        case all, sales, receives
        var id: String { rawValue }
        var titleKey: String {
            switch self {
            case .all:      return "receipts.filterAll"
            case .sales:    return "receipts.filterSales"
            case .receives: return "receipts.filterReceives"
            }
        }
    }

    private var filteredReceipts: [SavedReceipt] {
        switch filter {
        case .all:      return receiptStore.receipts
        case .sales:    return receiptStore.receipts.filter { $0.kind == .sale }
        case .receives: return receiptStore.receipts.filter { $0.kind == .receive }
        }
    }

    var body: some View {
        List {
            Section {
                Button {
                    showScanner = true; Haptics.tap()
                } label: {
                    Label("receipts.scanReceipt".loc, systemImage: "qrcode.viewfinder")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
            }

            if receiptStore.receipts.isEmpty {
                ContentUnavailableView("receipts.empty".loc,
                                       systemImage: "doc.text.magnifyingglass",
                                       description: Text("receipts.emptyHint".loc))
            } else {
                Section {
                    Picker("", selection: $filter) {
                        ForEach(ReceiptFilter.allCases) { f in
                            Text(f.titleKey.loc).tag(f)
                        }
                    }
                    .pickerStyle(.segmented)
                }
                Section("receipts.history".loc) {
                    ForEach(filteredReceipts) { r in
                        Button { detail = r } label: { receiptRow(r) }
                            .buttonStyle(.plain)
                    }
                    .onDelete { idx in
                        idx.map { filteredReceipts[$0] }.forEach { receiptStore.delete($0) }
                    }
                }
            }
        }
        .navigationTitle("receipts.title".loc)
        .navigationBarTitleDisplayMode(.inline)
        .fullScreenCover(isPresented: $showScanner) {
            ReceiptScannerSheet { payload in
                showScanner = false
                if let found = receiptStore.match(qrPayload: payload) {
                    scanResult = found
                } else {
                    scanMiss = true
                }
            } onCancel: {
                showScanner = false
            }
        }
        .sheet(item: $detail) { r in
            ReceiptDetailView(receipt: r, businessName: businessName)
        }
        .sheet(item: $scanResult) { r in
            ReceiptDetailView(receipt: r, businessName: businessName)
        }
        .sheet(item: $shareItem) { item in
            ShareSheet(items: [item.url])
        }
        .alert("receipts.notFound".loc, isPresented: $scanMiss) {
            Button("settings.done".loc, role: .cancel) { }
        } message: {
            Text("receipts.notFoundHint".loc)
        }
    }

    private func receiptRow(_ r: SavedReceipt) -> some View {
        HStack(spacing: 12) {
            Image(systemName: r.kind.icon)
                .font(.title3)
                .foregroundStyle(Color(hex: r.kind.tintHex))
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(r.reference).font(.subheadline.weight(.bold)).foregroundStyle(Theme.accent)
                    Text(r.kind.titleKey.loc)
                        .font(.caption2.weight(.bold))
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(Color(hex: r.kind.tintHex).opacity(0.15), in: Capsule())
                        .foregroundStyle(Color(hex: r.kind.tintHex))
                    if !r.buyer.isEmpty {
                        Text(r.buyer).font(.subheadline.weight(.semibold)).lineLimit(1)
                    }
                }
                Text(r.date.formatted(Date.FormatStyle(date: .abbreviated, time: .shortened).locale(Loc.locale)))
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 3) {
                Text(r.totalAmount.asCurrency).font(.subheadline.weight(.bold))
                Text("\(StockMovement.fmt(r.totalUnits)) \("sell.itemsInCart".loc)")
                    .font(.caption2).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }
}

// MARK: - Receipt detail (the buyer's invoice)

struct ReceiptDetailView: View {
    let receipt: SavedReceipt
    let businessName: String
    @Environment(\.dismiss) private var dismiss
    @State private var shareItem: ShareItem?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    detailHeader
                }
                Section(receipt.kind == .receive ? "receipt.goodsReceived".loc : "receipt.title".loc) {
                    ForEach(receipt.lines, id: \.self) { line in
                        HStack {
                            Text("\(line.qtyText)\(line.unitLabel.isEmpty ? "" : " \(line.unitLabel)") × \(line.name)")
                            Spacer()
                            VStack(alignment: .trailing) {
                                // Receive shows cost paid; sale shows sale price. Both
                                // display line total + per-unit price.
                                if line.unitPrice > 0 {
                                    Text(line.lineTotal.asCurrency).fontWeight(.semibold)
                                    Text("\(line.unitPrice.asNumber) \(Loc.currency)\(line.unitLabel.isEmpty ? "" : "/\(line.unitLabel)")")
                                        .font(.caption2).foregroundStyle(.secondary)
                                } else {
                                    // No price recorded — just show the quantity.
                                    Text("\(line.qtyText)\(line.unitLabel.isEmpty ? "" : " \(line.unitLabel)")")
                                        .fontWeight(.semibold).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                    if receipt.kind == .receive {
                        HStack {
                            Text("scan.totalUnits".loc).fontWeight(.bold)
                            Spacer()
                            Text(StockMovement.fmt(receipt.totalUnits)).fontWeight(.bold)
                        }
                        if receipt.totalAmount > 0 {
                            HStack {
                                Text("receipt.totalCost".loc).fontWeight(.bold)
                                Spacer()
                                Text(receipt.totalAmount.asCurrency).fontWeight(.bold)
                            }
                        }
                    } else {
                        HStack {
                            Text("receipt.total".loc).fontWeight(.bold)
                            Spacer()
                            Text(receipt.totalAmount.asCurrency).fontWeight(.bold)
                        }
                    }
                }
            }
            .navigationTitle(receipt.reference)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        reshare()
                    } label: {
                        Image(systemName: "square.and.arrow.up")
                    }
                }
                ToolbarItem(placement: .topBarLeading) {
                    Button("settings.done".loc) { dismiss() }
                }
            }
            .sheet(item: $shareItem) { item in
                ShareSheet(items: [item.url])
            }
        }
    }

    private var detailHeader: some View {
        VStack(spacing: 8) {
            if receipt.kind == .receive {
                // Goods received: a clear stock-in badge instead of a sale QR.
                Image(systemName: "arrow.down.circle.fill")
                    .font(.system(size: 44)).foregroundStyle(Color(hex: "10B981"))
                Text("receipt.addedToStock".loc).font(.headline)
            } else {
                QRCodeView(string: qrPayload, size: 130)
            }
            if !receipt.buyer.isEmpty {
                let label = receipt.kind == .receive ? "receipt.supplier".loc : "receipt.buyer".loc
                Text("\(label): \(receipt.buyer)").font(.headline)
            }
            Text(receipt.date.formatted(Date.FormatStyle(date: .complete, time: .shortened).locale(Loc.locale)))
                .font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
    }

    private var qrPayload: String {
        let r = WholesaleReceipt(business: businessName, buyer: receipt.buyer,
                                 lines: receipt.lines.map {
                                    SaleLine(name: $0.name, quantity: $0.quantity, unitPrice: $0.unitPrice, unitLabel: $0.unitLabel)
                                 }, date: receipt.date, number: receipt.number)
        return r.qrPayload
    }

    private func reshare() {
        let lines = receipt.lines.map {
            SaleLine(name: $0.name, quantity: $0.quantity, unitPrice: $0.unitPrice, unitLabel: $0.unitLabel)
        }
        let r = WholesaleReceipt(business: businessName, buyer: receipt.buyer,
                                 lines: lines, date: receipt.date, number: receipt.number,
                                 isReceive: receipt.kind == .receive)
        if let url = WholesaleReceiptPDF.make(r) {
            shareItem = ShareItem(url: url)
        }
    }
}

// MARK: - Scanner sheet wrapper

struct ReceiptScannerSheet: View {
    var onFound: (String) -> Void
    var onCancel: () -> Void

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            QRScannerView(paused: false,
                          onFound: { onFound($0) },
                          onFail: { _ in })
                .ignoresSafeArea()

            VStack {
                HStack {
                    Button {
                        onCancel()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.title)
                            .foregroundStyle(.white)
                            .padding()
                    }
                    Spacer()
                }
                Spacer()
                Text("receipts.scanHint".loc)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .background(.black.opacity(0.5), in: Capsule())
                    .padding(.bottom, 60)
            }
        }
    }
}

#Preview {
    NavigationStack {
        ReceiptHistoryView()
            .environment(ReceiptStore())
    }
}
