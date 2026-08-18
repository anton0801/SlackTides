import Foundation
import CoreLocation

// MARK: - Conditions snapshot

/// What the water and the air were doing at one moment. Attached to catches and to
/// session events; it is the reason the app can learn anything at all.
struct ConditionsSnapshot: Codable, Hashable {
    var capturedAt: Date
    var pressureHpa: Double?
    /// hPa change over the trailing 3 and 9 hours. Negative means falling.
    var pressureChange3h: Double?
    var pressureChange9h: Double?
    var windSpeedMs: Double?
    var windDirectionDeg: Double?
    var airTempC: Double?
    var waterTempC: Double?
    var cloudPercent: Double?
    var precipitationMm: Double?
    var moonPhase: Double?
    var moonIllumination: Double?
    var tideStage: TideStage?
    var minutesFromSunrise: Int?
    var minutesFromSunset: Int?
    var source: String

    var pressureDirection: PressureDirection? {
        guard let change = pressureChange3h else { return nil }
        if change <= -0.7 { return .falling }
        if change >= 0.7 { return .rising }
        return .steady
    }

    var windCompass: Compass? {
        guard let deg = windDirectionDeg else { return nil }
        return Compass.from(degrees: deg)
    }

    var isEmpty: Bool {
        pressureHpa == nil && windSpeedMs == nil && waterTempC == nil && moonPhase == nil
    }
}

// MARK: - Spot

struct Spot: Identifiable, Codable, Hashable {
    /// Set by the server on every write. Drives last-write-wins during sync;
    /// nil means this record has never left the device.
    var updatedAt: Date?
    var deletedAt: Date?
    var id = UUID()
    var name: String
    var waterType: WaterType
    var latitude: Double
    var longitude: Double
    var access: AccessType = .openAccess
    var distanceKm: Double?
    var depthMinM: Double?
    var depthMaxM: Double?
    var bottom: BottomType?
    var structures: Set<StructureType> = []
    var species: [String] = []
    var permitRequired: Bool = false
    /// Winds the user believes work here — used by the wind factor and by the write-up.
    var bestWinds: Set<Compass> = []
    var bestConditionsNote: String = ""
    var notes: String = ""
    var accessNotes: String = ""
    var photoIDs: [String] = []
    /// Minutes between the moon crossing the meridian and high water here.
    /// Classic lunitidal interval — the only honest way to get tide times offline.
    var lunitidalIntervalMinutes: Int?
    var archived: Bool = false
    var createdAt: Date = Date()

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    var depthText: String? {
        switch (depthMinM, depthMaxM) {
        case let (min?, max?): return "\(Fmt.one(min))–\(Fmt.one(max)) m"
        case let (min?, nil): return "from \(Fmt.one(min)) m"
        case let (nil, max?): return "to \(Fmt.one(max)) m"
        default: return nil
        }
    }

    static func blank(waterType: WaterType) -> Spot {
        Spot(name: "", waterType: waterType == .both ? .fresh : waterType,
             latitude: 0, longitude: 0)
    }
}

// MARK: - Catch

struct CatchRecord: Identifiable, Codable, Hashable {
    /// Set by the server on every write. Drives last-write-wins during sync;
    /// nil means this record has never left the device.
    var updatedAt: Date?
    var deletedAt: Date?
    var id = UUID()
    var spotID: UUID
    var tripID: UUID?
    var sessionID: UUID?
    var species: String
    var lengthCm: Double?
    var weightKg: Double?
    var time: Date
    var depthM: Double?
    var method: String = ""
    var lure: String = ""
    var line: String = ""
    var released: Bool = true
    var photoID: String?
    var notes: String = ""
    var snapshot: ConditionsSnapshot?

    var sizeText: String? {
        var parts: [String] = []
        if let lengthCm { parts.append("\(Fmt.zero(lengthCm)) cm") }
        if let weightKg { parts.append("\(Fmt.one(weightKg)) kg") }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}

// MARK: - Trip

struct Logistics: Codable, Hashable {
    var drivingMinutes: Int = 40
    var rigUpMinutes: Int = 20
    var parking: String = ""
    var permitChecked: Bool = false
    var takingBoat: Bool = false
    var food: String = ""
    /// Filled by the app from the window, or overridden by the user.
    var leaveAt: Date?
    var leaveAtIsManual: Bool = false
}

struct TripRecap: Codable, Hashable {
    var hoursOnWater: Double = 0
    var missedTakes: Int = 0
    var whatWorked: String = ""
    var whatDidNot: String = ""
    var notes: String = ""
    /// The window the app predicted, stored as text so the comparison cannot be quietly rewritten later.
    var predictedWindowText: String?
    var predictedPeakHour: Int?
    var actualBestHour: Int?
    var completedAt: Date = Date()
}

struct Trip: Identifiable, Codable, Hashable {
    /// Set by the server on every write. Drives last-write-wins during sync;
    /// nil means this record has never left the device.
    var updatedAt: Date?
    var deletedAt: Date?
    var id = UUID()
    var name: String
    var date: Date
    var spotIDs: [UUID] = []
    var startTime: Date
    var expectedEnd: Date
    var companionIDs: [UUID] = []
    var driverID: UUID?
    var conditionsNote: String = ""
    var manualWaterTempC: Double?
    var gearItemIDs: Set<UUID> = []
    var kitIDs: Set<UUID> = []
    var logistics = Logistics()
    var status: TripStatus = .planned
    var recap: TripRecap?
    var createdAt: Date = Date()

    var primarySpotID: UUID? { spotIDs.first }

    var isComplete: Bool { status == .completed }
}

// MARK: - Gear

struct GearItem: Identifiable, Codable, Hashable {
    /// Set by the server on every write. Drives last-write-wins during sync;
    /// nil means this record has never left the device.
    var updatedAt: Date?
    var deletedAt: Date?
    var id = UUID()
    var name: String
    var category: GearCategory
    var forWater: WaterType = .both
    var forSpecies: [String] = []
    var condition: GearCondition = .good
    var lastUsed: Date?
    var storedAt: String = ""
    var quantity: Int = 1
    var replaceWhen: String = ""
    var notes: String = ""
    /// Lure weight, so the app can tell you your kit is too light for the wind.
    var weightGrams: Double?
    var seasonHint: SeasonHint = .anySeason
    var isConsumable: Bool = false
    var remaining: Int?
    var refillAt: Int?

    var needsRefill: Bool {
        guard isConsumable, let remaining, let refillAt else { return false }
        return remaining <= refillAt
    }
}

struct Kit: Identifiable, Codable, Hashable {
    /// Set by the server on every write. Drives last-write-wins during sync;
    /// nil means this record has never left the device.
    var updatedAt: Date?
    var deletedAt: Date?
    var id = UUID()
    var name: String
    var style: FishingStyle = .shore
    var water: WaterType = .both
    var itemIDs: Set<UUID> = []
    var notes: String = ""
}

// MARK: - Companions

struct Companion: Identifiable, Codable, Hashable {
    /// Set by the server on every write. Drives last-write-wins during sync;
    /// nil means this record has never left the device.
    var updatedAt: Date?
    var deletedAt: Date?
    var id = UUID()
    var name: String
    var phone: String = ""
    var hasBoat: Bool = false
    var canDrive: Bool = false
    var availability: String = ""
    var brings: String = ""
}

// MARK: - Regulations

struct Regulation: Identifiable, Codable, Hashable {
    /// Set by the server on every write. Drives last-write-wins during sync;
    /// nil means this record has never left the device.
    var updatedAt: Date?
    var deletedAt: Date?
    var id = UUID()
    var water: String
    var licenceRequired: Bool = true
    var licenceNumber: String = ""
    var validUntil: Date?
    var seasonOpen: Date?
    var closedSeasonStart: Date?
    var closedSeasonEnd: Date?
    var sizeLimits: String = ""
    var bagLimits: String = ""
    var confirmedOn: Date = Date()
    var source: String = ""
    var notes: String = ""
    var spotIDs: Set<UUID> = []

    var expiresSoon: Bool {
        guard let validUntil else { return false }
        let days = Calendar.current.dateComponents([.day], from: Date(), to: validUntil).day ?? 999
        return days <= 30
    }

    var expired: Bool {
        guard let validUntil else { return false }
        return validUntil < Date()
    }
}

// MARK: - Live session

struct SessionEvent: Identifiable, Codable, Hashable {
    var id = UUID()
    var kind: SessionEventKind
    var time: Date
    var note: String = ""
    var catchID: UUID?
    var snapshot: ConditionsSnapshot?
}

struct FishingSession: Identifiable, Codable, Hashable {
    /// Set by the server on every write. Drives last-write-wins during sync;
    /// nil means this record has never left the device.
    var updatedAt: Date?
    var deletedAt: Date?
    var id = UUID()
    var spotID: UUID
    var tripID: UUID?
    var startedAt: Date
    var endedAt: Date?
    var events: [SessionEvent] = []
    var windowEndsAt: Date?
    var predictedWindowText: String?
    var predictedPeakHour: Int?
    /// Conditions at the moment the session began. This is what lets the app learn from
    /// a blank day as well as a good one.
    var startSnapshot: ConditionsSnapshot?

    var isRunning: Bool { endedAt == nil }

    var elapsed: TimeInterval {
        (endedAt ?? Date()).timeIntervalSince(startedAt)
    }
}

// MARK: - Profile and settings

struct FactorSetting: Codable, Hashable {
    var enabled: Bool
    var weight: Double
}

struct Profile: Codable, Hashable {
    var displayName: String = ""
    var waterType: WaterType = .fresh
    var styles: Set<FishingStyle> = [.shore]
    var targetSpecies: [String] = []
    var units: UnitSystem = .metric
    var homeName: String = ""
    var homeLatitude: Double?
    var homeLongitude: Double?
    var createdAt: Date = Date()

    var isValid: Bool { !targetSpecies.isEmpty && !styles.isEmpty }

    var homeCoordinate: CLLocationCoordinate2D? {
        guard let homeLatitude, let homeLongitude else { return nil }
        return CLLocationCoordinate2D(latitude: homeLatitude, longitude: homeLongitude)
    }
}

struct AppSettings: Codable, Hashable {
    var factors: [String: FactorSetting] = FactorKind.allCases.reduce(into: [:]) {
        $0[$1.rawValue] = FactorSetting(enabled: true, weight: $1.defaultWeight)
    }
    var allowNetwork: Bool = true
    var notificationsAsked: Bool = false
    var notifyWindowTomorrow: Bool = true
    var notifyTimeToLeave: Bool = true
    var notifyPressureFalling: Bool = true
    var notifyLicence: Bool = true
    var notifyLogSession: Bool = true
    var defaultAccess: AccessType = .openAccess
    var defaultWaterType: WaterType = .fresh

    func setting(_ kind: FactorKind) -> FactorSetting {
        factors[kind.rawValue] ?? FactorSetting(enabled: true, weight: kind.defaultWeight)
    }

    mutating func set(_ kind: FactorKind, enabled: Bool) {
        var current = setting(kind)
        current.enabled = enabled
        factors[kind.rawValue] = current
    }

    mutating func set(_ kind: FactorKind, weight: Double) {
        var current = setting(kind)
        current.weight = weight
        factors[kind.rawValue] = current
    }
}

// MARK: - The whole document

struct AppData: Codable {
    var version: Int = 1
    var onboardingDone: Bool = false
    var profileDone: Bool = false
    var profile = Profile()
    var settings = AppSettings()
    var spots: [Spot] = []
    var trips: [Trip] = []
    var catches: [CatchRecord] = []
    var gear: [GearItem] = []
    var kits: [Kit] = []
    var companions: [Companion] = []
    var regulations: [Regulation] = []
    var sessions: [FishingSession] = []
    var manualWaterTemps: [ManualWaterTemp] = []
    /// What still has to reach the server. Optional so a store written before
    /// the account layer existed still decodes.
    var sync: SyncState?
    /// The account this local store belongs to. Guards against one person's
    /// records showing up under another's login on a shared device.
    var accountID: String?
}

/// A reading the user took with a thermometer. Beats anything the network says.
struct ManualWaterTemp: Identifiable, Codable, Hashable {
    /// Set by the server on every write. Drives last-write-wins during sync;
    /// nil means this record has never left the device.
    var updatedAt: Date?
    var deletedAt: Date?
    var id = UUID()
    var spotID: UUID
    var celsius: Double
    var takenAt: Date
}
