// OpenVision - WeatherService.swift
// Native get_weather tool backed by Open-Meteo (free, no API key).

import Foundation

struct WeatherResponse: Codable {
    let current: CurrentWeather?
    let hourly: HourlyWeather?
    let daily: DailyWeather?
}

struct CurrentWeather: Codable {
    let temperature_2m: Double
    let weather_code: Int
    let wind_speed_10m: Double
    let relative_humidity_2m: Int
}

struct HourlyWeather: Codable {
    let time: [String]
    let temperature_2m: [Double]
    let weather_code: [Int]
    let precipitation_probability: [Int]
}

struct DailyWeather: Codable {
    let time: [String]
    let temperature_2m_max: [Double]
    let temperature_2m_min: [Double]
    let weather_code: [Int]
}

struct GeocodeResponse: Codable {
    let results: [GeocodeResult]?
}

struct GeocodeResult: Codable {
    let name: String
    let latitude: Double
    let longitude: Double
    let country_code: String?
    let admin1: String?
}

enum WeatherService {

    static let baseURL = "https://api.open-meteo.com/v1/forecast"
    static let geocodeURL = "https://geocoding-api.open-meteo.com/v1/search"

    /// Fetch weather for the user's current location (from LocationService cache)
    /// or for a named location.
    /// Returns a formatted string suitable for TTS: "Currently 72°F and sunny in San Francisco. Today's high 78, low 58. Next few hours: partly cloudy, 70s."
    static func fetchWeather(locationName: String? = nil) async -> String {
        let settings = await SettingsManager.shared.settings
        guard settings.weatherEnabled else { return "Weather tool is disabled." }

        var lat: Double
        var lon: Double
        let displayName: String

        if let locationName, !locationName.isEmpty {
            // Resolve named location via geocoding
            guard let result = await geocode(locationName) else {
                return "Could not find location: \(locationName)."
            }
            lat = result.latitude
            lon = result.longitude
            displayName = result.name
        } else {
            // Use cached location
            lat = settings.cachedLatitude
            lon = settings.cachedLongitude
            var cachedLocationText = settings.cachedLocation
            if lat == 0 && lon == 0 {
                // Try to fetch location first
                let _ = await LocationService.shared.fetchLocationIfNeeded()
                let updated = await SettingsManager.shared.settings
                lat = updated.cachedLatitude
                lon = updated.cachedLongitude
                cachedLocationText = updated.cachedLocation
            }
            if lat == 0 && lon == 0 {
                return "Location not available. Enable location in settings or specify a city name."
            }
            displayName = cachedLocationText.isEmpty ? "your location" : cachedLocationText.replacingOccurrences(of: "User's current location: ", with: "")
        }

        // Fetch weather data
        let urlString = "\(baseURL)?latitude=\(lat)&longitude=\(lon)&current=temperature_2m,weather_code,wind_speed_10m,relative_humidity_2m&hourly=temperature_2m,weather_code,precipitation_probability&daily=temperature_2m_max,temperature_2m_min,weather_code&timezone=auto&forecast_hours=6&forecast_days=1"
        guard let url = URL(string: urlString) else { return "Invalid weather URL." }

        do {
            let (data, response) = try await URLSession.shared.data(from: url)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
                return "Weather service unavailable."
            }
            let weather = try JSONDecoder().decode(WeatherResponse.self, from: data)
            return formatWeather(weather, locationName: displayName)
        } catch {
            NSLog("[Weather] Error: %@", "\(error)")
            return "Failed to fetch weather."
        }
    }

    /// Geocode a location name to coordinates.
    private static func geocode(_ name: String) async -> GeocodeResult? {
        guard let encoded = name.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let url = URL(string: "\(geocodeURL)?name=\(encoded)&count=1&language=en&format=json") else {
            return nil
        }
        do {
            let (data, response) = try await URLSession.shared.data(from: url)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200,
                  let geo = try? JSONDecoder().decode(GeocodeResponse.self, from: data),
                  let result = geo.results?.first else {
                return nil
            }
            return result
        } catch {
            NSLog("[Weather] Geocode error: %@", "\(error)")
            return nil
        }
    }

    /// Format weather data into a spoken sentence.
    private static func formatWeather(_ weather: WeatherResponse, locationName: String) -> String {
        var parts: [String] = []

        // Current conditions
        if let current = weather.current {
            let temp = Int(round(current.temperature_2m))
            let condition = weatherDescription(current.weather_code)
            parts.append("Currently \(temp)°F and \(condition) in \(locationName)")
        }

        // Today's high/low
        if let daily = weather.daily,
           let high = daily.temperature_2m_max.first,
           let low = daily.temperature_2m_min.first {
            let highInt = Int(round(high))
            let lowInt = Int(round(low))
            parts.append("Today's high \(highInt), low \(lowInt)")
        }

        // Next few hours summary
        if let hourly = weather.hourly,
           !hourly.time.isEmpty,
           !hourly.temperature_2m.isEmpty,
           !hourly.weather_code.isEmpty {
            let nextHours = min(3, hourly.time.count)
            var hourSummaries: [String] = []
            let now = Date()
            let formatter = ISO8601DateFormatter()
            formatter.formatOptions = [.withInternetDateTime]

            for i in 0..<nextHours {
                let hourTemp = Int(round(hourly.temperature_2m[i]))
                let hourCondition = weatherDescription(hourly.weather_code[i])
                if let hourDate = formatter.date(from: hourly.time[i]),
                   hourDate > now {
                    let hourFormatter = DateFormatter()
                    hourFormatter.dateFormat = "h a"
                    hourFormatter.timeZone = TimeZone.current
                    let hourStr = hourFormatter.string(from: hourDate)
                    hourSummaries.append("\(hourStr) \(hourTemp)°F \(hourCondition)")
                }
            }
            if !hourSummaries.isEmpty {
                parts.append("Next few hours: \(hourSummaries.joined(separator: ", "))")
            }
        }

        return parts.joined(separator: ". ") + "."
    }

    /// Convert Open-Meteo weather code to human-readable description.
    /// https://open-meteo.com/en/docs#weather_code
    private static func weatherDescription(_ code: Int) -> String {
        switch code {
        case 0: return "clear"
        case 1: return "mainly clear"
        case 2: return "partly cloudy"
        case 3: return "overcast"
        case 45, 48: return "foggy"
        case 51, 53, 55: return "drizzle"
        case 56, 57: return "freezing drizzle"
        case 61, 63, 65: return "rain"
        case 66, 67: return "freezing rain"
        case 71, 73, 75: return "snow"
        case 77: return "snow grains"
        case 80, 81, 82: return "rain showers"
        case 85, 86: return "snow showers"
        case 95: return "thunderstorm"
        case 96, 99: return "thunderstorm with hail"
        default: return "unknown"
        }
    }
}

// MARK: - Native Tool Integration

/// Native tool for get_weather - callable from CloudChat / AIBackend
enum WeatherTool {

    static let spec: [String: Any] = [
        "type": "function",
        "function": [
            "name": "get_weather",
            "description": "Get current weather, today's high/low, and next few hours forecast for a location. Use the user's current location by default, or specify a city name.",
            "parameters": [
                "type": "object",
                "properties": [
                    "location": [
                        "type": "string",
                        "description": "Optional city name (e.g., 'San Francisco', 'London'). If omitted, uses the user's current location."
                    ]
                ],
                "required": []
            ]
        ]
    ]

    static func execute(arguments: [String: Any]?) async -> String {
        let location = arguments?["location"] as? String
        return await WeatherService.fetchWeather(locationName: location)
    }
}