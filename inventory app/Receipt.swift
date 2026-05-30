//
//  Receipt.swift
//  inventory app
//
//  Builds sale receipts, goods-received summaries, purchase orders and
//  stock-take reports as PDFs, and shares them through the standard iOS share
//  sheet (WhatsApp, Files, AirDrop, Mail, Print…).
//

import SwiftUI
import UIKit

/// One line on a receipt / received summary (same product merges into one line).
struct SaleLine: Identifiable {
    let id = UUID()
    var name: String
    var quantity: Int
    var unitPrice: Double
    var lineTotal: Double { Double(quantity) * unitPrice }
}

/// Wraps a temp file URL so it can drive a `.sheet(item:)`.
struct ShareItem: Identifiable {
    let id = UUID()
    let url: URL
}

// MARK: - Receipt / received PDF builder

enum DocKind {
    case sale          // customer receipt: shows prices + money total
    case receiving     // goods received: shows unit counts + total units

    var defaultTitle: String { self == .sale ? "Receipt" : "Goods Received" }
}

enum ReceiptPDF {
    /// Render lines into a narrow receipt-style PDF; returns a temp file URL.
    static func make(kind: DocKind, business: String, lines: [SaleLine], date: Date) -> URL? {
        let pageWidth: CGFloat = 320
        let margin: CGFloat = 26
        let rowH: CGFloat = 22

        let topH: CGFloat = 116
        let bottomH: CGFloat = 100
        let bodyH = CGFloat(max(lines.count, 1)) * rowH
        let pageRect = CGRect(x: 0, y: 0, width: pageWidth, height: topH + bodyH + bottomH)

        let renderer = UIGraphicsPDFRenderer(bounds: pageRect)
        let fileName = kind == .sale ? "receipt.pdf" : "goods-received.pdf"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(fileName)

        do {
            try renderer.writePDF(to: url) { ctx in
                ctx.beginPage()
                var y: CGFloat = margin

                let trimmed = business.trimmingCharacters(in: .whitespaces)
                let header = trimmed.isEmpty ? kind.defaultTitle : trimmed
                PDFDraw.centered(header, font: .systemFont(ofSize: 21, weight: .bold),
                                 color: .label, y: &y, width: pageWidth, gap: 4)
                if !trimmed.isEmpty {
                    PDFDraw.centered(kind.defaultTitle, font: .systemFont(ofSize: 12, weight: .semibold),
                                     color: .secondaryLabel, y: &y, width: pageWidth, gap: 2)
                }
                PDFDraw.centered(date.formatted(date: .abbreviated, time: .shortened),
                                 font: .systemFont(ofSize: 11), color: .secondaryLabel,
                                 y: &y, width: pageWidth, gap: 16)

                PDFDraw.separator(y: &y, margin: margin, width: pageWidth)

                let itemFont = UIFont.systemFont(ofSize: 12)
                for line in lines {
                    let right = kind == .sale ? line.lineTotal.asCurrency : "×\(line.quantity)"
                    let left  = kind == .sale ? "\(line.quantity)× \(line.name)" : line.name
                    PDFDraw.row(left: left, right: right, font: itemFont, color: .label,
                                y: &y, margin: margin, width: pageWidth, rowH: rowH)
                }

                PDFDraw.separator(y: &y, margin: margin, width: pageWidth)

                let units = lines.reduce(0) { $0 + $1.quantity }
                if kind == .sale {
                    let total = lines.reduce(0) { $0 + $1.lineTotal }
                    PDFDraw.row(left: "Total (\(units) item\(units == 1 ? "" : "s"))",
                                right: total.asCurrency,
                                font: .systemFont(ofSize: 15, weight: .bold), color: .label,
                                y: &y, margin: margin, width: pageWidth, rowH: 28)
                    y += 14
                    PDFDraw.centered("Thank you!", font: .systemFont(ofSize: 12, weight: .medium),
                                     color: .secondaryLabel, y: &y, width: pageWidth, gap: 0)
                } else {
                    PDFDraw.row(left: "Products: \(lines.count)",
                                right: "\(units) unit\(units == 1 ? "" : "s")",
                                font: .systemFont(ofSize: 15, weight: .bold), color: .label,
                                y: &y, margin: margin, width: pageWidth, rowH: 28)
                }
            }
            return url
        } catch { return nil }
    }
}

// MARK: - Purchase order PDF (A4, grouped by supplier)

struct POItem {
    let name: String
    let sku: String
    let inStock: Int
    let orderQty: Int
}

struct POGroup {
    let supplier: String
    let supplierContact: String
    let items: [POItem]
}

enum PurchaseOrderPDF {
    static func make(business: String, groups: [POGroup], date: Date) -> URL? {
        guard !groups.isEmpty else { return nil }
        let page = CGRect(x: 0, y: 0, width: 595, height: 842)   // A4 @ 72dpi
        let margin: CGFloat = 40
        let right = page.width - margin
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("purchase-order.pdf")

        // Column anchors
        let colStock = right - 150
        let colOrder = right - 60

        let renderer = UIGraphicsPDFRenderer(bounds: page)
        do {
            try renderer.writePDF(to: url) { ctx in
                ctx.beginPage()
                var y: CGFloat = margin

                let biz = business.trimmingCharacters(in: .whitespaces)
                PDFDraw.left(biz.isEmpty ? "Purchase Order" : biz,
                             font: .systemFont(ofSize: 22, weight: .bold),
                             color: .label, x: margin, y: &y, maxWidth: right - margin, gap: 2)
                if !biz.isEmpty {
                    PDFDraw.left("Purchase Order", font: .systemFont(ofSize: 13, weight: .semibold),
                                 color: .secondaryLabel, x: margin, y: &y, maxWidth: right - margin, gap: 2)
                }
                PDFDraw.left(date.formatted(date: .abbreviated, time: .shortened),
                             font: .systemFont(ofSize: 11), color: .secondaryLabel,
                             x: margin, y: &y, maxWidth: right - margin, gap: 14)

                func ensureSpace(_ needed: CGFloat) {
                    if y + needed > page.height - margin { ctx.beginPage(); y = margin }
                }

                for group in groups {
                    ensureSpace(70)
                    PDFDraw.hline(y: &y, x0: margin, x1: right, color: .label, weight: 1.2, gapBefore: 4, gapAfter: 8)

                    PDFDraw.left(group.supplier, font: .systemFont(ofSize: 15, weight: .bold),
                                 color: .label, x: margin, y: &y, maxWidth: right - margin, gap: 1)
                    let contact = group.supplierContact.trimmingCharacters(in: .whitespaces)
                    if !contact.isEmpty {
                        PDFDraw.left(contact, font: .systemFont(ofSize: 11), color: .secondaryLabel,
                                     x: margin, y: &y, maxWidth: right - margin, gap: 8)
                    } else {
                        y += 6
                    }

                    // Column headers
                    let head = UIFont.systemFont(ofSize: 10, weight: .semibold)
                    PDFDraw.text("PRODUCT", font: head, color: .secondaryLabel, at: CGPoint(x: margin, y: y))
                    PDFDraw.rightAligned("IN STOCK", font: head, color: .secondaryLabel, rightX: colStock + 40, y: y)
                    PDFDraw.rightAligned("ORDER", font: head, color: .secondaryLabel, rightX: colOrder + 40, y: y)
                    y += 16
                    PDFDraw.hline(y: &y, x0: margin, x1: right, color: .separator, weight: 0.6, gapBefore: 0, gapAfter: 6)

                    let rowFont = UIFont.systemFont(ofSize: 12)
                    for it in group.items {
                        ensureSpace(22)
                        let label = it.sku.isEmpty ? it.name : "\(it.name)  ·  \(it.sku)"
                        PDFDraw.text(label, font: rowFont, color: .label,
                                     at: CGPoint(x: margin, y: y), maxWidth: colStock - margin - 10)
                        PDFDraw.rightAligned("\(it.inStock)", font: rowFont, color: .secondaryLabel,
                                             rightX: colStock + 40, y: y)
                        PDFDraw.rightAligned("\(it.orderQty)", font: .systemFont(ofSize: 12, weight: .bold),
                                             color: .label, rightX: colOrder + 40, y: y)
                        y += 22
                    }

                    let totalUnits = group.items.reduce(0) { $0 + $1.orderQty }
                    PDFDraw.hline(y: &y, x0: margin, x1: right, color: .separator, weight: 0.6, gapBefore: 2, gapAfter: 6)
                    PDFDraw.rightAligned("Total to order: \(totalUnits) unit\(totalUnits == 1 ? "" : "s")",
                                         font: .systemFont(ofSize: 12, weight: .semibold),
                                         color: .label, rightX: colOrder + 40, y: y)
                    y += 26
                }
            }
            return url
        } catch { return nil }
    }
}

// MARK: - Stock-take report PDF (A4)

struct StockTakeLine {
    let name: String
    let sku: String
    let expected: Int
    let counted: Int
    var diff: Int { counted - expected }
}

enum StockTakePDF {
    static func make(business: String, lines: [StockTakeLine], date: Date) -> URL? {
        guard !lines.isEmpty else { return nil }
        let page = CGRect(x: 0, y: 0, width: 595, height: 842)
        let margin: CGFloat = 40
        let right = page.width - margin
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("stock-take.pdf")

        let colExp  = right - 200
        let colCnt  = right - 110
        let colDiff = right - 20

        let renderer = UIGraphicsPDFRenderer(bounds: page)
        do {
            try renderer.writePDF(to: url) { ctx in
                ctx.beginPage()
                var y: CGFloat = margin

                let biz = business.trimmingCharacters(in: .whitespaces)
                PDFDraw.left(biz.isEmpty ? "Stock Take" : biz,
                             font: .systemFont(ofSize: 22, weight: .bold),
                             color: .label, x: margin, y: &y, maxWidth: right - margin, gap: 2)
                if !biz.isEmpty {
                    PDFDraw.left("Stock Take Report", font: .systemFont(ofSize: 13, weight: .semibold),
                                 color: .secondaryLabel, x: margin, y: &y, maxWidth: right - margin, gap: 2)
                }
                PDFDraw.left(date.formatted(date: .abbreviated, time: .shortened),
                             font: .systemFont(ofSize: 11), color: .secondaryLabel,
                             x: margin, y: &y, maxWidth: right - margin, gap: 14)

                func ensureSpace(_ needed: CGFloat) {
                    if y + needed > page.height - margin { ctx.beginPage(); y = margin }
                }

                let head = UIFont.systemFont(ofSize: 10, weight: .semibold)
                PDFDraw.text("PRODUCT", font: head, color: .secondaryLabel, at: CGPoint(x: margin, y: y))
                PDFDraw.rightAligned("SYSTEM", font: head, color: .secondaryLabel, rightX: colExp, y: y)
                PDFDraw.rightAligned("COUNTED", font: head, color: .secondaryLabel, rightX: colCnt, y: y)
                PDFDraw.rightAligned("DIFF", font: head, color: .secondaryLabel, rightX: colDiff, y: y)
                y += 16
                PDFDraw.hline(y: &y, x0: margin, x1: right, color: .label, weight: 1, gapBefore: 0, gapAfter: 6)

                let rowFont = UIFont.systemFont(ofSize: 12)
                for line in lines {
                    ensureSpace(22)
                    let label = line.sku.isEmpty ? line.name : "\(line.name)  ·  \(line.sku)"
                    PDFDraw.text(label, font: rowFont, color: .label,
                                 at: CGPoint(x: margin, y: y), maxWidth: colExp - margin - 60)
                    PDFDraw.rightAligned("\(line.expected)", font: rowFont, color: .secondaryLabel, rightX: colExp, y: y)
                    PDFDraw.rightAligned("\(line.counted)", font: rowFont, color: .label, rightX: colCnt, y: y)
                    let diffColor: UIColor = line.diff == 0 ? .secondaryLabel
                        : (line.diff > 0 ? UIColor(red: 0.06, green: 0.72, blue: 0.51, alpha: 1)
                                         : UIColor(red: 0.94, green: 0.27, blue: 0.27, alpha: 1))
                    let diffText = line.diff > 0 ? "+\(line.diff)" : "\(line.diff)"
                    PDFDraw.rightAligned(diffText, font: .systemFont(ofSize: 12, weight: .bold),
                                         color: diffColor, rightX: colDiff, y: y)
                    y += 22
                }

                PDFDraw.hline(y: &y, x0: margin, x1: right, color: .separator, weight: 0.6, gapBefore: 2, gapAfter: 6)
                let discrepancies = lines.filter { $0.diff != 0 }.count
                PDFDraw.left("Products counted: \(lines.count)   •   Discrepancies: \(discrepancies)",
                             font: .systemFont(ofSize: 12, weight: .semibold), color: .label,
                             x: margin, y: &y, maxWidth: right - margin, gap: 0)
            }
            return url
        } catch { return nil }
    }
}

// MARK: - Shared PDF drawing helpers

enum PDFDraw {
    static func centered(_ text: String, font: UIFont, color: UIColor,
                         y: inout CGFloat, width: CGFloat, gap: CGFloat) {
        let p = NSMutableParagraphStyle(); p.alignment = .center; p.lineBreakMode = .byTruncatingTail
        let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color, .paragraphStyle: p]
        (text as NSString).draw(in: CGRect(x: 12, y: y, width: width - 24, height: font.lineHeight),
                                withAttributes: attrs)
        y += font.lineHeight + gap
    }

    static func left(_ text: String, font: UIFont, color: UIColor,
                     x: CGFloat, y: inout CGFloat, maxWidth: CGFloat, gap: CGFloat) {
        let p = NSMutableParagraphStyle(); p.lineBreakMode = .byTruncatingTail
        let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color, .paragraphStyle: p]
        (text as NSString).draw(in: CGRect(x: x, y: y, width: maxWidth, height: font.lineHeight),
                                withAttributes: attrs)
        y += font.lineHeight + gap
    }

    static func text(_ text: String, font: UIFont, color: UIColor,
                     at point: CGPoint, maxWidth: CGFloat? = nil) {
        let p = NSMutableParagraphStyle(); p.lineBreakMode = .byTruncatingTail
        let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color, .paragraphStyle: p]
        let w = maxWidth ?? 400
        (text as NSString).draw(in: CGRect(x: point.x, y: point.y, width: w, height: font.lineHeight),
                                withAttributes: attrs)
    }

    static func rightAligned(_ text: String, font: UIFont, color: UIColor, rightX: CGFloat, y: CGFloat) {
        let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
        let size = (text as NSString).size(withAttributes: attrs)
        (text as NSString).draw(at: CGPoint(x: rightX - size.width, y: y), withAttributes: attrs)
    }

    static func row(left: String, right: String, font: UIFont, color: UIColor,
                    y: inout CGFloat, margin: CGFloat, width: CGFloat, rowH: CGFloat) {
        let rightAttrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
        let rightSize = (right as NSString).size(withAttributes: rightAttrs)
        let rightX = width - margin - rightSize.width
        (right as NSString).draw(at: CGPoint(x: rightX, y: y), withAttributes: rightAttrs)

        let lp = NSMutableParagraphStyle(); lp.lineBreakMode = .byTruncatingTail
        let leftAttrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color, .paragraphStyle: lp]
        let leftWidth = max(rightX - margin - 10, 20)
        (left as NSString).draw(in: CGRect(x: margin, y: y, width: leftWidth, height: font.lineHeight),
                                withAttributes: leftAttrs)
        y += rowH
    }

    static func separator(y: inout CGFloat, margin: CGFloat, width: CGFloat) {
        hline(y: &y, x0: margin, x1: width - margin, color: .separator, weight: 0.8, gapBefore: 0, gapAfter: 12)
    }

    static func hline(y: inout CGFloat, x0: CGFloat, x1: CGFloat, color: UIColor,
                      weight: CGFloat, gapBefore: CGFloat, gapAfter: CGFloat) {
        y += gapBefore
        let path = UIBezierPath()
        path.move(to: CGPoint(x: x0, y: y))
        path.addLine(to: CGPoint(x: x1, y: y))
        color.setStroke()
        path.lineWidth = weight
        path.stroke()
        y += gapAfter
    }
}

// MARK: - WhatsApp deep link helper

enum WhatsApp {
    /// Build a wa.me URL with prefilled text. Needs at least a few digits to be valid.
    static func url(phone: String, text: String) -> URL? {
        let digits = phone.filter(\.isNumber)
        guard digits.count >= 6 else { return nil }
        let encoded = text.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        return URL(string: "https://wa.me/\(digits)?text=\(encoded)")
    }

    /// True if a contact string looks like it contains a usable phone number.
    static func looksLikePhone(_ contact: String) -> Bool {
        contact.filter(\.isNumber).count >= 6
    }
}

// MARK: - System share sheet

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}
