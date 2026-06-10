//
//  AddEditItemView.swift
//  inventory app
//

import SwiftUI
import PhotosUI

struct AddEditItemView: View {
    @Environment(InventoryStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    /// Pass an existing item to edit; nil means "create new".
    var editing: InventoryItem? = nil
    /// Pre-fill the SKU when creating from a scan.
    var presetSKU: String = ""

    @State private var name = ""
    @State private var sku = ""
    @State private var autoSKU = true   // true while the SKU is app-generated (not user-typed)
    @State private var category: ItemCategory = .vegetables
    @State private var unit: SellUnit = .caisse
    @State private var quantity = 0.0
    @State private var cost = 0.0
    @State private var price = 0.0
    @State private var threshold = 5.0
    @State private var notes = ""
    @State private var supplierName = ""
    @State private var supplierContact = ""

    // Photo
    @State private var pickerItem: PhotosPickerItem?
    @State private var image: UIImage?
    @State private var photoChanged = false

    // Duplicate-SKU guard
    @State private var showDuplicateAlert = false

    private var isValid: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty
    }

    private let columns = [GridItem(.adaptive(minimum: 100), spacing: 8)]

    var body: some View {
        NavigationStack {
            Form {
                photoSection

                Section("add.detailsSection".loc) {
                    TextField("add.productName".loc, text: $name)

                    HStack {
                        TextField("add.skuCode".loc, text: Binding(
                            get: { sku },
                            set: { sku = $0; autoSKU = false }   // typing = manual override
                        ))
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()

                        if editing == nil {
                            Button {
                                sku = store.nextSKU(for: category)
                                autoSKU = true
                                Haptics.tap()
                            } label: {
                                Image(systemName: "arrow.triangle.2.circlepath")
                                    .foregroundStyle(Theme.accent)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("add.genNewSKU".loc)
                        }
                    }

                    if store.skuExists(sku, excluding: editing?.id) {
                        Label("add.skuInUse".loc,
                              systemImage: "exclamationmark.triangle.fill")
                            .font(.caption)
                            .foregroundStyle(Color(hex: "F59E0B"))
                    } else if editing == nil && autoSKU {
                        Text("add.skuAuto".loc)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Section("add.categorySection".loc) {
                    LazyVGrid(columns: columns, spacing: 8) {
                        ForEach(ItemCategory.allCases) { cat in
                            categoryTile(cat)
                        }
                    }
                    .padding(.vertical, 4)
                }

                Section("addedit.stockPricing".loc) {
                    // How this product is sold — boxes, kg, sacks, or pieces.
                    // Segmented so the choice is visible up front.
                    Picker("addedit.soldBy".loc, selection: $unit) {
                        ForEach(SellUnit.allCases) { u in
                            Text(u.labelKey.loc).tag(u)
                        }
                    }
                    .pickerStyle(.segmented)

                    // Quantity — typed manually (no more tapping +/- 400 times).
                    HStack {
                        Text("addedit.quantity".loc)
                        Spacer()
                        TextField("0", value: $quantity, format: .number)
                            .keyboardType(unit == .kg ? .decimalPad : .numberPad)
                            .multilineTextAlignment(.trailing)
                            .frame(maxWidth: 100)
                        Text(unit.labelKey.loc).foregroundStyle(.secondary)
                    }
                    HStack {
                        Text("addedit.costPer".loc + " " + unit.labelKey.loc)
                        Spacer()
                        TextField("0.00", value: $cost, format: .number)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .frame(maxWidth: 120)
                        Text(Loc.currency).foregroundStyle(.secondary)
                    }
                    HStack {
                        Text("addedit.pricePer".loc + " " + unit.labelKey.loc)
                        Spacer()
                        TextField("0.00", value: $price, format: .number)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .frame(maxWidth: 120)
                        Text(Loc.currency).foregroundStyle(.secondary)
                    }
                    if price > 0 {
                        HStack {
                            Text("addedit.margin".loc)
                            Spacer()
                            Text("\((price - cost).asCurrency)  (\(Int(((price - cost) / price) * 100))%)")
                                .foregroundStyle(price - cost >= 0 ? Color(hex: "10B981") : Color(hex: "EF4444"))
                                .fontWeight(.semibold)
                        }
                    }
                    // Low-stock alert — also typed manually.
                    HStack {
                        Text("addedit.lowStockAt".loc)
                        Spacer()
                        TextField("0", value: $threshold, format: .number)
                            .keyboardType(unit == .kg ? .decimalPad : .numberPad)
                            .multilineTextAlignment(.trailing)
                            .frame(maxWidth: 100)
                        Text(unit.labelKey.loc).foregroundStyle(.secondary)
                    }
                }

                Section {
                    TextField("add.supplierName".loc, text: $supplierName)
                    TextField("add.supplierContact".loc, text: $supplierContact)
                        .keyboardType(.phonePad)
                } header: {
                    Text("add.supplierSection".loc)
                } footer: {
                    Text("add.supplierFooter".loc)
                }

                Section("add.notesSection".loc) {
                    TextField("add.optionalNotes".loc, text: $notes, axis: .vertical)
                        .lineLimit(2...5)
                }
            }
            .navigationTitle(editing == nil ? "New Product" : "Edit Product")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("common.cancel".loc) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("common.save".loc) { attemptSave() }
                        .fontWeight(.semibold)
                        .disabled(!isValid)
                }
            }
            .onAppear(perform: prefill)
            .onChange(of: pickerItem) { _, newValue in
                guard let newValue else { return }
                Task {
                    if let data = try? await newValue.loadTransferable(type: Data.self),
                       let ui = UIImage(data: data) {
                        await MainActor.run {
                            image = ui
                            photoChanged = true
                        }
                    }
                }
            }
            .alert("add.dupTitle".loc, isPresented: $showDuplicateAlert) {
                Button("add.saveAnyway".loc) { commitSave() }
                Button("common.cancel".loc, role: .cancel) { }
            } message: {
                Text(String(format: "add.dupBody".loc, sku))
            }
        }
    }

    // MARK: Photo section

    private var photoSection: some View {
        Section {
            VStack(spacing: 12) {
                photoThumb
                HStack(spacing: 12) {
                    PhotosPicker(selection: $pickerItem, matching: .images, photoLibrary: .shared()) {
                        Label(image == nil ? "Add Photo" : "Change Photo", systemImage: "photo")
                            .font(.subheadline.weight(.semibold))
                    }
                    if image != nil {
                        Button(role: .destructive) {
                            image = nil
                            pickerItem = nil
                            photoChanged = true
                            Haptics.tap()
                        } label: {
                            Label("add.remove".loc, systemImage: "trash")
                                .font(.subheadline.weight(.semibold))
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
        }
    }

    private var photoThumb: some View {
        Group {
            if let image {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                ZStack {
                    Rectangle().fill(category.color.opacity(0.12))
                    Image(systemName: category.icon)
                        .font(.system(size: 40))
                        .foregroundStyle(category.color)
                }
            }
        }
        .frame(width: 120, height: 120)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(.quaternary, lineWidth: 1)
        )
    }

    private func categoryTile(_ cat: ItemCategory) -> some View {
        let selected = category == cat
        return Button {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) { category = cat }
            // Keep the auto SKU in sync with the chosen category (new items only,
            // and only while the user hasn't typed their own code).
            if editing == nil && autoSKU { sku = store.nextSKU(for: cat) }
            Haptics.tap()
        } label: {
            VStack(spacing: 6) {
                Image(systemName: cat.icon).font(.headline)
                Text(cat.rawValue).font(.caption2.weight(.semibold))
                    .lineLimit(1).minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .foregroundStyle(selected ? .white : cat.color)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(selected ? AnyShapeStyle(cat.color) : AnyShapeStyle(cat.color.opacity(0.12)))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(cat.color.opacity(selected ? 0 : 0.25), lineWidth: 1)
            )
            .scaleEffect(selected ? 1.03 : 1)
        }
        .buttonStyle(.plain)
    }

    private func prefill() {
        guard let e = editing else {
            if !presetSKU.isEmpty {
                sku = presetSKU            // came from a scan — keep the scanned code
                autoSKU = false
            } else {
                sku = store.nextSKU(for: category)   // auto-fill for a fresh product
                autoSKU = true
            }
            return
        }
        name = e.name; sku = e.sku; category = e.category; unit = e.unit
        autoSKU = false                    // editing: never auto-touch an existing SKU
        quantity = e.quantity; cost = e.cost; price = e.price
        threshold = e.lowStockThreshold; notes = e.notes
        supplierName = e.supplierName; supplierContact = e.supplierContact
        if e.hasPhoto { image = PhotoStore.image(for: e.id, version: e.photoVersion) }
    }

    /// Warn first if the typed SKU collides with another product.
    private func attemptSave() {
        if !sku.trimmingCharacters(in: .whitespaces).isEmpty,
           store.skuExists(sku, excluding: editing?.id) {
            showDuplicateAlert = true
        } else {
            commitSave()
        }
    }

    private func commitSave() {
        if var e = editing {
            e.name = name; e.sku = sku; e.category = category; e.unit = unit
            e.quantity = quantity; e.cost = cost; e.price = price
            e.lowStockThreshold = threshold; e.notes = notes
            e.supplierName = supplierName; e.supplierContact = supplierContact

            if photoChanged {
                if let image {
                    PhotoStore.save(image, for: e.id)
                    e.hasPhoto = true
                } else {
                    PhotoStore.delete(for: e.id)
                    e.hasPhoto = false
                }
                e.photoVersion += 1     // force views/cache to refresh
            }
            store.update(e)
        } else {
            var new = InventoryItem(
                name: name.trimmingCharacters(in: .whitespaces),
                sku: sku.isEmpty ? store.nextSKU(for: category) : sku,
                category: category, unit: unit, quantity: quantity, cost: cost, price: price,
                lowStockThreshold: threshold, notes: notes,
                supplierName: supplierName, supplierContact: supplierContact
            )
            if let image {
                PhotoStore.save(image, for: new.id)
                new.hasPhoto = true
                new.photoVersion = 1
            }
            store.add(new)
        }
        Haptics.success()
        dismiss()
    }
}

#Preview {
    AddEditItemView().environment(InventoryStore())
}
