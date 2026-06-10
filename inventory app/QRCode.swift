//
//  QRCode.swift
//  inventory app
//

import SwiftUI
import CoreImage.CIFilterBuiltins

// MARK: - Generator

enum QRCodeGenerator {
    private static let context = CIContext()
    private static let filter = CIFilter.qrCodeGenerator()

    static func image(from string: String) -> UIImage? {
        filter.message = Data(string.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage else { return nil }
        // Scale up so the QR stays crisp when displayed/printed.
        let scaled = output.transformed(by: CGAffineTransform(scaleX: 12, y: 12))
        guard let cg = context.createCGImage(scaled, from: scaled.extent) else { return nil }
        return UIImage(cgImage: cg)
    }
}

// MARK: - Reusable QR view

struct QRCodeView: View {
    let string: String
    var size: CGFloat = 150

    var body: some View {
        Group {
            if let img = QRCodeGenerator.image(from: string) {
                Image(uiImage: img)
                    .interpolation(.none)         // keep edges sharp
                    .resizable()
                    .scaledToFit()
            } else {
                Image(systemName: "qrcode")
                    .resizable()
                    .scaledToFit()
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: size, height: size)
    }
}

// MARK: - Printable / shareable label sheet (single product)

struct QRLabelSheet: View {
    let item: InventoryItem
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VStack(spacing: 22) {
                VStack(spacing: 16) {
                    QRCodeView(string: item.sku, size: 220)
                        .padding(20)
                        .background(.white, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                        .shadow(color: .black.opacity(0.08), radius: 12, y: 6)

                    VStack(spacing: 4) {
                        Text(item.name).font(.headline)
                        Text(item.sku).font(.subheadline).foregroundStyle(.secondary)
                    }
                }

                if let img = QRCodeGenerator.image(from: item.sku) {
                    ShareLink(item: Image(uiImage: img),
                              preview: SharePreview(item.name, image: Image(uiImage: img))) {
                        Label("qr.shareLabel".loc, systemImage: "square.and.arrow.up")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(Theme.brand, in: Capsule())
                            .foregroundStyle(.white)
                    }
                    .padding(.horizontal)
                }

                Spacer()
            }
            .padding(.top, 30)
            .frame(maxWidth: .infinity)
            .background(Color(.systemGroupedBackground))
            .navigationTitle("qr.productLabel".loc)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("common.done".loc) { dismiss() }
                }
            }
        }
    }
}

// MARK: - Batch label PDF (many products → printable sheet)

enum QRLabelsPDF {
    /// Lay out QR labels in a grid on A4 pages. Returns a temp file URL.
    static func make(items: [InventoryItem]) -> URL? {
        guard !items.isEmpty else { return nil }

        // A4 at 72 dpi.
        let pageRect = CGRect(x: 0, y: 0, width: 595, height: 842)
        let margin: CGFloat = 36
        let cols = 3
        let rows = 5
        let perPage = cols * rows

        let usableW = pageRect.width - margin * 2
        let usableH = pageRect.height - margin * 2
        let cellW = usableW / CGFloat(cols)
        let cellH = usableH / CGFloat(rows)
        let qrSize = min(cellW, cellH) - 46     // leave room for the two text lines

        let renderer = UIGraphicsPDFRenderer(bounds: pageRect)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("labels.pdf")

        do {
            try renderer.writePDF(to: url) { ctx in
                for (index, item) in items.enumerated() {
                    if index % perPage == 0 { ctx.beginPage() }

                    let slot = index % perPage
                    let r = slot / cols
                    let c = slot % cols
                    let cellX = margin + CGFloat(c) * cellW
                    let cellY = margin + CGFloat(r) * cellH

                    // QR centered in the upper part of the cell.
                    if let qr = QRCodeGenerator.image(from: item.sku) {
                        let qrX = cellX + (cellW - qrSize) / 2
                        let qrY = cellY + 6
                        qr.draw(in: CGRect(x: qrX, y: qrY, width: qrSize, height: qrSize))
                    }

                    // Name + SKU under the QR.
                    let nameP = NSMutableParagraphStyle()
                    nameP.alignment = .center; nameP.lineBreakMode = .byTruncatingTail
                    let nameAttrs: [NSAttributedString.Key: Any] = [
                        .font: UIFont.systemFont(ofSize: 9, weight: .semibold),
                        .foregroundColor: UIColor.label, .paragraphStyle: nameP
                    ]
                    let skuAttrs: [NSAttributedString.Key: Any] = [
                        .font: UIFont.systemFont(ofSize: 8),
                        .foregroundColor: UIColor.secondaryLabel, .paragraphStyle: nameP
                    ]
                    let textY = cellY + 6 + qrSize + 4
                    (item.name as NSString).draw(
                        in: CGRect(x: cellX + 4, y: textY, width: cellW - 8, height: 12),
                        withAttributes: nameAttrs)
                    (item.sku as NSString).draw(
                        in: CGRect(x: cellX + 4, y: textY + 13, width: cellW - 8, height: 11),
                        withAttributes: skuAttrs)
                }
            }
            return url
        } catch { return nil }
    }
}
