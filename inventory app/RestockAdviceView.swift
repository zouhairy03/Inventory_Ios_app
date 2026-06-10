//
//  RestockAdviceView.swift
//  inventory app
//
//  Asks the AI for a practical "what to buy tomorrow" plan based on what sold
//  fast today and what's low. Reuses the snapshot + AIChatService.
//

import SwiftUI

struct RestockAdviceView: View {
    @Environment(InventoryStore.self) private var store
    @Environment(ExpenseStore.self) private var expenses
    @Environment(LoanStore.self) private var loans
    @Environment(AIKeyStore.self) private var keyStore
    @Environment(\.dismiss) private var dismiss
    @AppStorage("businessName") private var businessName = ""

    @State private var advice = ""
    @State private var loading = false
    @State private var errorText: String?

    var body: some View {
        NavigationStack {
            Group {
                if !keyStore.hasKey {
                    needsKey
                } else {
                    content
                }
            }
            .navigationTitle("restock.title".loc)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("settings.done".loc) { dismiss() }
                }
                if keyStore.hasKey && !loading {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button { generate() } label: {
                            Image(systemName: "arrow.clockwise")
                        }
                    }
                }
            }
            .onAppear { if advice.isEmpty && keyStore.hasKey { generate() } }
        }
    }

    private var needsKey: some View {
        VStack(spacing: 16) {
            Image(systemName: "key.fill").font(.system(size: 44)).foregroundStyle(Theme.accent)
            Text("ai.needKey".loc).font(.headline)
            Text("ai.needKeyHint".loc)
                .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
        .padding(32)
    }

    private var content: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 10) {
                    Image(systemName: "cart.badge.plus")
                        .font(.title2).foregroundStyle(Color(hex: "10B981"))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("restock.heading".loc).font(.headline)
                        Text("restock.subtitle".loc).font(.caption).foregroundStyle(.secondary)
                    }
                }
                .padding(.top, 4)

                if loading {
                    HStack(spacing: 10) {
                        ProgressView()
                        Text("restock.thinking".loc).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.top, 40)
                } else if let errorText {
                    VStack(spacing: 12) {
                        Image(systemName: "exclamationmark.triangle")
                            .font(.title).foregroundStyle(Color(hex: "F59E0B"))
                        Text(errorText).font(.subheadline).foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                        Button("restock.retry".loc) { generate() }
                            .buttonStyle(.borderedProminent)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 30)
                } else if !advice.isEmpty {
                    Text(advice)
                        .font(.subheadline)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(16)
                        .background(Color(.secondarySystemBackground),
                                    in: RoundedRectangle(cornerRadius: 16, style: .continuous))

                    Text("restock.disclaimer".loc)
                        .font(.caption2).foregroundStyle(.secondary)
                }
            }
            .padding(16)
        }
    }

    private func generate() {
        guard let key = keyStore.key else { return }
        loading = true
        errorText = nil

        let snapshot = AIChatService.snapshot(store: store, expenses: expenses,
                                             loans: loans, businessName: businessName)
        let system = AIChatService.restockPrompt(snapshot: snapshot)
        let service = AIChatService(apiKey: key)
        // A single user turn kicks off the plan.
        let convo = [ChatMessage(role: .user, text: "restock.ask".loc)]

        Task {
            do {
                let reply = try await service.send(history: convo, systemPrompt: system)
                await MainActor.run {
                    advice = reply
                    loading = false
                    Haptics.success()
                }
            } catch {
                await MainActor.run {
                    errorText = error.localizedDescription
                    loading = false
                    Haptics.tap()
                }
            }
        }
    }
}

#Preview {
    RestockAdviceView()
        .environment(InventoryStore())
        .environment(ExpenseStore())
        .environment(LoanStore())
        .environment(AIKeyStore())
}
