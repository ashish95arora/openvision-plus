// OpenVision - LocationSettingsView.swift
// Location awareness settings.

import SwiftUI
import CoreLocation

struct LocationSettingsView: View {
    @EnvironmentObject var settingsManager: SettingsManager
    @Environment(\.dismiss) private var dismiss

    @State private var locationEnabled = SettingsManager.shared.settings.locationEnabled
    @State private var authorizationStatus = CLLocationManager().authorizationStatus
    @State private var cachedLocation = SettingsManager.shared.settings.cachedLocation
    @State private var lastFetch = SettingsManager.shared.settings.lastLocationFetch

    var body: some View {
        Form {
            Section {
                Toggle("Enable Location Awareness", isOn: $locationEnabled)
            } header: {
                Text("Location")
            } footer: {
                Text("Location is asked once. After Allow or Don’t Allow, Jarvis remembers that choice and does not ask again. Change the system permission later in the iPhone Settings app.")
            }

            Section {
                HStack {
                    Text("Permission")
                    Spacer()
                    Text(permissionText)
                        .foregroundColor(permissionColor)
                }

                if authorizationStatus == .notDetermined,
                   !settingsManager.settings.locationPermissionPrompted {
                    Button("Request Location Permission") {
                        LocationService.shared.requestPermission()
                    }
                } else if authorizationStatus == .denied || authorizationStatus == .restricted
                            || (authorizationStatus == .notDetermined && settingsManager.settings.locationPermissionPrompted) {
                    Link("Open Settings", destination: URL(string: UIApplication.openSettingsURLString)!)
                }
            } header: {
                Text("Permission Status")
            }

            Section {
                if !cachedLocation.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Cached Location")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        Text(cachedLocation)
                            .font(.system(.body, design: .monospaced))
                    }
                } else {
                    Text("No location cached yet")
                        .foregroundColor(.secondary)
                }

                if lastFetch != .distantPast {
                    Text("Last updated: \(lastFetch.formatted(.relative(presentation: .named)))")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }

                Button("Refresh Location Now") {
                    Task {
                        let location = await LocationService.shared.fetchLocationIfNeeded(force: true)
                        await MainActor.run {
                            cachedLocation = location
                            lastFetch = SettingsManager.shared.settings.lastLocationFetch
                        }
                    }
                }
            } header: {
                Text("Current Cache")
            } footer: {
                Text("Location is cached for 10 minutes to minimize battery usage. The cache is refreshed automatically when needed.")
            }

            Section {
                Toggle("Enable Weather Tool", isOn: Binding(
                    get: { settingsManager.settings.weatherEnabled },
                    set: { settingsManager.settings.weatherEnabled = $0 }
                ))
            } header: {
                Text("Weather")
            } footer: {
                Text("Enables the get_weather tool for current conditions, today's high/low, and hourly forecast via Open-Meteo (free, no API key). Uses cached location by default.")
            }
        }
        .navigationTitle("Location & Weather")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            authorizationStatus = CLLocationManager().authorizationStatus
            cachedLocation = settingsManager.settings.cachedLocation
            lastFetch = settingsManager.settings.lastLocationFetch
        }
        .onDisappear {
            settingsManager.settings.locationEnabled = locationEnabled
            settingsManager.saveNow()
        }
    }

    private var permissionText: String {
        switch authorizationStatus {
        case .authorizedWhenInUse, .authorizedAlways: return "Granted"
        case .denied: return "Denied"
        case .restricted: return "Restricted"
        case .notDetermined: return "Not Requested"
        @unknown default: return "Unknown"
        }
    }

    private var permissionColor: Color {
        switch authorizationStatus {
        case .authorizedWhenInUse, .authorizedAlways: return .green
        case .denied, .restricted: return .red
        default: return .orange
        }
    }
}

#Preview {
    NavigationStack {
        LocationSettingsView().environmentObject(SettingsManager.shared)
    }
}