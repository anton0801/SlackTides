import SwiftUI

// MARK: - Form building blocks

struct FormSection<Content: View>: View {
    let title: String
    var note: String? = nil
    @ViewBuilder var content: () -> Content

    @Environment(\.tideTheme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title)
            WaveCard {
                VStack(alignment: .leading, spacing: 16) {
                    content()
                    if let note {
                        Text(note)
                            .font(Typo.caption)
                            .foregroundStyle(theme.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }
}

struct FieldLabel: View {
    let text: String
    var required: Bool = false

    @Environment(\.tideTheme) private var theme

    var body: some View {
        HStack(spacing: 4) {
            Text(text.uppercased())
                .font(Typo.small)
                .tracking(1.1)
                .foregroundStyle(theme.muted)
            if required {
                Text("required")
                    .font(Typo.small)
                    .foregroundStyle(Palette.coral)
            }
        }
    }
}

struct TideTextField: View {
    let title: String
    @Binding var text: String
    var placeholder: String = ""
    var required: Bool = false
    var autocapitalisation: TextInputAutocapitalization = .sentences

    @Environment(\.tideTheme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            FieldLabel(text: title, required: required && text.trimmed.isEmpty)
            TextField(placeholder, text: $text)
                .font(Typo.body)
                .foregroundStyle(theme.ink)
                .textInputAutocapitalization(autocapitalisation)
                .padding(.horizontal, 12)
                .frame(height: 46)
                .background(RoundedRectangle(cornerRadius: 12).fill(theme.fieldFill))
                .overlay(RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(theme.line.opacity(0.35), lineWidth: 1.5))
        }
    }
}

struct TideTextEditor: View {
    let title: String
    @Binding var text: String
    var minHeight: CGFloat = 90

    @Environment(\.tideTheme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            FieldLabel(text: title)
            TextEditor(text: $text)
                .font(Typo.body)
                .foregroundStyle(theme.ink)
                .scrollContentBackground(.hidden)
                .padding(8)
                .frame(minHeight: minHeight)
                .background(RoundedRectangle(cornerRadius: 12).fill(theme.fieldFill))
                .overlay(RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(theme.line.opacity(0.35), lineWidth: 1.5))
        }
    }
}

struct TideNumberField: View {
    let title: String
    @Binding var value: Double?
    var unit: String = ""
    var placeholder: String = "—"

    @Environment(\.tideTheme) private var theme
    @State private var text: String = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            FieldLabel(text: title)
            HStack(spacing: 8) {
                TextField(placeholder, text: $text)
                    .font(Typo.numeric)
                    .foregroundStyle(theme.ink)
                    .keyboardType(.decimalPad)
                    .onChange(of: text) { _, newValue in
                        let cleaned = newValue.replacingOccurrences(of: ",", with: ".")
                        value = cleaned.isEmpty ? nil : Double(cleaned)
                    }
                if !unit.isEmpty {
                    Text(unit)
                        .font(Typo.caption)
                        .foregroundStyle(theme.muted)
                }
            }
            .padding(.horizontal, 12)
            .frame(height: 46)
            .background(RoundedRectangle(cornerRadius: 12).fill(theme.fieldFill))
            .overlay(RoundedRectangle(cornerRadius: 12)
                .strokeBorder(theme.line.opacity(0.35), lineWidth: 1.5))
        }
        .onAppear {
            if let value, text.isEmpty {
                text = value == value.rounded() ? String(Int(value)) : String(value)
            }
        }
    }
}

struct TideIntStepper: View {
    let title: String
    @Binding var value: Int
    var range: ClosedRange<Int> = 0...999
    var step: Int = 1
    var unit: String = ""

    @Environment(\.tideTheme) private var theme

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(Typo.bodyBold)
                    .foregroundStyle(theme.ink)
                Text("\(value)\(unit.isEmpty ? "" : " \(unit)")")
                    .font(Typo.numeric)
                    .foregroundStyle(Palette.teal)
            }
            Spacer()
            HStack(spacing: 0) {
                stepButton("minus") {
                    value = max(range.lowerBound, value - step)
                }
                Rectangle().fill(theme.line.opacity(0.3)).frame(width: 1.5, height: 28)
                stepButton("plus") {
                    value = min(range.upperBound, value + step)
                }
            }
            .frame(height: 44)
            .overlay(RoundedRectangle(cornerRadius: 12)
                .strokeBorder(theme.line.opacity(0.45), lineWidth: 1.5))
        }
    }

    private func stepButton(_ symbol: String, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.select()
            action()
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(theme.ink)
                .frame(width: 46, height: 44)
        }
    }
}

struct TideToggleRow: View {
    let title: String
    var subtitle: String? = nil
    @Binding var isOn: Bool

    @Environment(\.tideTheme) private var theme

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(Typo.bodyBold)
                    .foregroundStyle(theme.ink)
                if let subtitle {
                    Text(subtitle)
                        .font(Typo.caption)
                        .foregroundStyle(theme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 8)
            Toggle("", isOn: $isOn)
                .labelsHidden()
                .tint(Palette.teal)
        }
    }
}

struct TideDateRow: View {
    let title: String
    @Binding var date: Date
    var components: DatePickerComponents = [.date]

    @Environment(\.tideTheme) private var theme

    var body: some View {
        HStack {
            Text(title)
                .font(Typo.bodyBold)
                .foregroundStyle(theme.ink)
            Spacer()
            DatePicker("", selection: $date, displayedComponents: components)
                .labelsHidden()
                .tint(Palette.teal)
        }
    }
}

struct OptionalDateRow: View {
    let title: String
    @Binding var date: Date?
    var components: DatePickerComponents = [.date]

    @Environment(\.tideTheme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(title)
                    .font(Typo.bodyBold)
                    .foregroundStyle(theme.ink)
                Spacer()
                if date == nil {
                    Button("Set") { date = Date() }
                        .font(Typo.caption)
                        .foregroundStyle(Palette.teal)
                } else {
                    Button("Clear") { date = nil }
                        .font(Typo.caption)
                        .foregroundStyle(Palette.coral)
                }
            }
            if date != nil {
                DatePicker("", selection: Binding(get: { date ?? Date() },
                                                  set: { date = $0 }),
                           displayedComponents: components)
                    .labelsHidden()
                    .tint(Palette.teal)
            }
        }
    }
}

/// One-of-many picker drawn as chips, because the app has no system pickers in it.
struct EnumChips<T: Identifiable & Hashable>: View {
    let title: String?
    let options: [T]
    let label: (T) -> String
    @Binding var selection: T

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let title { FieldLabel(text: title) }
            FlowLayout(spacing: 8, lineSpacing: 8) {
                ForEach(options) { option in
                    Chip(title: label(option), isActive: option == selection) {
                        selection = option
                    }
                }
            }
        }
    }
}

struct MultiChips<T: Identifiable & Hashable>: View {
    let title: String?
    let options: [T]
    let label: (T) -> String
    @Binding var selection: Set<T>

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let title { FieldLabel(text: title) }
            FlowLayout(spacing: 8, lineSpacing: 8) {
                ForEach(options) { option in
                    Chip(title: label(option), isActive: selection.contains(option)) {
                        if selection.contains(option) {
                            selection.remove(option)
                        } else {
                            selection.insert(option)
                        }
                    }
                }
            }
        }
    }
}

/// Free-text list with suggestions — species, methods, and anything else the user
/// should be able to name themselves rather than pick from a fixed table.
struct TokenListField: View {
    let title: String
    var required: Bool = false
    var suggestions: [String] = []
    @Binding var values: [String]

    @State private var draft: String = ""
    @Environment(\.tideTheme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            FieldLabel(text: title, required: required && values.isEmpty)

            if !values.isEmpty {
                FlowLayout(spacing: 8, lineSpacing: 8) {
                    ForEach(values, id: \.self) { value in
                        Button {
                            values.removeAll { $0 == value }
                            Haptics.select()
                        } label: {
                            HStack(spacing: 6) {
                                Text(value).font(Typo.caption)
                                Image(systemName: "xmark").font(.system(size: 9, weight: .bold))
                            }
                            .foregroundStyle(.white)
                            .padding(.horizontal, 14)
                            .frame(height: 40)
                            .background(Capsule().fill(Palette.teal))
                        }
                    }
                }
            }

            HStack(spacing: 8) {
                TextField("Add and press return", text: $draft)
                    .font(Typo.body)
                    .foregroundStyle(theme.ink)
                    .submitLabel(.done)
                    .onSubmit(commit)
                    .padding(.horizontal, 12)
                    .frame(height: 46)
                    .background(RoundedRectangle(cornerRadius: 12).fill(theme.fieldFill))
                    .overlay(RoundedRectangle(cornerRadius: 12)
                        .strokeBorder(theme.line.opacity(0.35), lineWidth: 1.5))
                Button(action: commit) {
                    Image(systemName: "plus")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 46, height: 46)
                        .background(RoundedRectangle(cornerRadius: 12)
                            .fill(draft.trimmed.isEmpty ? Palette.teal.opacity(0.3) : Palette.teal))
                }
                .disabled(draft.trimmed.isEmpty)
            }

            let remaining = suggestions.filter { !values.contains($0) }
            if !remaining.isEmpty {
                FlowLayout(spacing: 8, lineSpacing: 8) {
                    ForEach(remaining.prefix(14), id: \.self) { suggestion in
                        Chip(title: suggestion, isActive: false) {
                            values.append(suggestion)
                        }
                    }
                }
            }
        }
    }

    private func commit() {
        let value = draft.trimmed
        guard !value.isEmpty, !values.contains(value) else { return }
        values.append(value)
        draft = ""
        Haptics.select()
    }
}

// MARK: - Sheet scaffolding

struct SheetScaffold<Content: View>: View {
    let title: String
    var saveTitle: String = "Save"
    var canSave: Bool = true
    var blockedReason: String? = nil
    let onCancel: () -> Void
    let onSave: () -> Void
    @ViewBuilder var content: () -> Content

    @Environment(\.tideTheme) private var theme

    var body: some View {
        ZStack(alignment: .bottom) {
            TideBackground()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    HStack {
                        Button(action: onCancel) {
                            Text("Cancel")
                                .font(Typo.caption)
                                .foregroundStyle(theme.muted)
                        }
                        Spacer()
                    }
                    .padding(.top, 6)

                    OutlineTitle(text: title, size: 32)

                    content()
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 130)
            }

            VStack(spacing: 8) {
                if let blockedReason, !canSave {
                    Text(blockedReason)
                        .font(Typo.caption)
                        .foregroundStyle(Palette.coral)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                }
                PrimaryButton(title: saveTitle, enabled: canSave, action: onSave)
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 18)
            .background(
                LinearGradient(colors: [Palette.deep.opacity(0),
                                        Palette.deep.opacity(0.97),
                                        Palette.deep],
                               startPoint: .top, endPoint: .bottom)
                    .ignoresSafeArea()
            )
        }
    }
}

extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}
