//
//  FinancialReport.swift
//  inventory app
//
//  Builds a printable A4 PDF financial report over a custom date range:
//  Sales per transaction, Cost of goods, Expenses, Loans created, and a
//  Net-profit summary. Uses fixed PDF colors (never adaptive — see PDFDraw).
//

import SwiftUI
import UIKit

struct FinancialReport {
    var business: String
    var start: Date
    var end: Date

    // Pre-filtered, ready-to-render rows.
    var sales: [SaleRow]          // each sale transaction in range
    var purchases: [PurchaseRow] = []   // stock received / restocked in range
    var expenses: [ExpenseRow]
    var loans: [LoanRow]

    struct SaleRow {
        var date: Date
        var name: String
        var qty: Double
        var unitLabel: String
        var unitPrice: Double
        var unitCost: Double
        var revenue: Double { qty * unitPrice }
        var cost: Double { qty * unitCost }
        var profit: Double { revenue - cost }
    }
    struct PurchaseRow {
        var date: Date
        var name: String
        var qty: Double
        var unitLabel: String
        var unitCost: Double
        var total: Double { qty * unitCost }
    }
    struct ExpenseRow {
        var date: Date
        var category: String
        var note: String
        var amount: Double
    }
    struct LoanRow {
        var date: Date
        var person: String
        var direction: String
        var amount: Double
        var due: Date
        var status: String
    }

    // Totals
    var totalRevenue: Double { sales.reduce(0) { $0 + $1.revenue } }
    var totalCOGS: Double { sales.reduce(0) { $0 + $1.cost } }
    var grossProfit: Double { totalRevenue - totalCOGS }
    var totalPurchases: Double { purchases.reduce(0) { $0 + $1.total } }
    var totalExpenses: Double { expenses.reduce(0) { $0 + $1.amount } }
    var netProfit: Double { grossProfit - totalExpenses }
}

enum FinancialReportPDF {
    // A4 portrait
    static let pageW: CGFloat = 595
    static let pageH: CGFloat = 842
    static let margin: CGFloat = 40

    static func make(_ r: FinancialReport) -> URL? {
        let cur = Loc.currency
        let pageRect = CGRect(x: 0, y: 0, width: pageW, height: pageH)
        let renderer = UIGraphicsPDFRenderer(bounds: pageRect)
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("Financial-Report.pdf")

        let df = DateFormatter(); df.dateStyle = .medium
        let dft = DateFormatter(); dft.dateFormat = "dd/MM HH:mm"

        do {
            try renderer.writePDF(to: url) { ctx in
                var y: CGFloat = margin
                var pageStarted = false

                func newPage() {
                    ctx.beginPage(); y = margin; pageStarted = true
                }
                // Start a new page if there isn't room for `needed` more points.
                func ensure(_ needed: CGFloat) {
                    if !pageStarted { newPage(); return }
                    if y + needed > pageH - margin { newPage() }
                }

                func sectionTitle(_ t: String) {
                    ensure(40)
                    PDFDraw.text(t, font: .systemFont(ofSize: 14, weight: .bold),
                                 color: PDFDraw.ink, at: CGPoint(x: margin, y: y))
                    y += 22
                    PDFDraw.separator(y: &y, margin: margin, width: pageW)
                }

                // Two-column row helper with fixed widths.
                func line(_ cols: [(text: String, x: CGFloat, bold: Bool, right: Bool)],
                          size: CGFloat = 10, rowH: CGFloat = 16) {
                    ensure(rowH)
                    for c in cols {
                        let f = UIFont.systemFont(ofSize: size, weight: c.bold ? .semibold : .regular)
                        if c.right {
                            PDFDraw.rightAligned(c.text, font: f, color: PDFDraw.ink,
                                              rightX: c.x, y: y)
                        } else {
                            PDFDraw.text(c.text, font: f, color: PDFDraw.ink,
                                         at: CGPoint(x: c.x, y: y))
                        }
                    }
                    y += rowH
                }

                // ===== Header =====
                newPage()
                let shop = r.business.trimmingCharacters(in: .whitespaces)
                PDFDraw.text(shop.isEmpty ? "report.title".loc : shop,
                             font: .systemFont(ofSize: 22, weight: .bold),
                             color: PDFDraw.ink, at: CGPoint(x: margin, y: y))
                y += 28
                PDFDraw.text("report.title".loc, font: .systemFont(ofSize: 13, weight: .semibold),
                             color: PDFDraw.inkSoft, at: CGPoint(x: margin, y: y))
                y += 18
                PDFDraw.text("\(df.string(from: r.start))  —  \(df.string(from: r.end))",
                             font: .systemFont(ofSize: 11), color: PDFDraw.inkSoft,
                             at: CGPoint(x: margin, y: y))
                y += 24

                // ===== Summary (top, so it's first thing seen) =====
                sectionTitle("report.summary".loc)
                let rightX = pageW - margin
                func sumRow(_ label: String, _ value: Double, bold: Bool = false) {
                    line([(label, margin, bold, false),
                          ("\(money(value)) \(cur)", rightX, bold, true)],
                         size: bold ? 12 : 11, rowH: bold ? 20 : 17)
                }
                sumRow("report.revenue".loc, r.totalRevenue)
                sumRow("report.cogs".loc, r.totalCOGS)
                sumRow("report.grossProfit".loc, r.grossProfit, bold: true)
                sumRow("report.purchasesSection".loc, r.totalPurchases)
                sumRow("report.expenses".loc, r.totalExpenses)
                sumRow("report.netProfit".loc, r.netProfit, bold: true)
                y += 6
                PDFDraw.text("report.salesCount".loc + ": \(r.sales.count)   "
                             + "report.expCount".loc + ": \(r.expenses.count)   "
                             + "report.loanCount".loc + ": \(r.loans.count)",
                             font: .systemFont(ofSize: 9), color: PDFDraw.inkSoft,
                             at: CGPoint(x: margin, y: y))
                y += 24

                // column x positions (shared by the detail tables)
                let cDate = margin
                let cItem = margin + 70
                let cQty = margin + 210
                let cPrice = margin + 300
                let cRev = margin + 390
                let cProfit = pageW - margin

                // ===== Sales per transaction =====
                sectionTitle("report.salesSection".loc)
                line([("report.col.date".loc, cDate, true, false),
                      ("report.col.item".loc, cItem, true, false),
                      ("report.col.qty".loc, cQty, true, false),
                      ("report.col.price".loc, cPrice, true, false),
                      ("report.col.revenue".loc, cRev, true, false),
                      ("report.col.profit".loc, cProfit, true, true)], size: 9)
                if r.sales.isEmpty {
                    line([("report.none".loc, margin, false, false)])
                } else {
                    for s in r.sales {
                        line([
                            (dft.string(from: s.date), cDate, false, false),
                            (trim(s.name, 20), cItem, false, false),
                            ("\(StockMovement.fmt(s.qty))\(s.unitLabel.isEmpty ? "" : " \(s.unitLabel)")", cQty, false, false),
                            ("\(money(s.unitPrice)) \(cur)", cPrice, false, false),
                            ("\(money(s.revenue)) \(cur)", cRev, false, false),
                            ("\(money(s.profit)) \(cur)", cProfit, false, true)
                        ], size: 9, rowH: 15)
                    }
                }
                y += 10

                // ===== Cost of goods (per item sold) =====
                sectionTitle("report.cogsSection".loc)
                line([("report.col.item".loc, cDate, true, false),
                      ("report.col.qty".loc, cQty, true, false),
                      ("report.col.unitCost".loc, cPrice, true, false),
                      ("report.col.costValue".loc, cProfit, true, true)], size: 9)
                if r.sales.isEmpty {
                    line([("report.none".loc, margin, false, false)])
                } else {
                    for s in r.sales {
                        line([
                            (trim(s.name, 28), cDate, false, false),
                            ("\(StockMovement.fmt(s.qty))\(s.unitLabel.isEmpty ? "" : " \(s.unitLabel)")", cQty, false, false),
                            ("\(money(s.unitCost)) \(cur)", cPrice, false, false),
                            ("\(money(s.cost)) \(cur)", cProfit, false, true)
                        ], size: 9, rowH: 15)
                    }
                    line([("report.totalCogs".loc, cDate, true, false),
                          ("\(money(r.totalCOGS)) \(cur)", cProfit, true, true)], size: 10, rowH: 18)
                }
                y += 10

                // ===== Stock received (purchases) =====
                sectionTitle("report.purchasesSection".loc)
                line([("report.col.date".loc, cDate, true, false),
                      ("report.col.item".loc, cItem, true, false),
                      ("report.col.qty".loc, cQty, true, false),
                      ("report.col.unitCost".loc, cPrice, true, false),
                      ("report.col.costValue".loc, cProfit, true, true)], size: 9)
                if r.purchases.isEmpty {
                    line([("report.none".loc, margin, false, false)])
                } else {
                    for p in r.purchases {
                        line([
                            (dft.string(from: p.date), cDate, false, false),
                            (trim(p.name, 20), cItem, false, false),
                            ("\(StockMovement.fmt(p.qty))\(p.unitLabel.isEmpty ? "" : " \(p.unitLabel)")", cQty, false, false),
                            ("\(money(p.unitCost)) \(cur)", cPrice, false, false),
                            ("\(money(p.total)) \(cur)", cProfit, false, true)
                        ], size: 9, rowH: 15)
                    }
                    line([("report.totalPurchases".loc, cDate, true, false),
                          ("\(money(r.totalPurchases)) \(cur)", cProfit, true, true)], size: 10, rowH: 18)
                }
                y += 10

                // ===== Expenses =====
                sectionTitle("report.expSection".loc)
                line([("report.col.date".loc, cDate, true, false),
                      ("report.col.category".loc, cItem, true, false),
                      ("report.col.note".loc, cQty, true, false),
                      ("report.col.amount".loc, cProfit, true, true)], size: 9)
                if r.expenses.isEmpty {
                    line([("report.none".loc, margin, false, false)])
                } else {
                    for e in r.expenses {
                        line([
                            (dft.string(from: e.date), cDate, false, false),
                            (trim(e.category, 18), cItem, false, false),
                            (trim(e.note, 24), cQty, false, false),
                            ("\(money(e.amount)) \(cur)", cProfit, false, true)
                        ], size: 9, rowH: 15)
                    }
                    line([("report.totalExp".loc, cDate, true, false),
                          ("\(money(r.totalExpenses)) \(cur)", cProfit, true, true)], size: 10, rowH: 18)
                }
                y += 10

                // ===== Loans created =====
                sectionTitle("report.loanSection".loc)
                line([("report.col.date".loc, cDate, true, false),
                      ("report.col.person".loc, cItem, true, false),
                      ("report.col.type".loc, cQty, true, false),
                      ("report.col.due".loc, cPrice, true, false),
                      ("report.col.amount".loc, cProfit, true, true)], size: 9)
                if r.loans.isEmpty {
                    line([("report.none".loc, margin, false, false)])
                } else {
                    for l in r.loans {
                        line([
                            (dft.string(from: l.date), cDate, false, false),
                            (trim(l.person, 16), cItem, false, false),
                            (trim(l.direction, 14), cQty, false, false),
                            (df.string(from: l.due), cPrice, false, false),
                            ("\(money(l.amount)) \(cur)", cProfit, false, true)
                        ], size: 9, rowH: 15)
                    }
                }
                y += 14

                // Footer note
                ensure(20)
                PDFDraw.text("report.generated".loc + " " + df.string(from: Date()),
                             font: .systemFont(ofSize: 8), color: PDFDraw.inkSoft,
                             at: CGPoint(x: margin, y: y))
            }
            return url
        } catch { return nil }
    }

    private static func trim(_ s: String, _ n: Int) -> String {
        s.count <= n ? s : String(s.prefix(n - 1)) + "…"
    }

    /// Format money without losing decimals: "5.5", "30", "12.25" — drops the
    /// fraction only when the value is a whole number (so no "30.00").
    private static func money(_ v: Double) -> String {
        if v == v.rounded() { return String(Int(v)) }
        // Up to 2 decimals, trailing zeros trimmed.
        return String(format: "%.2f", v)
            .replacingOccurrences(of: #"0+$"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"\.$"#, with: "", options: .regularExpression)
    }
}
