//
//  DashboardView.swift
//  inventory app
//

import SwiftUI

struct DashboardView: View {
    @Environment(InventoryStore.self) private var store
    @Environment(AppRouter.self) private var router
    @State private var appeared = false
    @State private var showQuickScan = false
    @State private var showSettings = false
    @State private var showReorder = false

    private let columns = [GridItem(.flexible(), spacing: 14),
                           GridItem(.flexible(), spacing: 14)]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    header

                    quickScanButton

                    todayCard

                    LazyVGrid(columns: columns, spacing: 14) {
                        StatCard(title: "dashboard.totalValue".loc, icon: "banknote.fill",
                                 value: store.totalValue, isCurrency: true,
                                 tint: Theme.accent)
                        StatCard(title: "dashboard.unitsInStock".loc, icon: "cube.box.fill",
                                 value: Double(store.totalItems),
                                 tint: Color(hex: "10B981"))
                        StatCard(title: "dashboard.productsSKU".loc, icon: "barcode",
                                 value: Double(store.skuCount),
                                 tint: Color(hex: "0EA5E9"))
                        StatCard(title: "dashboard.lowOut".loc, icon: "exclamationmark.triangle.fill",
                                 value: Double(store.lowStockItems.count),
                                 tint: Color(hex: "F59E0B"))
                    }

                    profitBanner

                    if !store.lowStockItems.isEmpty { lowStockSection }
                    recentSection
                }
                .padding(.horizontal)
                .padding(.bottom, 24)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("dashboard.title".loc)
            .navigationBarTitleDisplayMode(.large)
            .fullScreenCover(isPresented: $showQuickScan) {
                QuickScanView()
            }
            .onChange(of: router.openScanner) { _, want in
                if want { showQuickScan = true; router.openScanner = false }
            }
            .onAppear {
                // Catch a deep link that arrived before this view existed.
                if router.openScanner { showQuickScan = true; router.openScanner = false }
            }
            .sheet(isPresented: $showSettings) {
                SettingsView()
            }
            .sheet(isPresented: $showReorder) {
                ReorderView()
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showSettings = true } label: {
                        Image(systemName: "gearshape")
                    }
                }
            }
        }
    }

    // MARK: Header

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(greeting)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text("dashboard.overview".loc)
                    .font(.title3.bold())
            }
            Spacer()
            Image(systemName: "shippingbox.fill")
                .font(.title2.weight(.bold))
                .foregroundStyle(.white)
                .frame(width: 46, height: 46)
                .background(Theme.brand, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .shadow(color: Theme.accent.opacity(0.4), radius: 8, y: 4)
        }
        .padding(.top, 4)
    }

    private var greeting: String {
        let h = Calendar.current.component(.hour, from: Date())
        switch h {
        case 5..<12:  return "dashboard.goodMorning".loc
        case 12..<18: return "dashboard.goodAfternoon".loc
        default:      return "dashboard.goodEvening".loc
        }
    }

    // MARK: Quick scan button

    private var quickScanButton: some View {
        Button { showQuickScan = true; Haptics.tap() } label: {
            HStack(spacing: 14) {
                Image(systemName: "qrcode.viewfinder")
                    .font(.title2.weight(.bold))
                VStack(alignment: .leading, spacing: 2) {
                    Text("dashboard.quickStockScan".loc).font(.headline)
                    Text("dashboard.scanSubtitle".loc)
                        .font(.caption).opacity(0.9)
                }
                Spacer()
                Image(systemName: "chevron.right").font(.subheadline.weight(.bold)).opacity(0.8)
            }
            .foregroundStyle(.white)
            .padding(18)
            .background(Theme.brand, in: RoundedRectangle(cornerRadius: Theme.corner, style: .continuous))
            .shadow(color: Theme.accent.opacity(0.4), radius: 12, y: 6)
        }
        .buttonStyle(PressableStyle())
    }

    // MARK: Today's takings

    private var todayCard: some View {
        let s = store.salesStats(.today)
        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label("dashboard.today".loc, systemImage: "sun.max.fill")
                    .font(.headline)
                    .foregroundStyle(Color(hex: "F59E0B"))
                Spacer()
                Text("\(s.sales) \("dashboard.sales".loc)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }

            if s.sales == 0 {
                Text("dashboard.noSalesToday".loc)
                    .font(.subheadline).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                HStack(spacing: 12) {
                    todayTile("dashboard.revenue".loc, s.revenue.asCurrency, Theme.accent, "banknote.fill")
                    todayTile("dashboard.profit".loc, s.profit.asCurrency, Color(hex: "10B981"), "chart.line.uptrend.xyaxis")
                    todayTile("dashboard.units".loc, "\(s.units)", Color(hex: "0EA5E9"), "cube.box.fill")
                }
            }
        }
        .card()
    }

    private func todayTile(_ title: String, _ value: String, _ tint: Color, _ icon: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: icon).foregroundStyle(tint)
            Text(value).font(.subheadline.weight(.bold)).minimumScaleFactor(0.5).lineLimit(1)
            Text(title).font(.caption2).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(tint.opacity(0.10), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    // MARK: Profit banner

    private var profitBanner: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Text("dashboard.potentialProfit".loc).font(.caption).foregroundStyle(.secondary)
                CountingText(target: store.potentialProfit, isCurrency: true)
                    .font(.title2.bold())
                    .foregroundStyle(Color(hex: "10B981"))
                    .minimumScaleFactor(0.6).lineLimit(1)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 6) {
                Text("dashboard.investedInStock".loc).font(.caption).foregroundStyle(.secondary)
                Text(store.totalCostValue.asCurrency)
                    .font(.headline)
                    .minimumScaleFactor(0.6).lineLimit(1)
            }
        }
        .card()
    }

    // MARK: Low stock

    private var lowStockSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("dashboard.needsAttention".loc, systemImage: "bell.badge.fill")
                .font(.headline)
                .foregroundStyle(Color(hex: "F59E0B"))

            ForEach(store.lowStockItems.prefix(4)) { item in
                NavigationLink { ItemDetailView(item: item) } label: {
                    HStack(spacing: 12) {
                        Image(systemName: item.category.icon)
                            .foregroundStyle(item.category.color)
                            .frame(width: 36, height: 36)
                            .background(item.category.color.opacity(0.14), in: Circle())
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.name).font(.subheadline.weight(.semibold))
                            Text("\(item.quantity) \("dashboard.left".loc)")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        StatusBadge(status: item.status)
                    }
                }
                .buttonStyle(.plain)
            }

            Button {
                showReorder = true; Haptics.tap()
            } label: {
                Label("dashboard.createReorder".loc, systemImage: "cart.badge.plus")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(Color(hex: "F59E0B").opacity(0.15), in: Capsule())
                    .foregroundStyle(Color(hex: "F59E0B"))
            }
            .buttonStyle(PressableStyle())
            .padding(.top, 2)
        }
        .card()
    }

    private var recentSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("dashboard.recentlyAdded".loc).font(.headline)
                Spacer()
            }
            if store.items.isEmpty {
                Text("dashboard.noProducts".loc)
                    .font(.subheadline).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                ForEach(store.items.prefix(5)) { item in
                    NavigationLink { ItemDetailView(item: item) } label: {
                        ItemRow(item: item)
                    }
                    .buttonStyle(.plain)
                    if item.id != store.items.prefix(5).last?.id { Divider() }
                }
            }
        }
        .card()
    }
}

// MARK: - Stat card

struct StatCard: View {
    let title: String
    let icon: String
    let value: Double
    var isCurrency: Bool = false
    let tint: Color

    @State private var show = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Image(systemName: icon)
                .font(.headline)
                .foregroundStyle(tint)
                .frame(width: 40, height: 40)
                .background(tint.opacity(0.15), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

            CountingText(target: value, isCurrency: isCurrency)
                .font(.title2.bold())
                .minimumScaleFactor(0.6)
                .lineLimit(1)

            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
        .scaleEffect(show ? 1 : 0.92)
        .opacity(show ? 1 : 0)
        .onAppear {
            withAnimation(.spring(response: 0.5, dampingFraction: 0.75)) { show = true }
        }
    }
}

#Preview {
    DashboardView()
        .environment(InventoryStore())
        .environment(AppRouter())
}
