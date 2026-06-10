//
//  AssistantView.swift
//  inventory app
//
//  The AI business assistant. Shows suggested questions and a free-text box;
//  sends the user's question plus a data snapshot to the AI and shows replies.
//  Requires an API key (entered in Settings); otherwise prompts to add one.
//

import SwiftUI

struct AssistantView: View {
    @Environment(InventoryStore.self) private var store
    @Environment(ExpenseStore.self) private var expenses
    @Environment(LoanStore.self) private var loans
    @Environment(ReceiptStore.self) private var receipts
    @Environment(AIKeyStore.self) private var keyStore
    @Environment(\.dismiss) private var dismiss
    @AppStorage("businessName") private var businessName = ""

    @State private var messages: [ChatMessage] = []
    @State private var input = ""
    @State private var sending = false
    @State private var errorText: String?
    @State private var pendingAction: AgentAction?      // awaiting user confirm
    @State private var actionDone: String?              // success message
    @FocusState private var inputFocused: Bool

    private let suggestions: [(icon: String, key: String)] = [
        ("chart.line.uptrend.xyaxis", "ai.q.profitToday"),
        ("exclamationmark.triangle.fill", "ai.q.lowStock"),
        ("person.2.fill", "ai.q.whoOwes"),
        ("creditcard.fill", "ai.q.spending"),
        ("star.fill", "ai.q.bestSeller"),
        ("flame.fill", "ai.q.fastToday")
    ]

    var body: some View {
        NavigationStack {
            Group {
                if !keyStore.hasKey {
                    needsKeyView
                } else {
                    chatView
                }
            }
            .navigationTitle("ai.title".loc)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("settings.done".loc) { dismiss() }
                }
                if !messages.isEmpty {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button { messages.removeAll() } label: {
                            Image(systemName: "trash")
                        }
                    }
                }
            }
        }
    }

    // MARK: No key yet

    private var needsKeyView: some View {
        VStack(spacing: 16) {
            Image(systemName: "key.fill")
                .font(.system(size: 44)).foregroundStyle(Theme.accent)
            Text("ai.needKey".loc).font(.headline)
            Text("ai.needKeyHint".loc)
                .font(.subheadline).foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(32)
    }

    // MARK: Chat

    private var chatView: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 12) {
                        if messages.isEmpty {
                            intro
                            suggestionGrid
                        }
                        ForEach(messages) { msg in
                            bubble(msg).id(msg.id)
                        }
                        if sending {
                            typingBubble.id("typing")
                        }
                        if let errorText {
                            Text(errorText)
                                .font(.caption).foregroundStyle(Color(hex: "EF4444"))
                                .padding(.horizontal, 12)
                        }
                    }
                    .padding(16)
                }
                .onChange(of: messages.count) { _, _ in
                    if let lastID = messages.last?.id {
                        withAnimation { proxy.scrollTo(lastID, anchor: .bottom) }
                    }
                }
                .onChange(of: sending) { _, s in
                    if s { withAnimation { proxy.scrollTo("typing", anchor: .bottom) } }
                }
            }

            inputBar
        }
        .overlay {
            if let action = pendingAction {
                actionConfirmCard(action)
            }
        }
    }

    // MARK: Action confirm card

    private func actionConfirmCard(_ action: AgentAction) -> some View {
        ZStack {
            Color.black.opacity(0.5).ignoresSafeArea()
                .onTapGesture { } // block taps behind
            VStack(spacing: 18) {
                Image(systemName: actionIcon(action))
                    .font(.system(size: 44))
                    .foregroundStyle(isDestructive(action) ? Color(hex: "EF4444") : Theme.accent)
                Text("agent.confirmTitle".loc).font(.title3.bold())

                // Plain-language description of what will happen.
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(actionDetails(action), id: \.0) { row in
                        HStack {
                            Text(row.0).foregroundStyle(.secondary)
                            Spacer()
                            Text(row.1).fontWeight(.semibold).multilineTextAlignment(.trailing)
                        }
                        .font(.subheadline)
                    }
                }
                .padding(14)
                .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 14))

                HStack(spacing: 12) {
                    Button { pendingAction = nil; Haptics.tap() } label: {
                        Text("agent.cancel".loc)
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity).padding(.vertical, 13)
                            .background(Color(.tertiarySystemFill), in: Capsule())
                            .foregroundStyle(.primary)
                    }
                    Button { performAction(action) } label: {
                        Text(isDestructive(action) ? "agent.delete".loc : "agent.confirm".loc)
                            .font(.subheadline.weight(.bold))
                            .frame(maxWidth: .infinity).padding(.vertical, 13)
                            .background(isDestructive(action) ? AnyShapeStyle(Color(hex: "EF4444")) : AnyShapeStyle(Theme.brand), in: Capsule())
                            .foregroundStyle(.white)
                    }
                }
                .buttonStyle(PressableStyle())
            }
            .padding(24)
            .frame(maxWidth: 340)
            .background(Color(.secondarySystemGroupedBackground),
                        in: RoundedRectangle(cornerRadius: 26, style: .continuous))
            .padding(.horizontal, 24)
            .transition(.scale(scale: 0.92).combined(with: .opacity))
        }
    }

    private func actionIcon(_ a: AgentAction) -> String {
        switch a {
        case .addExpense:    return "creditcard.fill"
        case .addLoan:       return "person.2.fill"
        case .recordPayment: return "checkmark.circle.fill"
        case .addProduct:    return "shippingbox.fill"
        case .recordSale:    return "cart.fill"
        case .restock:       return "arrow.down.circle.fill"
        case .modifyProduct: return "pencil.circle.fill"
        case .deleteProduct: return "trash.fill"
        }
    }

    private func isDestructive(_ a: AgentAction) -> Bool {
        if case .deleteProduct = a { return true }
        return false
    }

    /// Rows shown in the confirm card (label, value).
    private func actionDetails(_ a: AgentAction) -> [(String, String)] {
        let cur = Loc.currency
        switch a {
        case let .addExpense(amount, category, note):
            return [("agent.f.action".loc, "agent.t.addExpense".loc),
                    ("agent.f.amount".loc, "\(Int(amount)) \(cur)"),
                    ("agent.f.category".loc, expenseCategory(category).nameKey.loc),
                    ("agent.f.note".loc, note.isEmpty ? "—" : note)]
        case let .addLoan(person, amount, direction, _, dueInDays):
            return [("agent.f.action".loc, "agent.t.addLoan".loc),
                    ("agent.f.person".loc, person),
                    ("agent.f.amount".loc, "\(Int(amount)) \(cur)"),
                    ("agent.f.type".loc, loanDirection(direction).labelKey.loc),
                    ("agent.f.due".loc, "\(dueInDays ?? 7) " + "agent.f.days".loc)]
        case let .recordPayment(person, amount):
            return [("agent.f.action".loc, "agent.t.payment".loc),
                    ("agent.f.person".loc, person),
                    ("agent.f.amount".loc, "\(Int(amount)) \(cur)")]
        case let .addProduct(name, category, unit, quantity, cost, price):
            return [("agent.f.action".loc, "agent.t.addProduct".loc),
                    ("agent.f.name".loc, name),
                    ("agent.f.category".loc, itemCategory(category).rawValue),
                    ("agent.f.qty".loc, "\(StockMovement.fmt(quantity)) \(sellUnit(unit).labelKey.loc)"),
                    ("agent.f.cost".loc, "\(Int(cost)) \(cur)"),
                    ("agent.f.price".loc, "\(Int(price)) \(cur)")]
        case let .recordSale(product, quantity, unitPrice, buyer):
            let item = findProduct(product)
            let unit = item?.unit.labelKey.loc ?? ""
            let price = unitPrice > 0 ? unitPrice : (item?.price ?? 0)
            var rows: [(String, String)] = [
                ("agent.f.action".loc, "agent.t.sale".loc),
                ("agent.f.product".loc, item?.name ?? product),
                ("agent.f.qty".loc, "\(StockMovement.fmt(quantity)) \(unit)"),
                ("agent.f.price".loc, "\(Int(price)) \(cur)"),
                ("agent.f.total".loc, "\(Int(quantity * price)) \(cur)")]
            if !buyer.isEmpty { rows.append(("agent.f.buyer".loc, buyer)) }
            return rows
        case let .restock(product, quantity):
            let item = findProduct(product)
            return [("agent.f.action".loc, "agent.t.restock".loc),
                    ("agent.f.product".loc, item?.name ?? product),
                    ("agent.f.qty".loc, "+\(StockMovement.fmt(quantity)) \(item?.unit.labelKey.loc ?? "")")]
        case let .modifyProduct(product, newPrice, newCost, newQuantity):
            let item = findProduct(product)
            var rows: [(String, String)] = [
                ("agent.f.action".loc, "agent.t.modify".loc),
                ("agent.f.product".loc, item?.name ?? product)]
            if let p = newPrice { rows.append(("agent.f.newPrice".loc, "\(Int(p)) \(cur)")) }
            if let c = newCost { rows.append(("agent.f.newCost".loc, "\(Int(c)) \(cur)")) }
            if let q = newQuantity { rows.append(("agent.f.newQty".loc, "\(InventoryItem.formatQty(q, unit: item?.unit ?? .kg)) \(item?.unit.labelKey.loc ?? "")")) }
            return rows
        case let .deleteProduct(product):
            let item = findProduct(product)
            return [("agent.f.action".loc, "agent.t.delete".loc),
                    ("agent.f.product".loc, item?.name ?? product),
                    ("agent.f.warning".loc, "agent.deleteWarn".loc)]
        }
    }

    private var intro: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Image(systemName: "sparkles").foregroundStyle(Theme.accent)
                Text("ai.greeting".loc).font(.headline)
            }
            Text("ai.greetingHint".loc)
                .font(.subheadline).foregroundStyle(.secondary)
        }
        .padding(.bottom, 4)
    }

    private var suggestionGrid: some View {
        let cols = [GridItem(.flexible()), GridItem(.flexible())]
        return LazyVGrid(columns: cols, spacing: 10) {
            ForEach(suggestions, id: \.key) { s in
                Button {
                    ask(s.key.loc)
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: s.icon).font(.caption).foregroundStyle(Theme.accent)
                        Text(s.key.loc).font(.caption.weight(.medium))
                            .multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(10)
                    .background(Theme.accent.opacity(0.10), in: RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(.plain)
                .disabled(sending)
            }
        }
    }

    private func bubble(_ msg: ChatMessage) -> some View {
        HStack {
            if msg.role == .user { Spacer(minLength: 40) }
            Text(msg.text)
                .font(.subheadline)
                .padding(.horizontal, 14).padding(.vertical, 10)
                .background(
                    msg.role == .user ? AnyShapeStyle(Theme.brand) : AnyShapeStyle(Color(.secondarySystemBackground)),
                    in: RoundedRectangle(cornerRadius: 16, style: .continuous)
                )
                .foregroundStyle(msg.role == .user ? .white : .primary)
                .textSelection(.enabled)
            if msg.role == .assistant { Spacer(minLength: 40) }
        }
    }

    private var typingBubble: some View {
        HStack {
            HStack(spacing: 4) {
                ForEach(0..<3) { i in
                    Circle().frame(width: 7, height: 7)
                        .foregroundStyle(.secondary)
                        .opacity(0.5)
                        .scaleEffect(sending ? 1 : 0.6)
                        .animation(.easeInOut(duration: 0.6).repeatForever().delay(Double(i) * 0.2), value: sending)
                }
            }
            .padding(.horizontal, 14).padding(.vertical, 12)
            .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16))
            Spacer(minLength: 40)
        }
    }

    private var inputBar: some View {
        HStack(spacing: 10) {
            TextField("ai.placeholder".loc, text: $input, axis: .vertical)
                .lineLimit(1...4)
                .focused($inputFocused)
                .padding(.horizontal, 14).padding(.vertical, 10)
                .background(Color(.secondarySystemBackground), in: Capsule())

            Button {
                ask(input)
            } label: {
                Image(systemName: "arrow.up.circle.fill")
                    .font(.system(size: 30))
                    .foregroundStyle(canSend ? Theme.accent : .secondary)
            }
            .disabled(!canSend)
        }
        .padding(12)
        .background(.ultraThinMaterial)
    }

    private var canSend: Bool {
        !sending && !input.trimmingCharacters(in: .whitespaces).isEmpty
    }

    // MARK: Send

    private func ask(_ question: String) {
        let q = question.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty, !sending else { return }
        guard let key = keyStore.key else { return }

        inputFocused = false
        errorText = nil
        messages.append(ChatMessage(role: .user, text: q))
        input = ""
        sending = true

        let snapshot = AIChatService.snapshot(store: store, expenses: expenses,
                                              loans: loans, businessName: businessName)
        let system = AIChatService.agentSystemPrompt(snapshot: snapshot)
        let service = AIChatService(apiKey: key)
        let convo = messages

        Task {
            do {
                let reply = try await service.send(history: convo, systemPrompt: system)
                await MainActor.run {
                    // If the model proposed an action, show a confirm card instead
                    // of dumping raw JSON into the chat.
                    if let action = AgentAction.parse(from: reply) {
                        pendingAction = action
                    } else {
                        messages.append(ChatMessage(role: .assistant, text: reply))
                    }
                    sending = false
                    Haptics.success()
                }
            } catch {
                await MainActor.run {
                    errorText = error.localizedDescription
                    sending = false
                    Haptics.tap()
                }
            }
        }
    }

    // MARK: - Perform a confirmed action

    private func performAction(_ action: AgentAction) {
        switch action {
        case let .addExpense(amount, category, note):
            guard amount > 0 else { break }
            expenses.add(amount: amount, category: expenseCategory(category),
                         note: note, date: Date())
            actionDone = String(format: "agent.done.expense".loc,
                                "\(Int(amount)) \(Loc.currency)", note.isEmpty ? "—" : note)

        case let .addLoan(person, amount, direction, note, dueInDays):
            guard amount > 0, !person.isEmpty else { break }
            let due = Calendar.current.date(byAdding: .day, value: dueInDays ?? 7, to: Date()) ?? Date()
            loans.add(person: person, amount: amount, direction: loanDirection(direction),
                      note: note, dueDate: due)
            actionDone = String(format: "agent.done.loan".loc, person, "\(Int(amount)) \(Loc.currency)")

        case let .recordPayment(person, amount):
            guard amount > 0 else { break }
            // Match an open loan by person name (most recent unsettled).
            if let loan = loans.loans.first(where: {
                $0.person.lowercased() == person.lowercased() && !$0.isSettled }) {
                loans.addPayment(to: loan, amount: amount)
                actionDone = String(format: "agent.done.payment".loc,
                                    "\(Int(amount)) \(Loc.currency)", person)
            } else {
                actionDone = String(format: "agent.done.noLoan".loc, person)
            }

        case let .addProduct(name, category, unit, quantity, cost, price):
            guard !name.isEmpty else { break }
            let cat = itemCategory(category)
            let item = InventoryItem(
                name: name, sku: store.nextSKU(for: cat), category: cat,
                unit: sellUnit(unit), quantity: max(0, quantity),
                cost: cost, price: price, lowStockThreshold: 5)
            store.add(item)
            actionDone = String(format: "agent.done.product".loc, name)

        case let .recordSale(product, quantity, unitPrice, buyer):
            guard quantity > 0, let item = findProduct(product) else {
                actionDone = String(format: "agent.done.noProduct".loc, product); break
            }
            let price = unitPrice > 0 ? unitPrice : item.price
            // Deduct stock, recording the agreed sale price on the movement.
            store.adjustQuantity(item, by: -quantity, reason: .sale,
                                 note: "AI assistant", unitPrice: price)
            // Save a receipt so it shows in history & reports.
            let line = SaleLine(name: item.name, quantity: quantity, unitPrice: price,
                                unitLabel: item.unit.labelKey.loc)
            receipts.save(kind: .sale, business: businessName, buyer: buyer,
                          lines: [line], date: Date())
            actionDone = String(format: "agent.done.sale".loc,
                                "\(InventoryItem.formatQty(quantity, unit: item.unit)) \(item.unit.labelKey.loc)", item.name,
                                "\(Int(quantity * price)) \(Loc.currency)")

        case let .restock(product, quantity):
            guard quantity > 0, let item = findProduct(product) else {
                actionDone = String(format: "agent.done.noProduct".loc, product); break
            }
            store.adjustQuantity(item, by: quantity, reason: .restock, note: "AI assistant")
            actionDone = String(format: "agent.done.restock".loc,
                                "\(InventoryItem.formatQty(quantity, unit: item.unit)) \(item.unit.labelKey.loc)", item.name)

        case let .modifyProduct(product, newPrice, newCost, newQuantity):
            guard let item = findProduct(product) else {
                actionDone = String(format: "agent.done.noProduct".loc, product); break
            }
            var updated = item
            if let p = newPrice { updated.price = p }
            if let c = newCost { updated.cost = c }
            store.update(updated)
            // Quantity change goes through adjustQuantity so it logs a movement.
            if let q = newQuantity, q != item.quantity {
                store.adjustQuantity(updated, by: q - item.quantity,
                                     reason: .adjustment, note: "AI assistant")
            }
            actionDone = String(format: "agent.done.modify".loc, item.name)

        case let .deleteProduct(product):
            guard let item = findProduct(product) else {
                actionDone = String(format: "agent.done.noProduct".loc, product); break
            }
            store.delete(item)
            actionDone = String(format: "agent.done.delete".loc, item.name)
        }

        // Append a confirmation line into the chat, then clear the card.
        if let done = actionDone {
            messages.append(ChatMessage(role: .assistant, text: done))
        }
        pendingAction = nil
        Haptics.success()
    }

    // Find a product by name: exact (case-insensitive) first, then contains.
    private func findProduct(_ name: String) -> InventoryItem? {
        let q = name.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return nil }
        if let exact = store.items.first(where: { $0.name.lowercased() == q }) { return exact }
        return store.items.first(where: { $0.name.lowercased().contains(q) || q.contains($0.name.lowercased()) })
    }

    // Defensive string→enum mapping (falls back to a safe default).
    private func expenseCategory(_ s: String) -> ExpenseCategory {
        ExpenseCategory(rawValue: s) ?? {
            switch s.lowercased() {
            case "transport", "transportation": return .transport
            case "marketfees", "market", "fees": return .marketFees
            case "utilities", "utility": return .utilities
            default: return .other
            }
        }()
    }
    private func loanDirection(_ s: String) -> LoanDirection {
        switch s.lowercased() {
        case "iowethem", "iowe", "i_owe": return .iOweThem
        default: return .theyOweMe
        }
    }
    private func itemCategory(_ s: String) -> ItemCategory {
        switch s.lowercased() {
        case "fruits", "fruit": return .fruits
        case "vegetables", "vegetable", "veg": return .vegetables
        case "grains", "grain", "legumes": return .grains
        case "dairy", "eggs": return .dairy
        case "meat", "fish": return .meat
        case "herbs", "spices", "herb": return .herbs
        default: return .other
        }
    }
    private func sellUnit(_ s: String) -> SellUnit {
        switch s.lowercased() {
        case "kg", "kilo", "kilogram": return .kg
        case "caisse", "crate", "box": return .caisse
        case "sac", "sack", "bag": return .sac
        case "piece", "unit", "each": return .piece
        default: return .caisse
        }
    }
}

#Preview {
    AssistantView()
        .environment(InventoryStore())
        .environment(ExpenseStore())
        .environment(LoanStore())
        .environment(ReceiptStore())
        .environment(AIKeyStore())
}
