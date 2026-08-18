import SwiftUI

/// This screen records what the user checked and when. It does not interpret the law
/// and it says so, in the same words, every time.
struct RegulationsView: View {
    @EnvironmentObject private var store: AppStore

    @State private var editing: Regulation?
    @State private var showEditor = false

    static let boundary = "Fishing rules differ by water, by season and by species, and they change. This app stores what you checked and when. It does not tell you what is legal."

    var body: some View {
        DetailScaffold(title: "Rules", subtitle: "What you checked, and when") {
            WaveCard(accent: Palette.sun) {
                Text(RegulationsView.boundary)
                    .font(Typo.body)
                    .foregroundStyle(Palette.anchor)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if store.data.regulations.isEmpty {
                EmptyStateCard(title: "Nothing Recorded",
                               message: "Record your licence, the open and closed season, and the size and bag limits you checked yourself — with the date you checked and the source you used.",
                               primaryTitle: "Add an Entry",
                               primaryAction: { showEditor = true })
            } else {
                ForEach(store.data.regulations) { rule in
                    Button {
                        editing = rule
                    } label: {
                        WaveCard(accent: rule.expired ? Palette.coral : (rule.expiresSoon ? Palette.sun : nil)) {
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Text(rule.water)
                                        .font(Typo.cardTitle)
                                        .foregroundStyle(Palette.anchor)
                                    Spacer()
                                    if rule.expired {
                                        TagPill(text: "Expired", color: Palette.coral)
                                    } else if rule.expiresSoon {
                                        TagPill(text: "Expiring", color: Palette.sun)
                                    }
                                }
                                if rule.licenceRequired {
                                    KeyValueRow(key: "Licence",
                                                value: rule.licenceNumber.trimmed.isEmpty ? "Required" : rule.licenceNumber)
                                }
                                if let until = rule.validUntil {
                                    KeyValueRow(key: "Valid until", value: Fmt.dayMonth(until), monospaced: true)
                                }
                                if !rule.sizeLimits.trimmed.isEmpty {
                                    KeyValueRow(key: "Size limits", value: rule.sizeLimits)
                                }
                                if !rule.bagLimits.trimmed.isEmpty {
                                    KeyValueRow(key: "Bag limits", value: rule.bagLimits)
                                }
                                KeyValueRow(key: "You confirmed this on", value: Fmt.dayMonth(rule.confirmedOn))
                                if !rule.source.trimmed.isEmpty {
                                    KeyValueRow(key: "Source", value: rule.source)
                                }
                            }
                        }
                    }
                    .buttonStyle(PressableCardStyle())
                }

                PrimaryButton(title: "Add an Entry") { showEditor = true }
                    .padding(.top, 6)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $showEditor) {
            RegulationEditorView(existing: nil)
        }
        .sheet(item: $editing) { rule in
            RegulationEditorView(existing: rule)
        }
    }
}

struct RegulationEditorView: View {
    let existing: Regulation?

    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss

    @State private var rule: Regulation
    @State private var confirmDelete = false

    init(existing: Regulation?) {
        self.existing = existing
        _rule = State(initialValue: existing ?? Regulation(water: ""))
    }

    private var canSave: Bool { !rule.water.trimmed.isEmpty }

    var body: some View {
        SheetScaffold(title: existing == nil ? "New Entry" : "Edit Entry",
                      canSave: canSave,
                      blockedReason: "Name the water this applies to.",
                      onCancel: { dismiss() },
                      onSave: save) {
            WaveCard(accent: Palette.sun) {
                Text(RegulationsView.boundary)
                    .font(Typo.caption)
                    .foregroundStyle(Palette.anchor.opacity(0.8))
                    .fixedSize(horizontal: false, vertical: true)
            }

            FormSection(title: "Water") {
                TideTextField(title: "Water", text: $rule.water,
                              placeholder: "Which lake, river or coast", required: true)
                if !store.activeSpots.isEmpty {
                    MultiChips(title: "Spots this covers",
                               options: store.activeSpots,
                               label: { $0.name },
                               selection: Binding(
                                get: { Set(store.activeSpots.filter { rule.spotIDs.contains($0.id) }) },
                                set: { rule.spotIDs = Set($0.map { $0.id }) }
                               ))
                }
            }

            FormSection(title: "Licence") {
                TideToggleRow(title: "Licence required", isOn: $rule.licenceRequired)
                if rule.licenceRequired {
                    TideTextField(title: "Licence number", text: $rule.licenceNumber,
                                  placeholder: "As printed on it")
                    OptionalDateRow(title: "Valid until", date: $rule.validUntil)
                }
            }

            FormSection(title: "Season") {
                OptionalDateRow(title: "Season opens", date: $rule.seasonOpen)
                OptionalDateRow(title: "Closed season starts", date: $rule.closedSeasonStart)
                OptionalDateRow(title: "Closed season ends", date: $rule.closedSeasonEnd)
            }

            FormSection(title: "Limits") {
                TideTextEditor(title: "Size limits", text: $rule.sizeLimits, minHeight: 70)
                TideTextEditor(title: "Bag limits", text: $rule.bagLimits, minHeight: 70)
            }

            FormSection(title: "Your check",
                        note: "The date and the source matter more than the rule itself — they are what let you tell whether this is still current.") {
                TideDateRow(title: "Confirmed on", date: $rule.confirmedOn)
                TideTextField(title: "Source", text: $rule.source,
                              placeholder: "Where you checked it")
                TideTextEditor(title: "Notes", text: $rule.notes, minHeight: 70)
            }

            if existing != nil {
                SecondaryButton(title: "Delete Entry", tint: Palette.coral) { confirmDelete = true }
            }
        }
        .alert("Delete this entry?", isPresented: $confirmDelete) {
            Button("Cancel", role: .cancel) { }
            Button("Delete", role: .destructive) {
                store.deleteRegulation(rule.id)
                dismiss()
            }
        }
    }

    private func save() {
        guard canSave else { return }
        var result = rule
        result.water = result.water.trimmed
        store.upsert(regulation: result)
        Haptics.success()
        dismiss()
    }
}
