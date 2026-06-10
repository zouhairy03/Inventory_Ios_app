//
//  DashboardView.swift
//  inventory app
//

import SwiftUI

struct DashboardView: View {
    @Environment(InventoryStore.self) private var store
    @Environment(AppRouter.self) private var router
    @Environment(AccountManager.self) private var account
    @Environment(ReceiptStore.self) private var receiptStore
    @Environment(ExpenseStore.self) private var expenseStore
    @Environment(LoanStore.self) private var loanStore
    @Environment(AIKeyStore.self) private var aiKey
    @State private var appeared = false
    @State private var showQuickScan = false
    @State private var showSettings = false
    @State private var showReorder = false
    @State private var showReceipts = false
    @State private var showAssistant = false
    @State private var showRestock = false
    @AppStorage("hasSeenTour") private var hasSeenTour = false
    @State private var showTour = false
    @State private var tourScrollTarget: String?

    private let columns = [GridItem(.flexible(), spacing: 14),
                           GridItem(.flexible(), spacing: 14)]

    var body: some View {
        NavigationStack {
            ScrollViewReader { scrollProxy in
            ScrollView {
                VStack(spacing: 18) {
                    header
                        .id("tourTop")

                    scanButton.tourAnchor(.scan)
                    aiRow.tourAnchor(.aiRow)

                    if loanStore.overdueCount > 0 || loanStore.dueSoonCount > 0 {
                        loansAlert
                    }

                    todayCard.tourAnchor(.today)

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

                    if !movingTodayItems.isEmpty { movingTodaySection }
                    if !store.lowStockItems.isEmpty { lowStockSection }
                    recentSection
                        .id("tourBottom")
                }
                .padding(.horizontal)
                .padding(.bottom, 24)
            }
            .onChange(of: tourScrollTarget) { _, target in
                guard let target else { return }
                withAnimation(.easeInOut(duration: 0.5)) {
                    scrollProxy.scrollTo(target, anchor: target == "tourBottom" ? .bottom : .top)
                }
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("dashboard.title".loc)
            .navigationBarTitleDisplayMode(.large)
            .fullScreenCover(isPresented: $showQuickScan) {
                QuickScanView()
                    .environment(receiptStore)
                    .environment(aiKey)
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
                    .environment(account)
                    .environment(receiptStore)
                    .environment(expenseStore)
                    .environment(loanStore)
                    .environment(aiKey)
                    .environment(router)
            }
            .sheet(isPresented: $showReorder) {
                ReorderView()
            }
            .sheet(isPresented: $showAssistant) {
                AssistantView()
                    .environment(store)
                    .environment(expenseStore)
                    .environment(loanStore)
                    .environment(receiptStore)
                    .environment(aiKey)
            }
            .sheet(isPresented: $showRestock) {
                RestockAdviceView()
                    .environment(store)
                    .environment(expenseStore)
                    .environment(loanStore)
                    .environment(aiKey)
            }
            .sheet(isPresented: $showReceipts) {
                NavigationStack {
                    ReceiptHistoryView()
                        .environment(receiptStore)
                }
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { showReceipts = true } label: {
                        Image(systemName: "doc.text.magnifyingglass")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showSettings = true } label: {
                        Image(systemName: "gearshape")
                    }
                }
            }
            .spotlightTour(isActive: $showTour, steps: tourSteps) { target in
                // Scroll the dashboard so the relevant area is in view per step.
                switch target {
                case .inventoryTab, .expensesTab:
                    tourScrollTarget = "tourBottom"
                default:
                    tourScrollTarget = "tourTop"   // scan, today, ai, receipts (top toolbar)
                }
            }
            .onChange(of: showTour) { _, active in
                if !active {
                    tourScrollTarget = nil
                    let firstTime = !hasSeenTour
                    hasSeenTour = true
                    // After the very first run, guide them to add their first product.
                    if firstTime && store.items.isEmpty {
                        router.goAddFirstProduct = true
                        router.switchToTab = 1            // Inventory tab
                    }
                }
            }
            .onChange(of: router.startTour) { _, want in
                if want { showTour = true; router.startTour = false }
            }
            .onAppear {
                // First launch after signup: kick off the tour once the layout settles.
                if !hasSeenTour {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                        if !hasSeenTour { showTour = true }
                    }
                }
            }
            }
        }
    }

    // The spotlight steps. Scan / AI / today have precise anchors; the rest point
    // at the tab bar (or are general captions) so nothing breaks across screens.
    private var tourSteps: [TourStep] {
        [
            TourStep(target: .scan, titleKey: "tour.scan.title", bodyKey: "tour.scan.body"),
            TourStep(target: .today, titleKey: "tour.today.title", bodyKey: "tour.today.body"),
            TourStep(target: .aiRow, titleKey: "tour.ai.title", bodyKey: "tour.ai.body"),
            TourStep(target: .receipts, titleKey: "tour.receipts.title", bodyKey: "tour.receipts.body", pointsToTop: true),
            TourStep(target: .inventoryTab, titleKey: "tour.inventory.title", bodyKey: "tour.inventory.body", pointsToTabBar: true),
            TourStep(target: .expensesTab, titleKey: "tour.expenses.title", bodyKey: "tour.expenses.body", pointsToTabBar: true)
        ]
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

    // MARK: AI features row

    private var aiRow: some View {
        HStack(spacing: 12) {
            aiTile(title: "ai.title".loc, subtitle: "ai.dashSubtitle".loc,
                   icon: "sparkles",
                   colors: [Color(hex: "A855F7"), Color(hex: "6366F1")]) {
                showAssistant = true
            }
            aiTile(title: "restock.title".loc, subtitle: "restock.dashSubtitle".loc,
                   icon: "cart.badge.plus",
                   colors: [Color(hex: "10B981"), Color(hex: "059669")]) {
                showRestock = true
            }
        }
    }

    private func aiTile(title: String, subtitle: String, icon: String,
                        colors: [Color], action: @escaping () -> Void) -> some View {
        Button { action(); Haptics.tap() } label: {
            VStack(alignment: .leading, spacing: 6) {
                Image(systemName: icon).font(.title3.weight(.bold))
                Text(title).font(.subheadline.weight(.semibold))
                    .lineLimit(1).minimumScaleFactor(0.8)
                Text(subtitle).font(.caption2).opacity(0.9)
                    .lineLimit(2).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, minHeight: 92, alignment: .leading)
            .foregroundStyle(.white)
            .padding(14)
            .background(
                LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing),
                in: RoundedRectangle(cornerRadius: Theme.corner, style: .continuous)
            )
        }
        .buttonStyle(PressableStyle())
    }

    // MARK: Scan button (sell + receive in one)

    private var scanButton: some View {
        Button { showQuickScan = true; Haptics.tap() } label: {
            HStack(spacing: 14) {
                Image(systemName: "qrcode.viewfinder")
                    .font(.title2.weight(.bold))
                VStack(alignment: .leading, spacing: 2) {
                    Text("dashboard.scan".loc).font(.headline)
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

    // MARK: Loans alert (overdue / due soon)

    private var loansAlert: some View {
        let overdue = loanStore.overdueCount
        let soon = loanStore.dueSoonCount
        return HStack(spacing: 12) {
            Image(systemName: overdue > 0 ? "exclamationmark.triangle.fill" : "clock.fill")
                .font(.title3.weight(.bold))
                .foregroundStyle(.white)
            VStack(alignment: .leading, spacing: 2) {
                if overdue > 0 {
                    Text("\(overdue) \("loan.overdueCount".loc)")
                        .font(.subheadline.weight(.bold)).foregroundStyle(.white)
                }
                if soon > 0 {
                    Text("\(soon) \("loan.dueSoonCount".loc)")
                        .font(.caption).foregroundStyle(.white.opacity(0.9))
                }
            }
            Spacer()
            Image(systemName: "chevron.right").font(.subheadline.weight(.bold))
                .foregroundStyle(.white.opacity(0.8))
        }
        .padding(16)
        .background(
            LinearGradient(colors: overdue > 0 ? [Color(hex: "EF4444"), Color(hex: "DC2626")]
                                               : [Color(hex: "F59E0B"), Color(hex: "D97706")],
                           startPoint: .topLeading, endPoint: .bottomTrailing),
            in: RoundedRectangle(cornerRadius: Theme.corner, style: .continuous)
        )
    }

    // MARK: Today's takings

    private var todayCard: some View {
        let s = store.salesStats(.today)
        let expensesToday = expenseStore.total(in: .today)
        let netToday = s.profit - expensesToday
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

            if s.sales == 0 && expensesToday == 0 {
                Text("dashboard.noSalesToday".loc)
                    .font(.subheadline).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                HStack(spacing: 12) {
                    todayTile("dashboard.revenue".loc, s.revenue.asCurrency, Theme.accent, "banknote.fill")
                    todayTile("dashboard.profit".loc, s.profit.asCurrency, Color(hex: "10B981"), "chart.line.uptrend.xyaxis")
                    todayTile("dashboard.units".loc, "\(StockMovement.fmt(s.units))", Color(hex: "0EA5E9"), "cube.box.fill")
                }

                Divider()

                // Expenses + real net profit for today.
                HStack {
                    Label("expense.expenses".loc, systemImage: "creditcard.fill")
                        .font(.subheadline)
                        .foregroundStyle(Color(hex: "F59E0B"))
                    Spacer()
                    Text(expensesToday > 0 ? "−\(expensesToday.asCurrency)" : expensesToday.asCurrency)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color(hex: "F59E0B"))
                }
                HStack {
                    Label("expense.netProfit".loc, systemImage: "chart.pie.fill")
                        .font(.headline)
                    Spacer()
                    Text(netToday.asCurrency)
                        .font(.title3.weight(.bold))
                        .foregroundStyle(netToday >= 0 ? Color(hex: "10B981") : Color(hex: "EF4444"))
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
                        ProductThumb(item: item, size: 36, corner: 11)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.name).font(.subheadline.weight(.semibold))
                            Text("\(item.formattedQuantity) \("dashboard.left".loc)")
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

    // MARK: Moving today (watch the lot)

    /// Products with at least one sale today, most-sold first.
    private var movingTodayItems: [(item: InventoryItem, stats: InventoryStore.ItemDayStats)] {
        store.items
            .map { (item: $0, stats: store.dayStats(for: $0)) }
            .filter { $0.stats.soldToday > 0 }
            .sorted { $0.stats.soldToday > $1.stats.soldToday }
    }

    private var movingTodaySection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("dashboard.movingToday".loc, systemImage: "flame.fill")
                .font(.headline)
                .foregroundStyle(Color(hex: "EF4444"))

            ForEach(movingTodayItems.prefix(6), id: \.item.id) { row in
                NavigationLink { ItemDetailView(item: row.item) } label: {
                    movingRow(row.item, row.stats)
                }
                .buttonStyle(.plain)
            }
        }
        .card()
    }

    private func movingRow(_ item: InventoryItem, _ s: InventoryStore.ItemDayStats) -> some View {
        let unit = item.unit.labelKey.loc
        let fraction = s.startedWith > 0 ? s.left / s.startedWith : 0
        return VStack(spacing: 8) {
            HStack(spacing: 10) {
                ProductThumb(item: item, size: 34, corner: 10)
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.name).font(.subheadline.weight(.semibold))
                    // "Sold 18 · 22 left of 40"
                    Text("\("dashboard.soldLabel".loc) \(StockMovement.fmt(s.soldToday)) · \(StockMovement.fmt(s.left)) \("dashboard.left".loc) \("dashboard.ofLabel".loc) \(StockMovement.fmt(s.startedWith)) \(unit)")
                        .font(.caption2).foregroundStyle(.secondary)
                }
                Spacer()
                Text(s.revenueToday.asCurrency)
                    .font(.caption.weight(.bold)).foregroundStyle(Color(hex: "10B981"))
            }

            // Progress bar: how much of today's starting stock remains.
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color(.tertiarySystemFill)).frame(height: 6)
                    Capsule()
                        .fill(barColor(fraction))
                        .frame(width: max(6, geo.size.width * fraction), height: 6)
                }
            }
            .frame(height: 6)

            // Pace + ETA to sell out.
            if let eta = s.hoursToEmpty, s.left > 0 {
                HStack {
                    Text("\("dashboard.pace".loc) \(paceText(s.perHour, unit))")
                        .font(.caption2).foregroundStyle(.secondary)
                    Spacer()
                    Text("\("dashboard.runsOutIn".loc) \(etaText(eta))")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(eta <= 2 ? Color(hex: "EF4444") : .secondary)
                }
            } else if s.left == 0 {
                Text("dashboard.soldOut".loc)
                    .font(.caption2.weight(.semibold)).foregroundStyle(Color(hex: "EF4444"))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.vertical, 4)
    }

    private func barColor(_ fraction: Double) -> Color {
        if fraction <= 0.15 { return Color(hex: "EF4444") }
        if fraction <= 0.4 { return Color(hex: "F59E0B") }
        return Color(hex: "10B981")
    }

    private func paceText(_ perHour: Double, _ unit: String) -> String {
        if perHour >= 1 { return "\(Int(perHour.rounded()))/\("dashboard.perHour".loc)" }
        return String(format: "%.1f/%@", perHour, "dashboard.perHour".loc)
    }

    private func etaText(_ hours: Double) -> String {
        if hours < 1 { return "\(Int((hours * 60).rounded())) \("dashboard.min".loc)" }
        if hours < 10 { return String(format: "%.1f %@", hours, "dashboard.hours".loc) }
        return "\(Int(hours.rounded())) \("dashboard.hours".loc)"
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
        .environment(AccountManager())
        .environment(ReceiptStore())
        .environment(ExpenseStore())
        .environment(LoanStore())
        .environment(AIKeyStore())
}
