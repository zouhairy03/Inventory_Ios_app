//
//  AIChatService.swift
//  inventory app
//
//  Builds a compact snapshot of the user's business data and sends it, with the
//  user's question, to the Anthropic Messages API to get a conversational answer.
//
//  Privacy note: the snapshot below is what leaves the device. It is a summary
//  (totals, names, counts) — enough for the assistant to answer business
//  questions — sent only when the user asks something.
//

import Foundation

struct ChatMessage: Identifiable, Equatable {
    enum Role { case user, assistant }
    let id = UUID()
    let role: Role
    var text: String
}

enum AIChatError: LocalizedError {
    case noKey
    case badResponse(String)
    case network(String)

    var errorDescription: String? {
        switch self {
        case .noKey: return "ai.err.noKey".loc
        case .badResponse(let m): return m
        case .network(let m): return m
        }
    }
}

// MARK: - Agent actions
//
// When the user asks the assistant to CHANGE something (add an expense, loan,
// payment, or product), the model returns a JSON action. The app shows a
// confirm card and only performs it after the user taps Confirm.

enum AgentAction: Equatable {
    case addExpense(amount: Double, category: String, note: String)
    case addLoan(person: String, amount: Double, direction: String, note: String, dueInDays: Int?)
    case recordPayment(person: String, amount: Double)
    case addProduct(name: String, category: String, unit: String, quantity: Double, cost: Double, price: Double)
    case recordSale(product: String, quantity: Double, unitPrice: Double, buyer: String)
    case restock(product: String, quantity: Double)
    case modifyProduct(product: String, newPrice: Double?, newCost: Double?, newQuantity: Double?)
    case deleteProduct(product: String)

    /// Parse an action out of the model's raw reply. Returns nil for normal
    /// text answers. Defensive: tolerates code fences and surrounding prose.
    static func parse(from text: String) -> AgentAction? {
        // Find a JSON object containing "action".
        guard let data = extractJSON(text),
              let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let action = (obj["action"] as? String)?.lowercased()
        else { return nil }

        func d(_ k: String) -> Double {
            if let v = obj[k] as? Double { return v }
            if let v = obj[k] as? Int { return Double(v) }
            if let v = obj[k] as? String { return Double(v.filter { $0.isNumber || $0 == "." }) ?? 0 }
            return 0
        }
        func optD(_ k: String) -> Double? {
            guard obj[k] != nil, !(obj[k] is NSNull) else { return nil }
            let v = d(k); return v > 0 ? v : nil
        }
        func s(_ k: String) -> String { (obj[k] as? String)?.trimmingCharacters(in: .whitespaces) ?? "" }
        func i(_ k: String) -> Int? {
            if let v = obj[k] as? Int { return v }
            if let v = obj[k] as? Double { return Int(v) }
            if let v = obj[k] as? String, let n = Int(v.filter { $0.isNumber }) { return n }
            return nil
        }

        switch action {
        case "add_expense":
            return .addExpense(amount: d("amount"), category: s("category"), note: s("note"))
        case "add_loan":
            return .addLoan(person: s("person"), amount: d("amount"),
                            direction: s("direction"), note: s("note"), dueInDays: i("due_in_days"))
        case "record_payment":
            return .recordPayment(person: s("person"), amount: d("amount"))
        case "add_product":
            return .addProduct(name: s("name"), category: s("category"), unit: s("unit"),
                               quantity: d("quantity"), cost: d("cost"), price: d("price"))
        case "record_sale":
            return .recordSale(product: s("product"), quantity: d("quantity"),
                               unitPrice: d("unit_price"), buyer: s("buyer"))
        case "restock":
            return .restock(product: s("product"), quantity: d("quantity"))
        case "modify_product":
            return .modifyProduct(product: s("product"), newPrice: optD("new_price"),
                                  newCost: optD("new_cost"), newQuantity: optD("new_quantity"))
        case "delete_product":
            return .deleteProduct(product: s("product"))
        default:
            return nil
        }
    }

    /// Pull the first {...} block out of arbitrary text (handles ```json fences).
    private static func extractJSON(_ text: String) -> Data? {
        guard let open = text.firstIndex(of: "{"),
              let close = text.lastIndex(of: "}"), open < close else { return nil }
        let slice = text[open...close]
        return String(slice).data(using: .utf8)
    }
}

struct AIChatService {
    let apiKey: String

    /// System prompt that lets the assistant either answer OR propose an action.
    static func agentSystemPrompt(snapshot: String) -> String {
        """
        You are a helpful business assistant inside an inventory and sales app for a \
        produce wholesaler. You can do two things:

        1) ANSWER questions about the business using ONLY the data snapshot below. \
        Be concise and practical. Use the currency shown. Don't invent numbers.

        2) When the user asks you to ADD or RECORD something (an expense, a loan, a \
        loan payment, or a new product), DO NOT do it in prose. Instead reply with a \
        SINGLE JSON object and nothing else, in one of these exact shapes:

        Add an expense:
        {"action":"add_expense","amount":200,"category":"transport","note":"Ahmad"}
        category must be one of: transport, marketFees, utilities, other.

        Add a loan (someone owes the user, or the user owes someone):
        {"action":"add_loan","person":"Ahmad","amount":200,"direction":"theyOweMe","note":"","due_in_days":7}
        direction must be "theyOweMe" (they owe the user) or "iOweThem" (user owes them). \
        due_in_days is optional (omit or null if unknown).

        Record a payment toward an existing loan:
        {"action":"record_payment","person":"Ahmad","amount":100}

        Add a new product:
        {"action":"add_product","name":"Oranges","category":"fruits","unit":"caisse","quantity":50,"cost":40,"price":55}
        category one of: fruits, vegetables, grains, dairy, meat, herbs, other. \
        unit one of: kg, caisse, sac, piece.

        Record a sale of an existing product:
        {"action":"record_sale","product":"Oranges","quantity":10,"unit_price":55,"buyer":"Karim"}
        unit_price is the agreed price per unit. buyer is optional (use "" if not given). \
        This deducts stock and saves a receipt.

        Add stock to an existing product (restock / received goods):
        {"action":"restock","product":"Oranges","quantity":30}

        Change an existing product's price, cost, or quantity:
        {"action":"modify_product","product":"Oranges","new_price":60,"new_cost":null,"new_quantity":null}
        Include only the fields being changed; set the others to null.

        Delete a product entirely:
        {"action":"delete_product","product":"Oranges"}

        Rules for actions:
        - Output ONLY the JSON object, no extra text, no code fences.
        - Infer sensible fields from the user's wording. If an amount/price is missing, do \
        not guess it — instead answer in plain text asking for it.
        - "X takes 200 transport" or "I paid 200 for transport" = an expense.
        - "X owes me 200" = add_loan theyOweMe. "I owe X 200" = add_loan iOweThem.
        - "sell/sold N <product> at P" = record_sale. "received/got/buy N <product>" or \
        "add N to <product>" (existing product) = restock.
        - "change/set <product> price to P" = modify_product. "delete/remove <product>" = delete_product.
        - For record_sale, restock, modify_product, delete_product: use the product name \
        exactly as it appears in the data when possible.
        - Answer in the language the user writes in for plain-text replies.

        \(snapshot)
        """
    }

    /// Build the business-data snapshot the assistant reasons over.
    @MainActor
    static func snapshot(store: InventoryStore, expenses: ExpenseStore,
                         loans: LoanStore, businessName: String) -> String {
        let today = store.salesStats(.today)
        let week = store.salesStats(.week)
        let month = store.salesStats(.month)
        let cur = Loc.currency

        var out = "BUSINESS DATA SNAPSHOT\n"
        if !businessName.isEmpty { out += "Business: \(businessName)\n" }
        out += "Currency: \(cur)\n\n"

        out += "SALES TODAY: revenue \(Int(today.revenue)) \(cur), profit \(Int(today.profit)) \(cur), \(StockMovement.fmt(today.units)) units, \(today.sales) sales\n"
        out += "SALES THIS WEEK: revenue \(Int(week.revenue)) \(cur), profit \(Int(week.profit)) \(cur), \(StockMovement.fmt(week.units)) units\n"
        out += "SALES THIS MONTH: revenue \(Int(month.revenue)) \(cur), profit \(Int(month.profit)) \(cur), \(StockMovement.fmt(month.units)) units\n\n"

        // Expenses + net profit
        let expToday = expenses.total(in: .today)
        let expWeek = expenses.total(in: .week)
        let expMonth = expenses.total(in: .month)
        out += "EXPENSES: today \(Int(expToday)) \(cur), week \(Int(expWeek)) \(cur), month \(Int(expMonth)) \(cur)\n"
        out += "NET PROFIT: today \(Int(today.profit - expToday)) \(cur), week \(Int(week.profit - expWeek)) \(cur), month \(Int(month.profit - expMonth)) \(cur)\n"
        let breakdown = expenses.breakdown(in: .month)
        if !breakdown.isEmpty {
            let parts = breakdown.map { "\($0.category.rawValue) \(Int($0.total)) \(cur)" }.joined(separator: ", ")
            out += "EXPENSE BREAKDOWN (month): \(parts)\n"
        }
        out += "\n"

        // Loans
        out += "LOANS: they owe me \(Int(loans.owedToMe)) \(cur) total, I owe \(Int(loans.iOwe)) \(cur) total. Overdue: \(loans.overdueCount), due soon: \(loans.dueSoonCount)\n"
        let activeLoans = loans.loans.filter { !$0.isSettled }.prefix(15)
        if !activeLoans.isEmpty {
            out += "OPEN LOANS:\n"
            for l in activeLoans {
                let dir = l.direction == .theyOweMe ? "owes me" : "I owe"
                out += "- \(l.person) \(dir) \(Int(l.remaining)) \(cur), due \(l.dueDate.formatted(date: .abbreviated, time: .omitted)), status \(l.status.rawValue)\n"
            }
        }
        out += "\n"

        // Stock overview
        out += "STOCK: \(store.skuCount) products, \(StockMovement.fmt(store.totalItems)) total units, retail value \(Int(store.totalValue)) \(cur)\n"
        let low = store.lowStockItems.prefix(20)
        if !low.isEmpty {
            out += "LOW / OUT OF STOCK:\n"
            for it in low {
                out += "- \(it.name): \(StockMovement.fmt(it.quantity)) \(it.unit.labelKey.loc) left (alert at \(StockMovement.fmt(it.lowStockThreshold))), status \(it.status == .out ? "OUT" : "LOW")\n"
            }
        }

        // Full product list with stock + price (cap to keep it compact)
        out += "\nALL PRODUCTS (name | stock | cost | price):\n"
        for it in store.items.prefix(60) {
            out += "- \(it.name) | \(StockMovement.fmt(it.quantity)) \(it.unit.labelKey.loc) | cost \(Int(it.cost)) | price \(Int(it.price))\n"
        }

        // Today's movers (sold today), best sellers
        let movers = store.items
            .map { (it: $0, s: store.dayStats(for: $0)) }
            .filter { $0.s.soldToday > 0 }
            .sorted { $0.s.soldToday > $1.s.soldToday }
            .prefix(10)
        if !movers.isEmpty {
            out += "\nSELLING TODAY (most to least):\n"
            for m in movers {
                out += "- \(m.it.name): sold \(StockMovement.fmt(m.s.soldToday)), \(StockMovement.fmt(m.s.left)) left, revenue \(Int(m.s.revenueToday)) \(cur)\n"
            }
        }

        return out
    }

    /// System prompt that tells the assistant how to behave.
    /// System prompt for a focused "what should I buy tomorrow" buying plan.
    /// Build a focused prompt to suggest a sale price for one product, using its
    /// cost and recent actual sale prices. Returns just a number + one short line.
    static func pricePrompt(productName: String, cost: Double, unit: String,
                            currency: String, defaultPrice: Double,
                            recentPrices: [Double]) -> String {
        let recent = recentPrices.isEmpty
            ? "none yet"
            : recentPrices.map { "\(Int($0))" }.joined(separator: ", ")
        return """
        You help a produce wholesaler set a fair SALE PRICE for one product during \
        negotiation. Suggest a single price per \(unit), in \(currency), that keeps a \
        healthy margin above cost while staying realistic versus recent sales.

        Product: \(productName)
        Cost (what they paid): \(Int(cost)) \(currency) per \(unit)
        Current default price: \(Int(defaultPrice)) \(currency) per \(unit)
        Recent actual sale prices per \(unit): \(recent)

        Reply in EXACTLY this format, nothing else:
        PRICE: <number>
        WHY: <one short sentence>
        """
    }

    /// Recent sale prices for one product (most recent first, capped).
    @MainActor
    static func recentSalePrices(for item: InventoryItem, store: InventoryStore,
                                 limit: Int = 8) -> [Double] {
        store.history(for: item)
            .filter { $0.reason == .sale && $0.unitPrice > 0 }
            .prefix(limit)
            .map { $0.unitPrice }
    }

    /// Parse "PRICE: 55\nWHY: ..." into (price, reason).
    static func parsePrice(_ text: String) -> (price: Double, why: String)? {
        var price: Double?
        var why = ""
        for raw in text.split(separator: "\n") {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.uppercased().hasPrefix("PRICE:") {
                let num = line.dropFirst(6).trimmingCharacters(in: .whitespaces)
                    .filter { $0.isNumber || $0 == "." }
                price = Double(num)
            } else if line.uppercased().hasPrefix("WHY:") {
                why = line.dropFirst(4).trimmingCharacters(in: .whitespaces)
            }
        }
        guard let p = price, p > 0 else { return nil }
        return (p, why)
    }

    static func restockPrompt(snapshot: String) -> String {
        """
        You are a buying advisor for a fruit/produce wholesaler. Based ONLY on the \
        data snapshot below, produce a short, practical RESTOCK PLAN for tomorrow. \
        Focus on: products that sold fast or sold out today (buy more, suggest a \
        rough quantity), products that are low or out of stock, and products that \
        barely moved (suggest holding off). Be concise — use short bullet lines, \
        each starting with the product name. Give rough quantities in the product's \
        own unit when you can infer them from today's pace. End with one short \
        overall tip. Use the currency shown. Do not invent products or numbers not \
        in the data. Answer in the language implied by the product names / the user, \
        defaulting to English. Keep it under ~12 lines.

        \(snapshot)
        """
    }

    static func systemPrompt(snapshot: String) -> String {
        """
        You are a helpful business assistant inside an inventory and sales app for a \
        fruit/produce wholesaler. Answer the user's questions about THEIR business \
        using ONLY the data snapshot below. Be concise and practical — this is a busy \
        market seller. Use the currency shown. If the data doesn't contain the answer, \
        say so briefly rather than inventing numbers. When useful, give a short \
        actionable suggestion (e.g. what to restock, which debts are overdue). You can \
        answer in the language the user writes in (English, French, or Arabic).

        \(snapshot)
        """
    }

    /// Send the conversation to the Anthropic API and return the assistant reply.
    func send(history: [ChatMessage], systemPrompt: String) async throws -> String {
        guard !apiKey.isEmpty else { throw AIChatError.noKey }

        let url = URL(string: "https://api.anthropic.com/v1/messages")!
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 40
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        req.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")

        let apiMessages: [[String: Any]] = history.map { m in
            ["role": m.role == .user ? "user" : "assistant",
             "content": m.text]
        }
        let body: [String: Any] = [
            "model": "claude-haiku-4-5-20251001",
            "max_tokens": 700,
            "system": systemPrompt,
            "messages": apiMessages
        ]
        req.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response): (Data, URLResponse)
        do {
            (data, response) = try await URLSession.shared.data(for: req)
        } catch {
            throw AIChatError.network(error.localizedDescription)
        }

        guard let http = response as? HTTPURLResponse else {
            throw AIChatError.badResponse("ai.err.generic".loc)
        }

        // Parse Anthropic response or error.
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]

        if http.statusCode != 200 {
            // Surface a helpful message for the common cases.
            if http.statusCode == 401 { throw AIChatError.badResponse("ai.err.badKey".loc) }
            if http.statusCode == 429 { throw AIChatError.badResponse("ai.err.rateLimit".loc) }
            if let err = json?["error"] as? [String: Any],
               let msg = err["message"] as? String {
                throw AIChatError.badResponse(msg)
            }
            throw AIChatError.badResponse("ai.err.generic".loc)
        }

        // content is an array of blocks; concatenate text blocks.
        if let content = json?["content"] as? [[String: Any]] {
            let text = content.compactMap { block -> String? in
                guard (block["type"] as? String) == "text" else { return nil }
                return block["text"] as? String
            }.joined(separator: "\n")
            if !text.isEmpty { return text }
        }
        throw AIChatError.badResponse("ai.err.generic".loc)
    }
}
