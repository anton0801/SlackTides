import SwiftUI
import MapKit

struct SpotEditorView: View {
    let existing: Spot?
    var initialCoordinate: CLLocationCoordinate2D?
    let onSave: (Spot) -> Void

    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @StateObject private var locator = LocationService()

    @State private var spot: Spot
    @State private var hasPosition: Bool
    @State private var camera: MapCameraPosition
    @State private var centre: CLLocationCoordinate2D
    @State private var showValidation = false
    @State private var isSaving = false

    init(existing: Spot?,
         initialCoordinate: CLLocationCoordinate2D? = nil,
         onSave: @escaping (Spot) -> Void) {
        self.existing = existing
        self.initialCoordinate = initialCoordinate
        self.onSave = onSave

        var seed = existing ?? Spot(name: "", waterType: .fresh, latitude: 0, longitude: 0)
        let hadPosition = existing != nil && (existing!.latitude != 0 || existing!.longitude != 0)
        var start = CLLocationCoordinate2D(latitude: 54.0, longitude: 10.0)
        if hadPosition {
            start = CLLocationCoordinate2D(latitude: seed.latitude, longitude: seed.longitude)
        } else if let initialCoordinate {
            start = initialCoordinate
            seed.latitude = initialCoordinate.latitude
            seed.longitude = initialCoordinate.longitude
        }

        _spot = State(initialValue: seed)
        _hasPosition = State(initialValue: hadPosition || initialCoordinate != nil)
        _centre = State(initialValue: start)
        _camera = State(initialValue: .region(MKCoordinateRegion(
            center: start,
            span: MKCoordinateSpan(latitudeDelta: 0.08, longitudeDelta: 0.08)
        )))
    }

    private var nameIsValid: Bool { !spot.name.trimmed.isEmpty }
    private var canSave: Bool { nameIsValid && hasPosition && !isSaving }

    var body: some View {
        SheetScaffold(
            title: existing == nil ? "New Spot" : "Edit Spot",
            canSave: canSave,
            blockedReason: blockedReason,
            onCancel: { dismiss() },
            onSave: save
        ) {
            FormSection(title: "The basics") {
                TideTextField(title: "Spot name", text: $spot.name,
                              placeholder: "What you call it", required: true)
                if showValidation && !nameIsValid {
                    Text("A spot needs a name.")
                        .font(Typo.caption)
                        .foregroundStyle(Palette.coral)
                }
                EnumChips(title: "Water type",
                          options: [WaterType.fresh, .salt],
                          label: { $0.title },
                          selection: $spot.waterType)
            }

            mapSection

            FormSection(title: "Access",
                        note: "Access notes are the things a map will not tell you: where to park, which gate is locked, where you cannot get through after rain.") {
                EnumChips(title: "Getting in", options: AccessType.allCases,
                          label: { $0.title }, selection: $spot.access)
                TideToggleRow(title: "Permit required", isOn: $spot.permitRequired)
                TideNumberField(title: "Distance from home", value: $spot.distanceKm, unit: "km")
                TideTextEditor(title: "Access notes", text: $spot.accessNotes, minHeight: 80)
            }

            FormSection(title: "The water") {
                HStack(spacing: 12) {
                    TideNumberField(title: "Depth from", value: $spot.depthMinM, unit: "m")
                    TideNumberField(title: "Depth to", value: $spot.depthMaxM, unit: "m")
                }
                bottomPicker
                MultiChips(title: "Structure", options: StructureType.allCases,
                           label: { $0.title }, selection: $spot.structures)
            }

            FormSection(title: "Fish and conditions") {
                TokenListField(title: "Species present",
                               suggestions: Catalog.species(for: spot.waterType),
                               values: $spot.species)
                MultiChips(title: "Winds that work here",
                           options: Compass.allCases,
                           label: { $0.title },
                           selection: $spot.bestWinds)
                Text("The window uses these: a wind from a direction you marked lifts the score, one you did not lowers it.")
                    .font(Typo.caption)
                    .foregroundStyle(Palette.anchor.opacity(0.6))
                    .fixedSize(horizontal: false, vertical: true)
                TideTextEditor(title: "Best known conditions", text: $spot.bestConditionsNote, minHeight: 70)
            }

            if spot.waterType.usesTide {
                FormSection(title: "Tide",
                            note: "The lunitidal interval is how long after the moon crosses overhead that high water arrives here. Take it from a tide table for this coast once, and the app works the times out from the moon after that. It is not an official tide table.") {
                    tideIntervalField
                }
            }

            FormSection(title: "Notes and photos") {
                TideTextEditor(title: "Notes", text: $spot.notes)
                PhotoStrip(photoIDs: $spot.photoIDs)
            }

            if existing != nil {
                dangerSection
            }
        }
        .onChange(of: locator.location) { _, location in
            guard let location else { return }
            setCoordinate(location.coordinate, moveCamera: true)
        }
    }

    private var blockedReason: String? {
        if !nameIsValid { return "A spot needs a name before it can be saved." }
        if !hasPosition { return "Put the spot on the map first — the window cannot be worked out without a position." }
        return nil
    }

    // MARK: Map

    private var mapSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader("Location on map", trailing: hasPosition ? "set" : "required")
            WaveCard {
                VStack(alignment: .leading, spacing: 12) {
                    ZStack {
                        Map(position: $camera, interactionModes: [.pan, .zoom])
                            .frame(height: 220)
                            .clipShape(RoundedRectangle(cornerRadius: 16))
                            .overlay(RoundedRectangle(cornerRadius: 16)
                                .strokeBorder(Palette.anchor, lineWidth: 2.5))
                            .onMapCameraChange(frequency: .continuous) { context in
                                centre = context.region.center
                            }

                        // Crosshair — the spot is wherever the map is centred.
                        ZStack {
                            Circle()
                                .strokeBorder(Palette.coral, lineWidth: 3)
                                .frame(width: 26, height: 26)
                            Circle()
                                .fill(Palette.coral)
                                .frame(width: 6, height: 6)
                        }
                        .allowsHitTesting(false)
                    }

                    Text(String(format: "%.5f, %.5f", centre.latitude, centre.longitude))
                        .font(Typo.numeric(13, weight: .bold))
                        .foregroundStyle(hasPosition ? Palette.teal : Palette.anchor.opacity(0.5))

                    HStack(spacing: 10) {
                        Button {
                            setCoordinate(centre, moveCamera: false)
                            Haptics.success()
                        } label: {
                            Text("USE THIS POSITION")
                                .font(Typo.small).tracking(1.1)
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity)
                                .frame(height: 44)
                                .background(RoundedRectangle(cornerRadius: 12).fill(Palette.teal))
                        }
                        Button {
                            locator.requestOnce()
                        } label: {
                            Image(systemName: locator.isWorking ? "location.circle" : "location")
                                .font(.system(size: 16, weight: .bold))
                                .foregroundStyle(Palette.anchor)
                                .frame(width: 52, height: 44)
                                .overlay(RoundedRectangle(cornerRadius: 12)
                                    .strokeBorder(Palette.anchor, lineWidth: 2))
                        }
                    }

                    if let error = locator.errorText {
                        Text(error).font(Typo.caption).foregroundStyle(Palette.coral)
                    }
                    if showValidation && !hasPosition {
                        Text("Pan the map to the water and press Use This Position.")
                            .font(Typo.caption)
                            .foregroundStyle(Palette.coral)
                    }
                }
            }
        }
    }

    private var bottomPicker: some View {
        VStack(alignment: .leading, spacing: 8) {
            FieldLabel(text: "Bottom")
            FlowLayout(spacing: 8, lineSpacing: 8) {
                ForEach(BottomType.allCases) { type in
                    Chip(title: type.title, isActive: spot.bottom == type) {
                        spot.bottom = spot.bottom == type ? nil : type
                    }
                }
            }
        }
    }

    private var tideIntervalField: some View {
        VStack(alignment: .leading, spacing: 10) {
            let binding = Binding<Int>(
                get: { spot.lunitidalIntervalMinutes ?? 0 },
                set: { spot.lunitidalIntervalMinutes = $0 }
            )
            if spot.lunitidalIntervalMinutes == nil {
                SecondaryButton(title: "Set the interval") {
                    spot.lunitidalIntervalMinutes = 240
                }
                Text("Without it the app leaves tide out of this spot's window and says so on screen.")
                    .font(Typo.caption)
                    .foregroundStyle(Palette.anchor.opacity(0.6))
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                TideIntStepper(title: "Lunitidal interval", value: binding,
                               range: 0...745, step: 5, unit: "min")
                Text("That is \(Fmt.duration(minutes: spot.lunitidalIntervalMinutes ?? 0)) after the moon crosses overhead.")
                    .font(Typo.caption)
                    .foregroundStyle(Palette.teal)
                TextLinkButton(title: "Remove the interval", tint: Palette.coral) {
                    spot.lunitidalIntervalMinutes = nil
                }
            }
        }
    }

    private var dangerSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader("This spot")
            WaveCard(accent: Palette.silt) {
                VStack(alignment: .leading, spacing: 12) {
                    TideToggleRow(title: "Archived",
                                  subtitle: "Keeps every catch and trip, but takes it out of the lists and off the map.",
                                  isOn: $spot.archived)
                }
            }
        }
    }

    // MARK: Actions

    private func setCoordinate(_ coordinate: CLLocationCoordinate2D, moveCamera: Bool) {
        spot.latitude = coordinate.latitude
        spot.longitude = coordinate.longitude
        centre = coordinate
        hasPosition = true
        if moveCamera {
            camera = .region(MKCoordinateRegion(
                center: coordinate,
                span: MKCoordinateSpan(latitudeDelta: 0.05, longitudeDelta: 0.05)
            ))
        }
    }

    private func save() {
        showValidation = true
        guard canSave else { return }
        isSaving = true
        var result = spot
        result.name = result.name.trimmed
        if result.depthMinM != nil, result.depthMaxM != nil,
           result.depthMinM! > result.depthMaxM! {
            let low = result.depthMaxM
            result.depthMaxM = result.depthMinM
            result.depthMinM = low
        }
        onSave(result)
        Haptics.success()
        dismiss()
    }
}
