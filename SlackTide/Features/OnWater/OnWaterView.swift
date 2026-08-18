import SwiftUI

/// The only dark screen in the app. Built to be used one-handed, in a glove, in the rain.
struct OnWaterView: View {
    let sessionID: UUID

    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var conditions: ConditionsCoordinator
    @Environment(\.dismiss) private var dismiss

    @State private var showQuickCatch = false
    @State private var confirmEnd = false
    @State private var ripple = false
    @State private var buttonScale: CGFloat = 1
    @State private var appeared = false
    @State private var now = Date()
    @State private var noteDraft = ""
    @State private var showNoteField = false

    private let ticker = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    private var session: FishingSession? { store.session(sessionID) }
    private var spot: Spot? { store.spot(session?.spotID) }

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            NightBackground()

            if let session, let spot {
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 18) {
                        topBar
                        headerCard(session, spot)
                        conditionsCard(spot)
                        quickNotes(session)
                        eventList(session)
                        endButton(session)
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 150)
                }

                catchButton(session, spot)
            } else {
                VStack(spacing: 16) {
                    Text("No session running.")
                        .font(Typo.cardTitle)
                        .foregroundStyle(Palette.nightInk)
                    PrimaryButton(title: "Close") { dismiss() }
                        .padding(.horizontal, 40)
                }
            }
        }
        .environment(\.tideTheme, .night)
        .opacity(appeared ? 1 : 0)
        .onAppear {
            withAnimation(.easeInOut(duration: 0.4)) { appeared = true }
        }
        .onReceive(ticker) { value in now = value }
        .sheet(isPresented: $showQuickCatch) {
            if let session, let spot {
                QuickCatchSheet(spot: spot, session: session)
            }
        }
        .alert("End this session?", isPresented: $confirmEnd) {
            Button("Keep fishing", role: .cancel) { }
            Button("End it", role: .destructive) { endSession() }
        } message: {
            Text("The time on the water and everything you noted is kept. You will be asked for a recap afterwards.")
        }
    }

    // MARK: Top

    private var topBar: some View {
        HStack {
            Button {
                dismiss()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 13, weight: .black))
                    Text("HIDE")
                        .font(Typo.small).tracking(1.2)
                }
                .foregroundStyle(Palette.nightInk.opacity(0.6))
                .padding(.vertical, 10)
                .contentShape(Rectangle())
            }
            Spacer()
            HStack(spacing: 6) {
                Circle()
                    .fill(Palette.catchMark)
                    .frame(width: 8, height: 8)
                Text("ON THE WATER")
                    .font(Typo.small).tracking(1.2)
                    .foregroundStyle(Palette.catchMark)
            }
        }
        .padding(.top, 8)
    }

    private func headerCard(_ session: FishingSession, _ spot: Spot) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            OutlineTitle(text: spot.name, size: 32, color: Palette.teal)

            WaveCard {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("ON THE WATER")
                                .font(Typo.small).tracking(1.2)
                                .foregroundStyle(Palette.nightInk.opacity(0.5))
                            Text(elapsedText(session))
                                .font(Typo.numeric(38, weight: .black))
                                .foregroundStyle(Palette.nightInk)
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 2) {
                            Text(windowLabel(session).0)
                                .font(Typo.small).tracking(1.2)
                                .foregroundStyle(Palette.nightInk.opacity(0.5))
                            Text(windowLabel(session).1)
                                .font(Typo.numeric(22, weight: .black))
                                .foregroundStyle(windowLabel(session).2)
                        }
                    }

                    if let predicted = session.predictedWindowText {
                        Text(predicted)
                            .font(Typo.caption)
                            .foregroundStyle(Palette.teal)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    if let sunset = sunsetText(spot) {
                        KeyValueRow(key: "Sunset", value: sunset, monospaced: true)
                    }
                }
            }
        }
    }

    private func elapsedText(_ session: FishingSession) -> String {
        let seconds = Int(now.timeIntervalSince(session.startedAt))
        let hours = seconds / 3600
        let minutes = (seconds % 3600) / 60
        return String(format: "%d:%02d", hours, minutes)
    }

    private func windowLabel(_ session: FishingSession) -> (String, String, Color) {
        guard let end = session.windowEndsAt else {
            return ("WINDOW", "—", Palette.nightInk.opacity(0.5))
        }
        let remaining = Int(end.timeIntervalSince(now) / 60)
        if remaining <= 0 { return ("WINDOW", "closed", Palette.silt) }
        if remaining < 60 { return ("WINDOW ENDS IN", "\(remaining) min", Palette.coral) }
        return ("WINDOW ENDS IN", Fmt.duration(minutes: remaining), Palette.teal)
    }

    private func sunsetText(_ spot: Spot) -> String? {
        let astro = Astro.day(for: now, latitude: spot.latitude, longitude: spot.longitude)
        guard let sunset = astro.sunset else { return nil }
        if sunset > now {
            let minutes = Int(sunset.timeIntervalSince(now) / 60)
            return "\(Fmt.clock(sunset)) · \(Fmt.duration(minutes: minutes)) of light left"
        }
        return "\(Fmt.clock(sunset)) · dark now"
    }

    private func conditionsCard(_ spot: Spot) -> some View {
        let series = conditions.cached(for: spot.id)
        let hour = series?.hour(at: now)
        return WaveCard {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader("Right Now")
                if let hour {
                    if let pressure = hour.pressureHpa {
                        KeyValueRow(key: "Pressure",
                                    value: "\(Fmt.zero(pressure)) hPa" +
                                    (series?.pressureChange(at: now, overHours: 3).map { ", \(Fmt.signed($0)) in 3 h" } ?? ""),
                                    monospaced: true)
                    }
                    if let wind = hour.windSpeedMs {
                        KeyValueRow(key: "Wind",
                                    value: "\(Fmt.one(wind)) m/s" +
                                    (hour.windDirectionDeg.map { " \(Fmt.compass($0))" } ?? ""),
                                    monospaced: true)
                    }
                    if let water = hour.waterTempC {
                        KeyValueRow(key: "Water", value: "\(Fmt.one(water)) °C", monospaced: true)
                    }
                } else {
                    Text("No live conditions — the app is running on what it had last, or on sun and moon alone.")
                        .font(Typo.caption)
                        .foregroundStyle(Palette.nightInk.opacity(0.6))
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let events = TideModel.events(for: spot, around: now) {
                    KeyValueRow(key: "Tide", value: TideModel.describe(at: now, events: events))
                }
            }
        }
    }

    // MARK: Quick notes

    private func quickNotes(_ session: FishingSession) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader("One Tap")
            FlowLayout(spacing: 10, lineSpacing: 10) {
                ForEach([SessionEventKind.changedLure, .movedSpot, .missedTake,
                         .nothingHappening, .weatherChanged]) { kind in
                    Button {
                        log(kind: kind, session: session)
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: kind.icon)
                                .font(.system(size: 14, weight: .bold))
                            Text(kind.title)
                                .font(Typo.caption)
                        }
                        .foregroundStyle(Palette.nightInk)
                        .padding(.horizontal, 16)
                        .frame(height: 48)
                        .background(Capsule().fill(Palette.nightCard))
                        .overlay(Capsule().strokeBorder(Palette.teal.opacity(0.55), lineWidth: 2))
                    }
                }
            }

            if showNoteField {
                HStack(spacing: 8) {
                    TextField("Write a note", text: $noteDraft)
                        .font(Typo.body)
                        .foregroundStyle(Palette.nightInk)
                        .padding(.horizontal, 12)
                        .frame(height: 48)
                        .background(RoundedRectangle(cornerRadius: 12).fill(Palette.nightCard))
                    Button {
                        log(kind: .note, session: session, note: noteDraft)
                        noteDraft = ""
                        showNoteField = false
                    } label: {
                        Image(systemName: "checkmark")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 48, height: 48)
                            .background(RoundedRectangle(cornerRadius: 12).fill(Palette.teal))
                    }
                    .disabled(noteDraft.trimmed.isEmpty)
                }
            } else {
                TextLinkButton(title: "Write a note") { showNoteField = true }
            }
        }
    }

    private func eventList(_ session: FishingSession) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader("This Session", trailing: "\(session.events.count) marks")
            if session.events.isEmpty {
                WaveCard {
                    Text("Nothing marked yet. Every tap above stores the time and the conditions with it, so later you can see not just what you caught but what it came in.")
                        .font(Typo.body)
                        .foregroundStyle(Palette.nightInk.opacity(0.75))
                        .fixedSize(horizontal: false, vertical: true)
                }
            } else {
                WaveCard {
                    VStack(alignment: .leading, spacing: 12) {
                        ForEach(session.events.sorted { $0.time > $1.time }) { event in
                            HStack(alignment: .top, spacing: 12) {
                                Image(systemName: event.catchID != nil ? "circle.fill" : event.kind.icon)
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundStyle(event.catchID != nil ? Palette.catchMark : Palette.teal)
                                    .frame(width: 20)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(event.catchID != nil
                                         ? (store.data.catches.first { $0.id == event.catchID }?.species ?? "Fish")
                                         : event.kind.title)
                                        .font(Typo.bodyBold)
                                        .foregroundStyle(Palette.nightInk)
                                    if !event.note.trimmed.isEmpty {
                                        Text(event.note)
                                            .font(Typo.caption)
                                            .foregroundStyle(Palette.nightInk.opacity(0.7))
                                            .fixedSize(horizontal: false, vertical: true)
                                    }
                                }
                                Spacer()
                                Text(Fmt.clock(event.time))
                                    .font(Typo.numeric(13, weight: .bold))
                                    .foregroundStyle(Palette.nightInk.opacity(0.55))
                            }
                        }
                    }
                }
            }
        }
    }

    private func endButton(_ session: FishingSession) -> some View {
        VStack(spacing: 10) {
            SecondaryButton(title: "End the Session", tint: Palette.coral) { confirmEnd = true }
            Text("Closing this screen keeps the session running. It shows up again on Home.")
                .font(Typo.caption)
                .foregroundStyle(Palette.nightInk.opacity(0.5))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.top, 6)
    }

    // MARK: The catch button

    private func catchButton(_ session: FishingSession, _ spot: Spot) -> some View {
        ZStack {
            if ripple {
                Circle()
                    .strokeBorder(Palette.catchMark.opacity(0.5), lineWidth: 3)
                    .frame(width: 88, height: 88)
                    .scaleEffect(ripple ? 2.1 : 1)
                    .opacity(ripple ? 0 : 1)
            }
            Button {
                showQuickCatch = true
                Haptics.catchLogged()
                buttonScale = 1.2
                ripple = true
                withAnimation(.easeOut(duration: 0.6)) { ripple = false }
                withAnimation(.spring(response: 0.3, dampingFraction: 0.5)) { buttonScale = 1 }
            } label: {
                VStack(spacing: 2) {
                    Image(systemName: "plus")
                        .font(.system(size: 26, weight: .black))
                    Text("FISH")
                        .font(Typo.small).tracking(1.2)
                }
                .foregroundStyle(.white)
                .frame(width: 88, height: 88)
                .background(Circle().fill(Palette.catchMark))
            }
            .scaleEffect(buttonScale)
        }
        .padding(.trailing, 22)
        .padding(.bottom, 34)
    }

    // MARK: Actions

    private func log(kind: SessionEventKind, session: FishingSession, note: String = "") {
        guard let spot else { return }
        let event = SessionEvent(kind: kind,
                                 time: Date(),
                                 note: note.trimmed,
                                 snapshot: conditions.snapshot(for: spot, store: store))
        store.addEvent(event, to: session.id)
        Haptics.tap()
    }

    private func endSession() {
        store.endSession(sessionID)
        if let tripID = session?.tripID, var trip = store.trip(tripID) {
            trip.status = .completed
            store.upsert(trip: trip)
        }
        Haptics.success()
        dismiss()
    }
}

// MARK: - Five seconds to log a fish

struct QuickCatchSheet: View {
    let spot: Spot
    let session: FishingSession

    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var conditions: ConditionsCoordinator
    @Environment(\.dismiss) private var dismiss

    @State private var species = ""
    @State private var lengthCm: Double?
    @State private var weightKg: Double?
    @State private var depthM: Double?
    @State private var lure = ""
    @State private var released = true
    @State private var photoID: String?

    private var suggestions: [String] {
        let fromSpot = spot.species
        let fromProfile = store.profile.targetSpecies
        let recent = store.catches(atSpot: spot.id).map { $0.species }
        var seen = Set<String>()
        return (recent + fromSpot + fromProfile).filter { seen.insert($0).inserted }
    }

    var body: some View {
        SheetScaffold(title: "Fish On",
                      saveTitle: "Log It",
                      canSave: !species.trimmed.isEmpty,
                      blockedReason: "Only the species is required. Everything else can wait.",
                      onCancel: { dismiss() },
                      onSave: save) {
            FormSection(title: "What it was",
                        note: "This is the only thing the app needs. The time and the conditions are stored for you.") {
                TideTextField(title: "Species", text: $species, placeholder: "Pike", required: true)
                if !suggestions.isEmpty {
                    FlowLayout(spacing: 8, lineSpacing: 8) {
                        ForEach(suggestions.prefix(8), id: \.self) { suggestion in
                            Chip(title: suggestion, isActive: species == suggestion) {
                                species = suggestion
                            }
                        }
                    }
                }
            }

            FormSection(title: "The rest, if you have a moment") {
                HStack(spacing: 12) {
                    TideNumberField(title: "Length", value: $lengthCm, unit: "cm")
                    TideNumberField(title: "Weight", value: $weightKg, unit: "kg")
                }
                HStack(spacing: 12) {
                    TideNumberField(title: "Depth", value: $depthM, unit: "m")
                    TideTextField(title: "Lure or bait", text: $lure, placeholder: "What it took")
                }
                TideToggleRow(title: "Released", isOn: $released)
                SinglePhotoPicker(photoID: $photoID)
            }
        }
    }

    private func save() {
        guard !species.trimmed.isEmpty else { return }
        let now = Date()
        var record = CatchRecord(spotID: spot.id,
                                 tripID: session.tripID,
                                 sessionID: session.id,
                                 species: species.trimmed,
                                 time: now)
        record.lengthCm = lengthCm
        record.weightKg = weightKg
        record.depthM = depthM
        record.lure = lure.trimmed
        record.released = released
        record.photoID = photoID
        record.snapshot = conditions.snapshot(for: spot, at: now, store: store)
        store.upsert(catch: record)

        let event = SessionEvent(kind: .note, time: now, note: "", catchID: record.id,
                                 snapshot: record.snapshot)
        store.addEvent(event, to: session.id)

        Haptics.catchLogged()
        dismiss()
    }
}
