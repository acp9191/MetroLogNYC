import Foundation
import CoreLocation
import SwiftUI
import SwiftData
import Observation

/// Service that manages location updates and detects nearby unvisited subway stations
@MainActor
@Observable
final class LocationService: NSObject {
    static let shared = LocationService()

    // MARK: - Observable Properties

    var authorizationStatus: CLAuthorizationStatus = .notDetermined
    var currentLocation: CLLocation?
    var nearbyStationSuggestion: StationDisplayItem?
    var isLocationEnabled: Bool = false {
        didSet {
            if isLocationEnabled {
                startLocationUpdates()
            } else {
                stopLocationUpdates()
            }
        }
    }

    // MARK: - Private Properties

    @ObservationIgnored private let locationManager = CLLocationManager()
    @ObservationIgnored private var modelContext: ModelContext?

    /// Radius in meters to detect nearby stations
    static let proximityRadius: CLLocationDistance = 75

    /// Cooldown between suggestions for a specific station in seconds (5 minutes)
    @ObservationIgnored private let suggestionCooldown: TimeInterval = 300

    /// Tracks when each station was dismissed (for per-station cooldown)
    @ObservationIgnored private var dismissedStationTimes: [UUID: Date] = [:]

    /// Currently suggested station ID (for hysteresis - don't re-suggest while still in radius)
    @ObservationIgnored private var currentSuggestionId: UUID?

    /// Every stop with its location, kept so location updates don't reload the database.
    /// The stations inside are live, so visits made elsewhere still show up here.
    @ObservationIgnored private var stops: [NearbyStop] = []

    // MARK: - Initialization

    private override init() {
        super.init()
        locationManager.delegate = self
        locationManager.desiredAccuracy = kCLLocationAccuracyNearestTenMeters // Plenty for a 75 m radius
        locationManager.distanceFilter = 10 // Update every 10 meters
        authorizationStatus = locationManager.authorizationStatus
    }

    // MARK: - Public Methods

    /// Set the model context for querying stations and start location tracking
    func setModelContext(_ context: ModelContext) {
        self.modelContext = context

        // Automatically start location tracking
        if authorizationStatus == .notDetermined {
            requestAuthorization()
        } else if authorizationStatus == .authorizedWhenInUse || authorizationStatus == .authorizedAlways {
            isLocationEnabled = true
        }
    }

    /// Call after stations are added, changed or removed
    func stationsDidChange() {
        stops = []
    }

    /// Request location authorization
    func requestAuthorization() {
        locationManager.requestWhenInUseAuthorization()
    }

    /// Mark the current suggestion as visited
    func markSuggestionAsVisited() {
        guard let suggestion = nearbyStationSuggestion else { return }
        suggestion.markVisited()
        currentSuggestionId = nil
        nearbyStationSuggestion = nil

        // Re-check for other nearby stations after the dismiss animation settles
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(0.3))
            guard let self, let location = self.currentLocation else { return }
            self.checkForNearbyStations(at: location)
        }
    }

    /// Dismiss the current suggestion without marking as visited
    func dismissCurrentSuggestion() {
        guard let suggestion = nearbyStationSuggestion else { return }
        dismissedStationTimes[suggestion.id] = Date()
        currentSuggestionId = nil
        nearbyStationSuggestion = nil

        // Re-check for other nearby stations after the dismiss animation settles
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(0.3))
            guard let self, let location = self.currentLocation else { return }
            self.checkForNearbyStations(at: location)
        }
    }

    // MARK: - Private Methods

    private func startLocationUpdates() {
        switch authorizationStatus {
        case .notDetermined:
            requestAuthorization()
        case .authorizedWhenInUse, .authorizedAlways:
            locationManager.startUpdatingLocation()
        case .denied, .restricted:
            isLocationEnabled = false
        @unknown default:
            break
        }
    }

    private func stopLocationUpdates() {
        locationManager.stopUpdatingLocation()
        withAnimation {
            nearbyStationSuggestion = nil
        }
        currentSuggestionId = nil
    }

    private func loadStops() {
        guard let modelContext,
              let stations = try? modelContext.fetch(FetchDescriptor<Station>()),
              let complexes = try? modelContext.fetch(FetchDescriptor<StationComplex>()) else {
            return
        }
        stops = StationDisplayItem.createDisplayItems(stations: stations, complexes: complexes).map(NearbyStop.init)
    }

    private func checkForNearbyStations(at location: CLLocation) {
        if stops.isEmpty { loadStops() }

        // Prune cooldowns that have already expired to keep the dict small
        let now = Date()
        dismissedStationTimes = dismissedStationTimes.filter { now.timeIntervalSince($0.value) < suggestionCooldown }

        let nearestItem = NearbyStop.nearestUnvisited(
            in: stops.filter { dismissedStationTimes[$0.item.id] == nil },
            to: location,
            within: Self.proximityRadius
        )

        // Hysteresis: if we already suggested this station and user is still in range, don't re-suggest
        if let nearest = nearestItem {
            if nearest.id == currentSuggestionId {
                return
            }
            currentSuggestionId = nearest.id
            withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
                nearbyStationSuggestion = nearest
            }
        } else {
            // User left the radius of the current suggestion
            if nearbyStationSuggestion == nil {
                currentSuggestionId = nil
            }
        }
    }
}

// MARK: - Nearby Stops

/// A stop and where its stations are. A complex can be hundreds of meters across,
/// so being near it means being near any of its stations, not its center.
struct NearbyStop {
    let item: StationDisplayItem
    let locations: [CLLocation]

    init(item: StationDisplayItem) {
        self.item = item
        self.locations = item.stations.map { CLLocation(latitude: $0.latitude, longitude: $0.longitude) }
    }

    func distance(from location: CLLocation) -> CLLocationDistance {
        locations.map { location.distance(from: $0) }.min() ?? .infinity
    }

    static func nearestUnvisited(
        in stops: [NearbyStop],
        to location: CLLocation,
        within radius: CLLocationDistance
    ) -> StationDisplayItem? {
        stops
            .map { (item: $0.item, distance: $0.distance(from: location)) }
            .filter { $0.distance <= radius && !$0.item.isVisited }
            .min { $0.distance < $1.distance }?
            .item
    }
}

// MARK: - CLLocationManagerDelegate

extension LocationService: CLLocationManagerDelegate {
    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }
        Task { @MainActor in
            currentLocation = location
            checkForNearbyStations(at: location)
        }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in
            authorizationStatus = status
            switch status {
            case .authorizedWhenInUse, .authorizedAlways:
                // Automatically enable location when authorized
                if !isLocationEnabled {
                    isLocationEnabled = true
                } else {
                    locationManager.startUpdatingLocation()
                }
            case .denied, .restricted:
                isLocationEnabled = false
            default:
                break
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        // Location errors are expected in some cases (e.g., no GPS signal)
        // We silently handle them here
    }
}
