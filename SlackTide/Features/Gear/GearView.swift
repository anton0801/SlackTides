import SwiftUI

struct GearView: View {
    @EnvironmentObject private var store: AppStore

    @State private var showItemEditor = false
    @State private var showKitEditor = false

    var body: some View {
        NavigationStack {
            ScreenScaffold(title: "Gear",
                           subtitle: "\(store.data.gear.count) \(store.data.gear.count == 1 ? "item" : "items") · \(store.data.kits.count) \(store.data.kits.count == 1 ? "kit" : "kits")") {
                if store.data.gear.isEmpty && store.data.kits.isEmpty {
                    EmptyStateCard(
                        title: "Nothing Logged",
                        message: "Put your rods, reels, lines and lures in once. After that the app can check a packed kit against the wind and the water temperature for the day you are going.",
                        primaryTitle: "Add an Item",
                        primaryAction: { showItemEditor = true }
                    )
                } else {
                    refillCard
                    categoriesCard
                    kitsCard

                    PrimaryButton(title: "Add an Item") { showItemEditor = true }
                    SecondaryButton(title: "Build a Kit") { showKitEditor = true }
                }
            }
            .appRoutes()
            .toolbar(.hidden, for: .navigationBar)
        }
        .sheet(isPresented: $showItemEditor) {
            GearEditorView(existing: nil)
        }
        .sheet(isPresented: $showKitEditor) {
            KitEditorView(existing: nil)
        }
    }

    @ViewBuilder
    private var refillCard: some View {
        let low = store.consumablesNeedingRefill
        if !low.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader("Running Low", trailing: "\(low.count)")
                WaveCard(accent: Palette.coral) {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(low) { item in
                            KeyValueRow(key: item.name,
                                        value: "\(item.remaining ?? 0) left",
                                        valueColor: Palette.coral,
                                        monospaced: true)
                        }
                    }
                }
            }
        }
    }

    private var categoriesCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader("Categories")
            ForEach(GearCategory.allCases) { category in
                let items = store.gear(in: category)
                RouteCard(route: .gearCategory(category)) {
                    HStack(spacing: 14) {
                        Image(systemName: category.icon)
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(Palette.teal)
                            .frame(width: 34)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(category.title)
                                .font(Typo.bodyBold)
                                .foregroundStyle(Palette.anchor)
                            Text(items.isEmpty ? "Nothing yet" : "\(items.count) \(items.count == 1 ? "item" : "items")")
                                .font(Typo.caption)
                                .foregroundStyle(Palette.anchor.opacity(0.6))
                        }
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(Palette.anchor.opacity(0.35))
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var kitsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader("Kits", trailing: "applied to a trip in one go")
            if store.data.kits.isEmpty {
                WaveCard {
                    Text("A kit is a set you build once — shore spinning, winter, boat — and drop onto a trip with a single tap.")
                        .font(Typo.body)
                        .foregroundStyle(Palette.anchor.opacity(0.75))
                        .fixedSize(horizontal: false, vertical: true)
                }
            } else {
                ForEach(store.data.kits) { kit in
                    RouteCard(route: .kit(kit.id)) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(kit.name)
                                .font(Typo.bodyBold)
                                .foregroundStyle(Palette.anchor)
                            Text("\(kit.itemIDs.count) items · \(kit.style.title) · \(kit.water.title)")
                                .font(Typo.caption)
                                .foregroundStyle(Palette.anchor.opacity(0.6))
                        }
                    }
                }
            }
        }
    }
}

// MARK: - One category

struct GearCategoryView: View {
    let category: GearCategory

    @EnvironmentObject private var store: AppStore
    @State private var editing: GearItem?
    @State private var showEditor = false

    var body: some View {
        let items = store.gear(in: category)

        DetailScaffold(title: category.title,
                       subtitle: "\(items.count) \(items.count == 1 ? "item" : "items")") {
            if items.isEmpty {
                EmptyStateCard(title: "Nothing Here Yet",
                               message: "Add the first \(category.title.lowercased()) item and it becomes available to every trip.",
                               primaryTitle: "Add an Item",
                               primaryAction: { showEditor = true })
            } else {
                ForEach(items) { item in
                    Button {
                        editing = item
                    } label: {
                        WaveCard(accent: item.needsRefill ? Palette.coral : nil) {
                            VStack(alignment: .leading, spacing: 8) {
                                HStack(alignment: .top) {
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(item.name)
                                            .font(Typo.bodyBold)
                                            .foregroundStyle(Palette.anchor)
                                        Text([item.forWater.title,
                                              item.weightGrams.map { "\(Fmt.one($0)) g" },
                                              item.storedAt.trimmed.isEmpty ? nil : item.storedAt]
                                            .compactMap { $0 }
                                            .joined(separator: " · "))
                                            .font(Typo.caption)
                                            .foregroundStyle(Palette.anchor.opacity(0.62))
                                    }
                                    Spacer()
                                    TagPill(text: item.condition.title, color: item.condition.color)
                                }
                                if item.isConsumable {
                                    HStack {
                                        Text("\(item.remaining ?? 0) left")
                                            .font(Typo.numeric(13, weight: .bold))
                                            .foregroundStyle(item.needsRefill ? Palette.coral : Palette.anchor)
                                        Spacer()
                                        if let refill = item.refillAt {
                                            Text("reorder at \(refill)")
                                                .font(Typo.caption)
                                                .foregroundStyle(Palette.anchor.opacity(0.55))
                                        }
                                    }
                                }
                                if !item.forSpecies.isEmpty {
                                    Text(item.forSpecies.joined(separator: ", "))
                                        .font(Typo.caption)
                                        .foregroundStyle(Palette.teal)
                                }
                            }
                        }
                    }
                    .buttonStyle(PressableCardStyle())
                }

                PrimaryButton(title: "Add an Item") { showEditor = true }
                    .padding(.top, 6)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $showEditor) {
            GearEditorView(existing: nil, presetCategory: category)
        }
        .sheet(item: $editing) { item in
            GearEditorView(existing: item)
        }
    }
}

// MARK: - Item editor

struct GearEditorView: View {
    let existing: GearItem?
    var presetCategory: GearCategory?

    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss

    @State private var item: GearItem
    @State private var confirmDelete = false

    init(existing: GearItem?, presetCategory: GearCategory? = nil) {
        self.existing = existing
        self.presetCategory = presetCategory
        _item = State(initialValue: existing
                      ?? GearItem(name: "", category: presetCategory ?? .rods))
    }

    private var canSave: Bool { !item.name.trimmed.isEmpty }

    var body: some View {
        SheetScaffold(title: existing == nil ? "New Item" : "Edit Item",
                      canSave: canSave,
                      blockedReason: "An item needs a name.",
                      onCancel: { dismiss() },
                      onSave: save) {
            FormSection(title: "What it is") {
                TideTextField(title: "Item name", text: $item.name,
                              placeholder: "Make and model", required: true)
                EnumChips(title: "Category", options: GearCategory.allCases,
                          label: { $0.title }, selection: $item.category)
                EnumChips(title: "Condition", options: GearCondition.allCases,
                          label: { $0.title }, selection: $item.condition)
            }

            FormSection(title: "What it is for",
                        note: "Used by the check that runs before a trip: the app compares this against the wind and the water temperature for that day.") {
                EnumChips(title: "Water", options: WaterType.allCases,
                          label: { $0.title }, selection: $item.forWater)
                TokenListField(title: "Species",
                               suggestions: store.profile.targetSpecies + Catalog.species(for: item.forWater),
                               values: $item.forSpecies)
                if item.category == .lures {
                    TideNumberField(title: "Weight", value: $item.weightGrams, unit: "g")
                    EnumChips(title: "Water temperature it suits",
                              options: SeasonHint.allCases,
                              label: { $0.title }, selection: $item.seasonHint)
                }
            }

            FormSection(title: "Where and how many") {
                TideIntStepper(title: "Quantity", value: $item.quantity, range: 0...999)
                TideTextField(title: "Where it is stored", text: $item.storedAt,
                              placeholder: "Bag, box, garage")
                OptionalDateRow(title: "Last used", date: $item.lastUsed)
                TideTextField(title: "Replace when", text: $item.replaceWhen,
                              placeholder: "What makes it due for replacing")
            }

            FormSection(title: "Consumable",
                        note: "Hooks, traces, bait — things that run out. The app reminds you on Home when one drops to the level you set.") {
                TideToggleRow(title: "This runs out", isOn: $item.isConsumable)
                if item.isConsumable {
                    TideIntStepper(title: "Remaining",
                                   value: Binding(get: { item.remaining ?? 0 },
                                                  set: { item.remaining = $0 }),
                                   range: 0...9999)
                    TideIntStepper(title: "Reorder at",
                                   value: Binding(get: { item.refillAt ?? 0 },
                                                  set: { item.refillAt = $0 }),
                                   range: 0...9999)
                }
            }

            FormSection(title: "Notes") {
                TideTextEditor(title: "Notes", text: $item.notes, minHeight: 70)
            }

            if existing != nil {
                SecondaryButton(title: "Delete Item", tint: Palette.coral) { confirmDelete = true }
            }
        }
        .alert("Delete this item?", isPresented: $confirmDelete) {
            Button("Cancel", role: .cancel) { }
            Button("Delete", role: .destructive) {
                store.deleteGear(item.id)
                dismiss()
            }
        } message: {
            Text("It is removed from every kit and trip it is in.")
        }
    }

    private func save() {
        guard canSave else { return }
        var result = item
        result.name = result.name.trimmed
        if !result.isConsumable {
            result.remaining = nil
            result.refillAt = nil
        }
        store.upsert(gear: result)
        Haptics.success()
        dismiss()
    }
}

// MARK: - Kits

struct KitEditorView: View {
    let existing: Kit?

    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss

    @State private var kit: Kit
    @State private var confirmDelete = false

    init(existing: Kit?) {
        self.existing = existing
        _kit = State(initialValue: existing ?? Kit(name: ""))
    }

    private var canSave: Bool { !kit.name.trimmed.isEmpty }

    var body: some View {
        SheetScaffold(title: existing == nil ? "New Kit" : "Edit Kit",
                      canSave: canSave,
                      blockedReason: "A kit needs a name.",
                      onCancel: { dismiss() },
                      onSave: save) {
            FormSection(title: "The kit") {
                TideTextField(title: "Kit name", text: $kit.name,
                              placeholder: "Shore spinning, winter", required: true)
                EnumChips(title: "Style", options: FishingStyle.allCases,
                          label: { $0.title }, selection: $kit.style)
                EnumChips(title: "Water", options: WaterType.allCases,
                          label: { $0.title }, selection: $kit.water)
            }

            FormSection(title: "What goes in it") {
                if store.data.gear.isEmpty {
                    Text("No gear saved yet. Add some items first.")
                        .font(Typo.caption)
                        .foregroundStyle(Palette.coral)
                } else {
                    ForEach(GearCategory.allCases) { category in
                        let items = store.gear(in: category)
                        if !items.isEmpty {
                            VStack(alignment: .leading, spacing: 8) {
                                FieldLabel(text: category.title)
                                FlowLayout(spacing: 8, lineSpacing: 8) {
                                    ForEach(items) { item in
                                        Chip(title: item.name, isActive: kit.itemIDs.contains(item.id)) {
                                            if kit.itemIDs.contains(item.id) {
                                                kit.itemIDs.remove(item.id)
                                            } else {
                                                kit.itemIDs.insert(item.id)
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            FormSection(title: "Notes") {
                TideTextEditor(title: "Notes", text: $kit.notes, minHeight: 70)
            }

            if existing != nil {
                SecondaryButton(title: "Delete Kit", tint: Palette.coral) { confirmDelete = true }
            }
        }
        .alert("Delete this kit?", isPresented: $confirmDelete) {
            Button("Cancel", role: .cancel) { }
            Button("Delete", role: .destructive) {
                store.deleteKit(kit.id)
                dismiss()
            }
        } message: {
            Text("The items in it are kept. Only the set is removed.")
        }
    }

    private func save() {
        guard canSave else { return }
        var result = kit
        result.name = result.name.trimmed
        store.upsert(kit: result)
        Haptics.success()
        dismiss()
    }
}

struct KitDetailView: View {
    let kitID: UUID

    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @State private var showEditor = false

    private var kit: Kit? { store.data.kits.first { $0.id == kitID } }

    var body: some View {
        Group {
            if let kit {
                let items = kit.itemIDs.compactMap { store.gearItem($0) }
                DetailScaffold(title: kit.name,
                               subtitle: "\(items.count) items · \(kit.style.title) · \(kit.water.title)") {
                    if items.isEmpty {
                        EmptyStateCard(title: "Empty Kit",
                                       message: "Nothing in it yet. Open the editor and pick what belongs in this set.",
                                       primaryTitle: "Edit the Kit",
                                       primaryAction: { showEditor = true })
                    } else {
                        ForEach(GearCategory.allCases) { category in
                            let inCategory = items.filter { $0.category == category }
                            if !inCategory.isEmpty {
                                VStack(alignment: .leading, spacing: 10) {
                                    SectionHeader(category.title)
                                    WaveCard {
                                        VStack(alignment: .leading, spacing: 8) {
                                            ForEach(inCategory) { item in
                                                KeyValueRow(key: item.name,
                                                            value: [item.weightGrams.map { "\(Fmt.one($0)) g" },
                                                                    item.condition.title]
                                                                .compactMap { $0 }
                                                                .joined(separator: " · "))
                                            }
                                        }
                                    }
                                }
                            }
                        }
                        if !kit.notes.trimmed.isEmpty {
                            WaveCard {
                                Text(kit.notes)
                                    .font(Typo.body)
                                    .foregroundStyle(Palette.anchor.opacity(0.8))
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        SecondaryButton(title: "Edit the Kit") { showEditor = true }
                    }
                }
            } else {
                DetailScaffold(title: "Kit") {
                    ErrorCard(title: "Gone", message: "This kit is no longer here.", retryTitle: "Back") {
                        dismiss()
                    }
                }
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $showEditor) {
            if let kit { KitEditorView(existing: kit) }
        }
    }
}
