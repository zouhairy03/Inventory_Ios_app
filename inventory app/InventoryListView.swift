//
//  InventoryListView.swift
//  inventory app
//

import SwiftUI

enum SortOption: String, CaseIterable, Identifiable {
    case recent = "Recent"
    case name   = "Name"
    case stock  = "Stock"
    case value  = "Value"
    var id: String { rawValue }
}

/// Wraps a scanned-but-unknown code so it can drive an `.sheet(item:)`.
struct ScanAddCode: Identifiable {
    let id = UUID()
    let code: String
}

struct InventoryListView: View {
    @Environment(InventoryStore.self) private var store
    @Environment(AppRouter.self) private var router

    @State private var search = ""
    @State private var selectedCategory: ItemCategory? = nil
    @State private var sort: SortOption = .recent
    @State private var showingAdd = false

    // Scanner flow
    @State private var showScanner = false
    @State private var scannedCode: String?
    @State private var scannedItem: InventoryItem?
    @State private var scanAdd: ScanAddCode?

    // Batch label printing
    @State private var labelShare: ShareItem?

    // Stock-take / audit
    @State private var showStockTake = false

    private var filtered: [InventoryItem] {
        var result = store.items

        if let cat = selectedCategory {
            result = result.filter { $0.category == cat }
        }
        if !search.isEmpty {
            result = result.filter {
                $0.name.localizedCaseInsensitiveContains(search) ||
                $0.sku.localizedCaseInsensitiveContains(search)
            }
        }
        switch sort {
        case .recent: result.sort { $0.dateAdded > $1.dateAdded }
        case .name:   result.sort { $0.name < $1.name }
        case .stock:  result.sort { $0.quantity < $1.quantity }
        case .value:  result.sort { $0.totalValue > $1.totalValue }
        }
        return result
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                categoryFilter

                if filtered.isEmpty {
                    emptyState
                } else {
                    List {
                        ForEach(filtered) { item in
                            NavigationLink {
                                ItemDetailView(item: item)
                            } label: {
                                ItemRow(item: item)
                            }
                            .listRowBackground(Color(.secondarySystemGroupedBackground))
                            .listRowSeparator(.hidden)
                            .swipeActions(edge: .trailing) {
                                Button(role: .destructive) {
                                    withAnimation { store.delete(item) }
                                    Haptics.tap()
                                } label: { Label("inv.delete".loc, systemImage: "trash") }
                            }
                        }
                    }
                    .listStyle(.insetGrouped)
                    .scrollContentBackground(.hidden)
                    .background(Color(.systemGroupedBackground))
                    .animation(.spring(response: 0.4, dampingFraction: 0.85), value: filtered)
                }
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("inv.title".loc)
            .searchable(text: $search, prompt: "Search name or SKU")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { showScanner = true; Haptics.tap() } label: {
                        Image(systemName: "qrcode.viewfinder")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Picker("Sort by", selection: $sort) {
                            ForEach(SortOption.allCases) { Text($0.rawValue).tag($0) }
                        }
                        Divider()
                        Button {
                            showStockTake = true; Haptics.tap()
                        } label: {
                            Label("inv.stockTake".loc, systemImage: "checklist")
                        }
                        Button {
                            printLabels()
                        } label: {
                            Label(labelButtonTitle, systemImage: "printer")
                        }
                        .disabled(filtered.isEmpty)
                    } label: { Image(systemName: "ellipsis.circle") }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showingAdd = true; Haptics.tap() } label: {
                        Image(systemName: "plus")
                    }
                }
            }
            .sheet(isPresented: $showingAdd) {
                AddEditItemView()
            }
            .onChange(of: router.goAddFirstProduct) { _, want in
                if want {
                    showingAdd = true
                    router.goAddFirstProduct = false
                }
            }
            .sheet(isPresented: $showScanner, onDismiss: resolveScan) {
                ScannerScreen { code in scannedCode = code }
            }
            .navigationDestination(item: $scannedItem) { item in
                ItemDetailView(item: item)
            }
            .sheet(item: $scanAdd) { entry in
                AddEditItemView(presetSKU: entry.code)
            }
            .sheet(item: $labelShare) { ShareSheet(items: [$0.url]) }
            .fullScreenCover(isPresented: $showStockTake) {
                StockTakeView()
            }
        }
    }

    private var labelButtonTitle: String {
        let n = filtered.count
        if selectedCategory != nil || !search.isEmpty {
            return "Print Labels (\(n) shown)"
        }
        return "Print All Labels (\(n))"
    }

    private func printLabels() {
        if let url = QRLabelsPDF.make(items: filtered) {
            labelShare = ShareItem(url: url)
        }
        Haptics.tap()
    }

    private func resolveScan() {
        guard let code = scannedCode else { return }
        scannedCode = nil
        if let found = store.item(forSKU: code) {
            scannedItem = found            // known product → open it
        } else {
            scanAdd = ScanAddCode(code: code)   // unknown → start adding it
        }
    }

    // MARK: Category chips

    private var categoryFilter: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                chip(title: "All", selected: selectedCategory == nil) {
                    selectedCategory = nil
                }
                ForEach(ItemCategory.allCases) { cat in
                    chip(title: cat.rawValue, icon: cat.icon, tint: cat.color,
                         selected: selectedCategory == cat) {
                        selectedCategory = (selectedCategory == cat) ? nil : cat
                    }
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 10)
        }
        .background(Color(.systemGroupedBackground))
    }

    private func chip(title: String, icon: String? = nil, tint: Color = Theme.accent,
                      selected: Bool, action: @escaping () -> Void) -> some View {
        Button {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) { action() }
            Haptics.tap()
        } label: {
            HStack(spacing: 5) {
                if let icon { Image(systemName: icon).font(.caption2.bold()) }
                Text(title).font(.subheadline.weight(.semibold))
            }
            .foregroundStyle(selected ? .white : tint)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(
                Capsule().fill(selected ? AnyShapeStyle(tint) : AnyShapeStyle(tint.opacity(0.12)))
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: Empty

    private var emptyState: some View {
        VStack(spacing: 14) {
            Image(systemName: "tray")
                .font(.system(size: 52))
                .foregroundStyle(.secondary)
            Text(search.isEmpty ? "No products here yet" : "No matches found")
                .font(.headline)
            if search.isEmpty {
                Button {
                    showingAdd = true
                } label: {
                    Label("inv.addProduct".loc, systemImage: "plus")
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 18).padding(.vertical, 12)
                        .background(Theme.brand, in: Capsule())
                        .foregroundStyle(.white)
                }
                .buttonStyle(PressableStyle())
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(.systemGroupedBackground))
    }
}

#Preview {
    InventoryListView()
        .environment(InventoryStore())
        .environment(AppRouter())
}
