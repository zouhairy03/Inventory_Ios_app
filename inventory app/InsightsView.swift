//
//  InsightsView.swift
//  inventory app
//

import SwiftUI
import Charts

struct InsightsView: View {
    @Environment(InventoryStore.self) private var store
    @State private var period: ReportPeriod = .today

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    if store.items.isEmpty {
                        ContentUnavailableView("insights.noData".loc,
                                               systemImage: "chart.bar.xaxis",
                                               description: Text("insights.noDataHint".loc))
                            .padding(.top, 80)
                    } else {
                        salesReport
                        profitSummary
                        valueByCategoryCard
                        quantityShareCard
                        topValueCard
                    }
                }
                .padding(.horizontal)
                .padding(.bottom, 24)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("insights.title".loc)
        }
    }

    // MARK: Sales report

    private var salesReport: some View {
        let stats = store.salesStats(period)
        return VStack(alignment: .leading, spacing: 14) {
            Text("insights.sales".loc).font(.headline)

            Picker("insights.period".loc, selection: $period) {
                ForEach(ReportPeriod.allCases) { Text(periodLabel($0)).tag($0) }
            }
            .pickerStyle(.segmented)

            HStack(spacing: 12) {
                salesTile("insights.revenue".loc, stats.revenue.asCurrency, Theme.accent, "banknote.fill")
                salesTile("insights.profit".loc, stats.profit.asCurrency, Color(hex: "10B981"), "chart.line.uptrend.xyaxis")
            }
            HStack(spacing: 12) {
                salesTile("insights.unitsSold".loc, "\(StockMovement.fmt(stats.units))", Color(hex: "0EA5E9"), "cube.box.fill")
                salesTile("insights.sales".loc, "\(stats.sales)", Color(hex: "A855F7"), "cart.fill")
            }

            if stats.sales == 0 {
                Text("insights.noSales".loc)
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .card()
    }

    private func periodLabel(_ p: ReportPeriod) -> String {
        switch p {
        case .today: return "period.today".loc
        case .week:  return "period.week".loc
        case .month: return "period.month".loc
        }
    }

    private func salesTile(_ title: String, _ value: String, _ tint: Color, _ icon: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: icon).foregroundStyle(tint)
            Text(value).font(.headline).minimumScaleFactor(0.6).lineLimit(1)
            Text(title).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(tint.opacity(0.10), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    // MARK: Profit summary

    private var profitSummary: some View {
        VStack(spacing: 14) {
            HStack {
                profitTile("insights.invested".loc, store.totalCostValue, Color(hex: "0EA5E9"), "arrow.down.circle.fill")
                profitTile("insights.retailValue".loc, store.totalValue, Theme.accent, "tag.fill")
            }
            HStack(spacing: 8) {
                Image(systemName: "chart.line.uptrend.xyaxis")
                    .foregroundStyle(Color(hex: "10B981"))
                Text("insights.potentialProfit".loc)
                    .font(.subheadline).foregroundStyle(.secondary)
                Spacer()
                Text(store.potentialProfit.asCurrency)
                    .font(.headline.bold())
                    .foregroundStyle(Color(hex: "10B981"))
            }
            .padding(.top, 4)
        }
        .card()
    }

    private func profitTile(_ title: String, _ value: Double, _ tint: Color, _ icon: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: icon).foregroundStyle(tint)
            Text(value.asCurrency).font(.headline).minimumScaleFactor(0.6).lineLimit(1)
            Text(title).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(tint.opacity(0.10), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    // MARK: Bar — value by category

    private var valueByCategoryCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("insights.valueByCategory".loc).font(.headline)

            Chart(store.valueByCategory(), id: \.category) { entry in
                BarMark(
                    x: .value("Value", entry.value),
                    y: .value("Category", entry.category.rawValue)
                )
                .foregroundStyle(entry.category.color.gradient)
                .cornerRadius(8)
                .annotation(position: .trailing) {
                    Text(entry.value.asCurrency)
                        .font(.caption2).foregroundStyle(.secondary)
                }
            }
            .chartXAxis(.hidden)
            .frame(height: CGFloat(store.valueByCategory().count) * 44 + 20)
        }
        .card()
    }

    // MARK: Donut — quantity share

    private var quantityShareCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("insights.stockDistribution".loc).font(.headline)

            Chart(store.quantityByCategory(), id: \.category) { entry in
                SectorMark(
                    angle: .value("Units", entry.qty),
                    innerRadius: .ratio(0.6),
                    angularInset: 2
                )
                .foregroundStyle(entry.category.color)
                .cornerRadius(4)
            }
            .frame(height: 220)

            // Legend
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())],
                      alignment: .leading, spacing: 8) {
                ForEach(store.quantityByCategory(), id: \.category) { entry in
                    HStack(spacing: 6) {
                        Circle().fill(entry.category.color).frame(width: 9, height: 9)
                        Text(entry.category.nameKey.loc).font(.caption)
                        Spacer()
                        Text("\(StockMovement.fmt(entry.qty))").font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .card()
    }

    // MARK: Top value products

    private var topValueCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("insights.highestValue".loc).font(.headline)
            ForEach(store.items.sorted { $0.totalValue > $1.totalValue }.prefix(5)) { item in
                HStack(spacing: 12) {
                    ProductThumb(item: item, size: 34, corner: 10)
                    Text(item.name).font(.subheadline.weight(.medium)).lineLimit(1)
                    Spacer()
                    Text(item.totalValue.asCurrency)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Theme.accent)
                }
            }
        }
        .card()
    }
}

#Preview {
    InsightsView().environment(InventoryStore())
}
