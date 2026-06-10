//
//  SettingsView.swift
//  inventory app
//

import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @Environment(InventoryStore.self) private var store
    @Environment(ThemeManager.self) private var themeManager
    @Environment(LocalizationManager.self) private var loc
    @Environment(ReceiptStore.self) private var receiptStore
    @Environment(ExpenseStore.self) private var expenseStore
    @Environment(LoanStore.self) private var loanStore
    @Environment(AIKeyStore.self) private var aiKey
    @Environment(AppRouter.self) private var router
    @Environment(\.dismiss) private var dismiss
    @State private var apiKeyInput = ""
    @State private var reportStart = Calendar.current.startOfDay(for: Date())
    @State private var reportEnd = Date()
    @State private var reportShare: ShareItem?
    @State private var buildingReport = false

    @AppStorage(NotificationManager.enabledKey) private var alertsEnabled = false
    @AppStorage("businessName") private var businessName = ""
    @AppStorage(AppLock.enabledKey) private var appLockEnabled = false

    @State private var productsURL: URL?
    @State private var activityURL: URL?

    @State private var showImporter = false
    @State private var importResult: String?
    @State private var showClearConfirm = false
    @State private var permissionDenied = false

    // Backup & restore
    @State private var backupURL: URL?
    @State private var showRestorePicker = false
    @State private var pendingRestore: URL?
    @State private var restoreSummary: InventoryStore.BackupSummary?
    @State private var showRestoreConfirm = false
    @State private var restoreMessage: String?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    NavigationLink {
                        AccountSettingsView()
                    } label: {
                        menuRow("account.title".loc, "person.crop.circle.fill", Theme.accent)
                    }
                    NavigationLink {
                        appearanceScreen
                    } label: {
                        menuRow("settings.appearance".loc, "paintbrush.fill", Color(hex: "EC4899"))
                    }
                    NavigationLink {
                        notificationsScreen
                    } label: {
                        menuRow("settings.notifications".loc, "bell.badge.fill", Color(hex: "F59E0B"))
                    }
                    NavigationLink {
                        securityScreen
                    } label: {
                        menuRow("settings.security".loc, "lock.fill", Color(hex: "10B981"))
                    }
                    NavigationLink {
                        aiScreen
                    } label: {
                        menuRow("ai.title".loc, "sparkles", Color(hex: "A855F7"))
                    }
                    NavigationLink {
                        reportScreen
                    } label: {
                        menuRow("report.menuTitle".loc, "doc.text.fill", Color(hex: "0EA5E9"))
                    }
                    Button {
                        router.startTour = true
                        dismiss()
                    } label: {
                        menuRow("tour.showAgain".loc, "questionmark.circle.fill", Color(hex: "10B981"))
                    }
                    NavigationLink {
                        receiptsScreen
                    } label: {
                        menuRow("settings.receipts".loc, "doc.text.fill", Color(hex: "0EA5E9"))
                    }
                    NavigationLink {
                        dataBackupScreen
                    } label: {
                        menuRow("settings.group.dataBackup".loc, "externaldrive.fill", Color(hex: "A855F7"))
                    }
                }

                // About stays inline — it's just a glance, not worth a tap.
                Section("settings.group.about".loc) {
                    summaryRow("settings.products".loc, "\(store.skuCount)")
                    summaryRow("settings.unitsInStock".loc, "\(store.totalItems)")
                    summaryRow("settings.movementsLogged".loc, "\(store.movements.count)")
                }

                Section {
                    Text("settings.tagline".loc)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .center)
                }
                .listRowBackground(Color.clear)
            }
            .navigationTitle("settings.title".loc)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("settings.done".loc) { dismiss() }
                }
            }
            .onAppear {
                regenerateExports()
                backupURL = store.makeBackupFile(receipts: receiptStore.receipts, expenses: expenseStore.expenses, loans: loanStore.loans)
            }
        }
    }

    // MARK: - Sub-screens (pushed from the main menu)

    private var appearanceScreen: some View {
        Form {
            appearanceSection
            languageSection
        }
        .navigationTitle("settings.appearance".loc)
        .navigationBarTitleDisplayMode(.inline)
    }

    private var notificationsScreen: some View {
        Form {
            notificationsSection
        }
        .navigationTitle("settings.notifications".loc)
        .navigationBarTitleDisplayMode(.inline)
        .alert("settings.notifOffTitle".loc, isPresented: $permissionDenied) {
            Button("common.openSettings".loc) {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            }
            Button("settings.notNow".loc, role: .cancel) { }
        } message: {
            Text("settings.notifOffBody".loc)
        }
    }

    private var securityScreen: some View {
        Form {
            securitySection
        }
        .navigationTitle("settings.security".loc)
        .navigationBarTitleDisplayMode(.inline)
    }

    private var reportScreen: some View {
        Form {
            Section {
                DatePicker("report.from".loc, selection: $reportStart, displayedComponents: .date)
                DatePicker("report.to".loc, selection: $reportEnd, displayedComponents: .date)
            } header: {
                Text("report.range".loc)
            } footer: {
                Text("report.rangeHint".loc)
            }

            Section {
                Button {
                    exportReport()
                } label: {
                    HStack {
                        if buildingReport { ProgressView().controlSize(.small) }
                        Label("report.export".loc, systemImage: "square.and.arrow.up")
                    }
                }
                .disabled(buildingReport)
            } footer: {
                Text("report.includes".loc)
            }
        }
        .navigationTitle("report.menuTitle".loc)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $reportShare) { item in
            ShareSheet(items: [item.url])
        }
    }

    private func exportReport() {
        buildingReport = true
        // Normalize range to whole days (start 00:00 → end 23:59).
        let cal = Calendar.current
        let start = cal.startOfDay(for: reportStart)
        let end = cal.date(bySettingHour: 23, minute: 59, second: 59, of: reportEnd) ?? reportEnd

        // Sales (per-transaction) from movements in range.
        // Resolve each movement's unit from its product (by id, then SKU).
        let sales: [FinancialReport.SaleRow] = store.movements
            .filter { $0.reason == .sale && $0.date >= start && $0.date <= end }
            .sorted { $0.date < $1.date }
            .map { m in
                let product = store.items.first { $0.id == m.itemID }
                    ?? store.items.first { $0.sku == m.sku }
                let unit = product?.unit.labelKey.loc ?? ""
                return FinancialReport.SaleRow(
                    date: m.date, name: m.itemName, qty: abs(m.change),
                    unitLabel: unit, unitPrice: m.unitPrice, unitCost: m.unitCost)
            }

        let expenses: [FinancialReport.ExpenseRow] = expenseStore.expenses
            .filter { $0.date >= start && $0.date <= end }
            .sorted { $0.date < $1.date }
            .map {
                FinancialReport.ExpenseRow(
                    date: $0.date, category: $0.category.nameKey.loc,
                    note: $0.note, amount: $0.amount)
            }

        let loans: [FinancialReport.LoanRow] = loanStore.loans
            .filter { $0.createdAt >= start && $0.createdAt <= end }
            .sorted { $0.createdAt < $1.createdAt }
            .map {
                FinancialReport.LoanRow(
                    date: $0.createdAt, person: $0.person,
                    direction: $0.direction.labelKey.loc, amount: $0.amount,
                    due: $0.dueDate, status: $0.status.labelKey.loc)
            }

        // Purchases (stock received / restocked) from movements in range.
        let purchases: [FinancialReport.PurchaseRow] = store.movements
            .filter { $0.reason == .restock && $0.change > 0 && $0.date >= start && $0.date <= end }
            .sorted { $0.date < $1.date }
            .map { m in
                let product = store.items.first { $0.id == m.itemID }
                    ?? store.items.first { $0.sku == m.sku }
                let unit = product?.unit.labelKey.loc ?? ""
                return FinancialReport.PurchaseRow(
                    date: m.date, name: m.itemName, qty: abs(m.change),
                    unitLabel: unit, unitCost: m.unitCost)
            }

        let report = FinancialReport(business: businessName, start: start, end: end,
                                     sales: sales, purchases: purchases,
                                     expenses: expenses, loans: loans)
        if let url = FinancialReportPDF.make(report) {
            reportShare = ShareItem(url: url)
        }
        buildingReport = false
        Haptics.success()
    }

    private var aiScreen: some View {
        Form {
            Section {
                if aiKey.hasKey {
                    HStack {
                        Label("ai.keySaved".loc, systemImage: "checkmark.seal.fill")
                            .foregroundStyle(Color(hex: "10B981"))
                        Spacer()
                    }
                    Button(role: .destructive) {
                        aiKey.delete()
                        apiKeyInput = ""
                    } label: {
                        Text("ai.removeKey".loc)
                    }
                } else {
                    SecureField("ai.keyPlaceholder".loc, text: $apiKeyInput)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Button("ai.saveKey".loc) {
                        aiKey.save(apiKeyInput)
                        apiKeyInput = ""
                    }
                    .disabled(apiKeyInput.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            } header: {
                Text("ai.title".loc)
            } footer: {
                Text("ai.keyFooter".loc)
            }
        }
        .navigationTitle("ai.title".loc)
        .navigationBarTitleDisplayMode(.inline)
    }

    private var receiptsScreen: some View {
        Form {
            receiptsSection
        }
        .navigationTitle("settings.receipts".loc)
        .navigationBarTitleDisplayMode(.inline)
    }

    private var dataBackupScreen: some View {
        Form {
            exportSection
            importSection
            backupSection
            dataSection
        }
        .navigationTitle("settings.group.dataBackup".loc)
        .navigationBarTitleDisplayMode(.inline)
        .fileImporter(isPresented: $showImporter,
                      allowedContentTypes: [.commaSeparatedText, .plainText, .text],
                      allowsMultipleSelection: false) { result in
            handleImport(result)
        }
        .fileImporter(isPresented: $showRestorePicker,
                      allowedContentTypes: [.json],
                      allowsMultipleSelection: false) { result in
            handleRestorePick(result)
        }
        .alert("settings.restoreTitle".loc, isPresented: $showRestoreConfirm, presenting: restoreSummary) { _ in
            Button("settings.replaceAll".loc, role: .destructive) { performRestore() }
            Button("common.cancel".loc, role: .cancel) { pendingRestore = nil }
        } message: { summary in
            Text(restoreConfirmMessage(summary))
        }
        .confirmationDialog("Clear all activity history?",
                            isPresented: $showClearConfirm, titleVisibility: .visible) {
            Button("settings.clearHistory".loc, role: .destructive) {
                store.clearHistory()
                regenerateExports()
                Haptics.success()
            }
            Button("common.cancel".loc, role: .cancel) { }
        } message: {
            Text("settings.clearHistoryBody".loc)
        }
    }

    private func menuRow(_ title: String, _ icon: String, _ tint: Color) -> some View {
        Label {
            Text(title)
        } icon: {
            Image(systemName: icon)
                .font(.body.weight(.semibold))
                .foregroundStyle(.white)
                .frame(width: 29, height: 29)
                .background(tint, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
        }
    }

    private var appearanceSection: some View {
        @Bindable var themeManager = themeManager
        return Section {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(AppTheme.allCases) { t in
                        themeSwatch(t)
                    }
                }
                .padding(.vertical, 4)
            }

            Picker(selection: $themeManager.mode) {
                ForEach(AppearanceMode.allCases) { m in
                    Label(m.labelKey.loc, systemImage: m.icon).tag(m)
                }
            } label: {
                Label("settings.mode".loc, systemImage: "circle.lefthalf.filled")
            }
        } header: {
            Text("settings.appearance".loc)
        }
    }

    private var languageSection: some View {
        @Bindable var loc = loc
        return Section {
            Picker(selection: $loc.language) {
                ForEach(AppLanguage.allCases) { lang in
                    Text("\(lang.flag)  \(lang.nativeName)").tag(lang)
                }
            } label: {
                Label("settings.language".loc, systemImage: "globe")
            }
        } header: {
            Text("settings.language".loc)
        } footer: {
            Text("settings.languageFooter".loc)
        }
    }

    private var notificationsSection: some View {
        Section {
            Toggle(isOn: $alertsEnabled) {
                Label("settings.lowStockAlerts".loc, systemImage: "bell.badge.fill")
            }
            .onChange(of: alertsEnabled) { _, isOn in
                if isOn { requestNotificationAccess() }
            }
        } header: {
            Text("settings.notifications".loc)
        } footer: {
            Text("settings.notificationsFooter".loc)
        }
    }

    private var securitySection: some View {
        Section {
            Toggle(isOn: $appLockEnabled) {
                Label("settings.requireFaceID".loc, systemImage: "faceid")
            }
        } header: {
            Text("settings.security".loc)
        } footer: {
            Text("settings.securityFooter".loc)
        }
    }

    private var receiptsSection: some View {
        Section {
            TextField("settings.businessName".loc, text: $businessName)
        } header: {
            Text("settings.receipts".loc)
        } footer: {
            Text("settings.receiptsFooter".loc)
        }
    }

    private var exportSection: some View {
        Section {
            if let url = productsURL {
                ShareLink(item: url) {
                    Label("settings.exportProducts".loc, systemImage: "square.and.arrow.up")
                }
            }
            if let url = activityURL {
                ShareLink(item: url) {
                    Label("settings.exportActivity".loc, systemImage: "square.and.arrow.up")
                }
            }
        } header: {
            Text("settings.export".loc)
        } footer: {
            Text("settings.exportFooter".loc)
        }
    }

    private var importSection: some View {
        Section {
            Button {
                showImporter = true
            } label: {
                Label("settings.importProducts".loc, systemImage: "square.and.arrow.down")
            }
            if let importResult {
                Text(importResult)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        } header: {
            Text("settings.import".loc)
        } footer: {
            Text("settings.importFooter".loc)
        }
    }

    private var backupSection: some View {
        Section {
            if let url = backupURL {
                ShareLink(item: url) {
                    Label("settings.backupEverything".loc, systemImage: "arrow.up.doc.fill")
                }
            } else {
                Label("settings.preparingBackup".loc, systemImage: "arrow.up.doc")
                    .foregroundStyle(.secondary)
            }

            Button {
                showRestorePicker = true
            } label: {
                Label("settings.restore".loc, systemImage: "arrow.down.doc.fill")
            }

            if let restoreMessage {
                Text(restoreMessage)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        } header: {
            Text("settings.backup".loc)
        } footer: {
            Text("settings.backupFooter".loc)
        }
    }

    private var dataSection: some View {
        Section {
            HStack {
                Text("settings.currency".loc)
                Spacer()
                Text(loc.currencyLabel).foregroundStyle(.secondary)
            }
            Button(role: .destructive) {
                showClearConfirm = true
            } label: {
                Label("settings.clearHistory".loc, systemImage: "trash")
            }
        } header: {
            Text("settings.data".loc)
        }
    }

    private func requestNotificationAccess() {
        Task {
            let granted = await NotificationManager.requestAuthorization()
            if !granted {
                await MainActor.run {
                    alertsEnabled = false
                    permissionDenied = true
                }
            }
        }
    }

    private func summaryRow(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(value).foregroundStyle(.secondary)
        }
    }

    private func regenerateExports() {
        productsURL = CSVManager.writeTemp(CSVManager.productsCSV(store.items),
                                           name: "products.csv")
        activityURL = CSVManager.writeTemp(CSVManager.activityCSV(store.movements),
                                           name: "activity.csv")
    }

    private func handleImport(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            let needsScope = url.startAccessingSecurityScopedResource()
            defer { if needsScope { url.stopAccessingSecurityScopedResource() } }
            guard let text = try? String(contentsOf: url, encoding: .utf8) else {
                importResult = "Could not read that file."
                return
            }
            let rows = CSVManager.parseProducts(text)
            guard !rows.isEmpty else {
                importResult = "No valid product rows found."
                return
            }
            let counts = store.applyImport(rows)
            importResult = "Imported: \(counts.added) added, \(counts.updated) updated."
            regenerateExports()
            Haptics.success()
        case .failure(let error):
            importResult = "Import failed: \(error.localizedDescription)"
        }
    }

    // MARK: Restore flow

    /// Step 1: user picked a file — inspect it and show a confirm dialog.
    private func handleRestorePick(_ result: Result<[URL], Error>) {
        restoreMessage = nil
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            guard let summary = store.inspectBackup(at: url) else {
                restoreMessage = "That file isn't a valid inventory backup."
                return
            }
            pendingRestore = url
            restoreSummary = summary
            showRestoreConfirm = true
        case .failure(let error):
            restoreMessage = "Couldn't open that file: \(error.localizedDescription)"
        }
    }

    /// Step 2: user confirmed — replace all data.
    private func performRestore() {
        guard let url = pendingRestore else { return }
        if let result = store.restore(from: url) {
            receiptStore.replaceAll(result.receipts)    // bring receipts back
            expenseStore.replaceAll(result.expenses)    // bring expenses back
            loanStore.replaceAll(result.loans)          // bring loans back
            regenerateExports()
            backupURL = store.makeBackupFile(receipts: receiptStore.receipts, expenses: expenseStore.expenses, loans: loanStore.loans)
            restoreMessage = "Restored successfully."
            Haptics.success()
        } else {
            restoreMessage = "Restore failed — the file may be damaged."
        }
        pendingRestore = nil
    }

    private func restoreConfirmMessage(_ s: InventoryStore.BackupSummary) -> String {
        let df = DateFormatter()
        df.dateStyle = .medium; df.timeStyle = .short
        return "This backup from \(df.string(from: s.createdAt)) has \(s.items) products, "
             + "\(s.movements) movements, \(s.photos) photos, \(s.receipts) receipts, "
             + "\(s.expenses) expenses, and \(s.loans) loans. It will replace everything currently in the app."
    }
    // MARK: Theme swatch

    @ViewBuilder
    private func themeSwatch(_ t: AppTheme) -> some View {
        let selected = themeManager.theme == t
        Button {
            themeManager.select(t)
        } label: {
            VStack(spacing: 6) {
                ZStack {
                    Circle()
                        .fill(t.gradient)
                        .frame(width: 44, height: 44)
                    if selected {
                        Image(systemName: "checkmark")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(.white)
                    }
                }
                .overlay(
                    Circle().strokeBorder(selected ? Color.primary : Color.clear, lineWidth: 2)
                )
                Text(t.nameKey.loc)
                    .font(.caption2)
                    .foregroundStyle(selected ? .primary : .secondary)
            }
            .frame(width: 64)
        }
        .buttonStyle(.plain)
    }
}

#Preview {
    SettingsView()
        .environment(InventoryStore())
        .environment(ThemeManager())
        .environment(LocalizationManager())
        .environment(ReceiptStore())
        .environment(ExpenseStore())
        .environment(LoanStore())
        .environment(AIKeyStore())
}
