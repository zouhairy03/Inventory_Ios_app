//
//  ItemRow.swift
//  inventory app
//

import SwiftUI

struct ItemRow: View {
    let item: InventoryItem
    @State private var fill: CGFloat = 0

    var body: some View {
        HStack(spacing: 14) {
            thumbnail

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(item.name)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                    Spacer()
                    Text(item.price.asCurrency)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Theme.accent)
                }

                HStack(spacing: 8) {
                    Text(item.sku)
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text("\(item.formattedQuantity) in stock")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(item.status.color)
                }

                // Stock progress bar
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color(.tertiarySystemFill))
                        Capsule()
                            .fill(item.status.color)
                            .frame(width: geo.size.width * fill)
                    }
                }
                .frame(height: 5)
            }
        }
        .contentShape(Rectangle())
        .padding(.vertical, 6)
        .onAppear {
            withAnimation(.easeOut(duration: 0.7)) { fill = item.stockFraction }
        }
        .onChange(of: item.quantity) { _, _ in
            withAnimation(.spring) { fill = item.stockFraction }
        }
    }

    @ViewBuilder
    private var thumbnail: some View {
        if item.hasPhoto, let ui = PhotoStore.image(for: item.id, version: item.photoVersion) {
            Image(uiImage: ui)
                .resizable()
                .scaledToFill()
                .frame(width: 48, height: 48)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        } else {
            Image(systemName: item.category.icon)
                .font(.title3)
                .foregroundStyle(item.category.color)
                .frame(width: 48, height: 48)
                .background(item.category.color.opacity(0.14),
                            in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
    }
}
