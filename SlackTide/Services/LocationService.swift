import Foundation
import CoreLocation

/// Used for two things only: centring the map on you, and filling in a spot's
/// position when you are standing at it. Nothing is sent anywhere.
@MainActor
final class LocationService: NSObject, ObservableObject {
    @Published private(set) var location: CLLocation?
    @Published private(set) var isWorking = false
    @Published private(set) var errorText: String?
    @Published private(set) var authorization: CLAuthorizationStatus

    private let manager = CLLocationManager()

    override init() {
        authorization = manager.authorizationStatus
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
    }

    var isDenied: Bool {
        authorization == .denied || authorization == .restricted
    }

    func requestOnce() {
        errorText = nil
        switch manager.authorizationStatus {
        case .notDetermined:
            isWorking = true
            manager.requestWhenInUseAuthorization()
        case .denied, .restricted:
            errorText = "Location is off for Slack Tide. You can still drop the pin by hand."
        default:
            isWorking = true
            manager.requestLocation()
        }
    }
}

extension LocationService: CLLocationManagerDelegate {
    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        let last = locations.last
        Task { @MainActor in
            self.location = last
            self.isWorking = false
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in
            self.isWorking = false
            self.errorText = "Could not get a position. Drop the pin by hand instead."
        }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in
            self.authorization = status
            switch status {
            case .authorizedAlways, .authorizedWhenInUse:
                manager.requestLocation()
            case .denied, .restricted:
                self.isWorking = false
                self.errorText = "Location is off for Slack Tide. You can still drop the pin by hand."
            default:
                self.isWorking = false
            }
        }
    }
}
