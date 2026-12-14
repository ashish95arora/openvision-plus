// OpenVision - LocationService.swift
// Location awareness with reverse geocoding and 10-minute cache.

import Foundation
import CoreLocation

@MainActor
final class LocationService: NSObject, ObservableObject, CLLocationManagerDelegate {

    static let shared = LocationService()

    @Published private(set) var authorizationStatus: CLAuthorizationStatus = .notDetermined
    @Published private(set) var currentLocation: CLLocation?
    @Published private(set) var locationString: String = ""
    @Published private(set) var isFetching = false

    private let manager = CLLocationManager()
    private let geocoder = CLGeocoder()
    private var continuation: CheckedContinuation<CLLocation, Error>?

    private override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
        authorizationStatus = manager.authorizationStatus
    }

    /// Request When-In-Use location permission once. Later calls are ignored.
    func requestPermission() {
        let decision = currentDecision()
        apply(decision)
        guard decision.shouldPrompt else { return }
        manager.requestWhenInUseAuthorization()
    }

    /// Sync the saved prompt flag and location toggle with the current system status.
    func syncPermissionState() {
        apply(currentDecision())
    }

    private func currentDecision() -> LocationPermissionDecision {
        LocationPermissionPolicy.decide(
            status: Self.authState(from: manager.authorizationStatus),
            prompted: SettingsManager.shared.settings.locationPermissionPrompted
        )
    }

    private func apply(_ decision: LocationPermissionDecision) {
        var settings = SettingsManager.shared.settings
        var changed = false
        if decision.markPrompted, !settings.locationPermissionPrompted {
            settings.locationPermissionPrompted = true
            changed = true
        }
        if decision.disableLocationAwareness, settings.locationEnabled {
            settings.locationEnabled = false
            changed = true
        }
        if changed {
            SettingsManager.shared.settings = settings
        }
    }

    static func authState(from status: CLAuthorizationStatus) -> LocationAuthState {
        switch status {
        case .authorizedWhenInUse, .authorizedAlways: return .authorized
        case .denied: return .denied
        case .restricted: return .restricted
        case .notDetermined: return .notDetermined
        @unknown default: return .denied
        }
    }

    /// Fetch current location, respecting the 10-minute cache.
    /// Returns the location string (city, region) for system prompt injection.
    func fetchLocationIfNeeded(force: Bool = false) async -> String {
        syncPermissionState()
        let settings = SettingsManager.shared.settings
        let decision = currentDecision()

        // Check if location is enabled
        guard settings.locationEnabled, decision.canUseLocation else { return settings.cachedLocation }

        // Check cache (10 minutes = 600 seconds)
        let cacheAge = Date().timeIntervalSince(settings.lastLocationFetch)
        if !force, cacheAge < 600, !settings.cachedLocation.isEmpty {
            return settings.cachedLocation
        }

        // Fetch fresh location
        return await fetchFreshLocation()
    }

    /// Fetch a fresh location (bypassing cache).
    private func fetchFreshLocation() async -> String {
        guard !isFetching else { return SettingsManager.shared.settings.cachedLocation }

        isFetching = true
        defer { isFetching = false }

        // Request authorization only on the first undetermined ask.
        if currentDecision().shouldPrompt {
            requestPermission()
            try? await Task.sleep(nanoseconds: 1_000_000_000)
        }

        guard currentDecision().canUseLocation else {
            NSLog("[Location] Not authorized: %d", authorizationStatus.rawValue)
            return SettingsManager.shared.settings.cachedLocation
        }

        do {
            let location = try await requestLocation()
            let locationString = await reverseGeocode(location)

            // Update settings cache
            await MainActor.run {
                var settings = SettingsManager.shared.settings
                settings.cachedLocation = locationString
                settings.cachedLatitude = location.coordinate.latitude
                settings.cachedLongitude = location.coordinate.longitude
                settings.lastLocationFetch = Date()
                SettingsManager.shared.settings = settings
            }

            return locationString
        } catch {
            NSLog("[Location] Fetch failed: %@", "\(error)")
            return SettingsManager.shared.settings.cachedLocation
        }
    }

    /// Request a single location update via continuation.
    private func requestLocation() async throws -> CLLocation {
        try await withCheckedThrowingContinuation { continuation in
            self.continuation = continuation
            manager.requestLocation()
        }
    }

    /// Reverse geocode coordinates to "city, region".
    private func reverseGeocode(_ location: CLLocation) async -> String {
        do {
            let placemarks = try await geocoder.reverseGeocodeLocation(location)
            guard let placemark = placemarks.first else { return "" }

            let city = placemark.locality ?? placemark.subAdministrativeArea ?? ""
            let region = placemark.administrativeArea ?? placemark.country ?? ""
            let coords = String(format: "%.4f, %.4f", location.coordinate.latitude, location.coordinate.longitude)

            var parts: [String] = []
            if !city.isEmpty { parts.append(city) }
            if !region.isEmpty { parts.append(region) }
            let formatted = parts.joined(separator: ", ")

            // Format: "User's current location: <city, region> (lat, lon), local time: <time>"
            let timeFormatter = DateFormatter()
            timeFormatter.timeStyle = .short
            timeFormatter.timeZone = TimeZone.current
            let localTime = timeFormatter.string(from: Date())

            if formatted.isEmpty {
                return "User's current location: \(coords), local time: \(localTime)"
            } else {
                return "User's current location: \(formatted) (\(coords)), local time: \(localTime)"
            }
        } catch {
            let coords = String(format: "%.4f, %.4f", location.coordinate.latitude, location.coordinate.longitude)
            let timeFormatter = DateFormatter()
            timeFormatter.timeStyle = .short
            timeFormatter.timeZone = TimeZone.current
            let localTime = timeFormatter.string(from: Date())
            return "User's current location: \(coords), local time: \(localTime)"
        }
    }

    // MARK: - CLLocationManagerDelegate

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in
            self.authorizationStatus = manager.authorizationStatus
            self.syncPermissionState()
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }
        Task { @MainActor in
            self.continuation?.resume(returning: location)
            self.continuation = nil
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in
            self.continuation?.resume(throwing: error)
            self.continuation = nil
        }
    }
}