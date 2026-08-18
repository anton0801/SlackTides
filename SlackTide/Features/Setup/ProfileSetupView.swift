import SwiftUI
import CoreLocation

struct ProfileSetupView: View {
    @EnvironmentObject private var store: AppStore
    @StateObject private var locator = LocationService()

    @State private var profile = Profile()
    @State private var showValidation = false

    private var speciesSuggestions: [String] {
        Catalog.species(for: profile.waterType)
    }

    private var canSave: Bool {
        !profile.targetSpecies.isEmpty && !profile.styles.isEmpty
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            TideBackground()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 20) {
                    OutlineTitle(text: "Set Up", size: 38)
                        .padding(.top, 20)

                    Text("This decides what the app calculates and what it asks you for. It takes a minute and you can change all of it later.")
                        .font(Typo.body)
                        .foregroundStyle(Palette.anchor.opacity(0.75))
                        .fixedSize(horizontal: false, vertical: true)

                    FormSection(title: "You") {
                        TideTextField(title: "Your display name", text: $profile.displayName,
                                      placeholder: "What the app calls you")
                    }

                    FormSection(title: "Water",
                                note: "Tide only enters the calculation for saltwater spots. Freshwater spots ignore it entirely.") {
                        EnumChips(title: nil, options: WaterType.allCases, label: { $0.title },
                                  selection: $profile.waterType)
                    }

                    FormSection(title: "Fishing style") {
                        MultiChips(title: nil, options: FishingStyle.allCases, label: { $0.title },
                                   selection: $profile.styles)
                        if showValidation && profile.styles.isEmpty {
                            Text("Pick at least one.")
                                .font(Typo.caption)
                                .foregroundStyle(Palette.coral)
                        }
                    }

                    FormSection(title: "Target species",
                                note: "Used to check your gear against the water you are going to, and to group your own results later.") {
                        TokenListField(title: "What you fish for",
                                       required: true,
                                       suggestions: speciesSuggestions,
                                       values: $profile.targetSpecies)
                        if showValidation && profile.targetSpecies.isEmpty {
                            Text("Add at least one species. This screen cannot be skipped without it.")
                                .font(Typo.caption)
                                .foregroundStyle(Palette.coral)
                        }
                    }

                    FormSection(title: "Units") {
                        EnumChips(title: nil, options: UnitSystem.allCases, label: { $0.title },
                                  selection: $profile.units)
                    }

                    FormSection(title: "Home location",
                                note: "Optional. Used for the drive time to a spot and to centre the map. It never leaves the device.") {
                        TideTextField(title: "Name", text: $profile.homeName, placeholder: "Home")

                        if let latitude = profile.homeLatitude, let longitude = profile.homeLongitude {
                            KeyValueRow(key: "Position",
                                        value: String(format: "%.4f, %.4f", latitude, longitude),
                                        monospaced: true)
                            TextLinkButton(title: "Clear position", tint: Palette.coral) {
                                profile.homeLatitude = nil
                                profile.homeLongitude = nil
                            }
                        } else {
                            SecondaryButton(title: locator.isWorking ? "Finding you…" : "Use my location") {
                                locator.requestOnce()
                            }
                        }

                        if let error = locator.errorText {
                            Text(error)
                                .font(Typo.caption)
                                .foregroundStyle(Palette.coral)
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 120)
            }

            VStack(spacing: 8) {
                PrimaryButton(title: "Save Profile", enabled: canSave) {
                    store.saveProfile(profile)
                    if store.activeSpots.isEmpty {
                        store.wantsFirstSpotEditor = true
                    }
                }
                if !canSave {
                    Text("Pick a style and at least one species to carry on.")
                        .font(Typo.caption)
                        .foregroundStyle(Palette.coral)
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 18)
            .padding(.top, 12)
            .background(
                LinearGradient(colors: [Palette.deep.opacity(0),
                                        Palette.deep.opacity(0.97),
                                        Palette.deep],
                               startPoint: .top, endPoint: .bottom)
                    .ignoresSafeArea()
            )
        }
        .onChange(of: locator.location) { _, newValue in
            guard let newValue else { return }
            profile.homeLatitude = newValue.coordinate.latitude
            profile.homeLongitude = newValue.coordinate.longitude
            if profile.homeName.trimmed.isEmpty { profile.homeName = "Home" }
        }
        .onChange(of: canSave) { _, _ in
            if canSave { showValidation = false }
        }
        .onAppear {
            profile = store.profile
            showValidation = true
        }
    }
}
