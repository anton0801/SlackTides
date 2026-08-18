import Foundation

/// The only thing that leaves the device is a pair of coordinates, and only for the
/// numbers you cannot fill in by hand: the pressure trace, wind, air and water
/// temperature, cloud and rain.
///
/// Source: Open-Meteo. Before release, check the terms of the weather and tide source
/// you ship with for commercial use. That check is a release blocker, not a detail.
enum WeatherSource {
    static let forecastHost = "https://api.open-meteo.com/v1/forecast"
    static let marineHost = "https://marine-api.open-meteo.com/v1/marine"
    static let attribution = "Weather and marine data by Open-Meteo.com"
}

actor WeatherService {
    static let shared = WeatherService()

    private let session: URLSession

    init() {
        let configuration = URLSessionConfiguration.default
        configuration.timeoutIntervalForRequest = 20
        configuration.waitsForConnectivity = false
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        session = URLSession(configuration: configuration)
    }

    func fetch(spotID: UUID, latitude: Double, longitude: Double,
               includeMarine: Bool) async throws -> ConditionsSeries {
        guard latitude != 0 || longitude != 0 else { throw ConditionsError.noCoordinates }

        async let forecast = fetchForecast(latitude: latitude, longitude: longitude)
        let marine: [Date: Double]?
        if includeMarine {
            marine = try? await fetchMarine(latitude: latitude, longitude: longitude)
        } else {
            marine = nil
        }

        var hours = try await forecast
        if let marine {
            for index in hours.indices {
                hours[index].waterTempC = marine[hours[index].time]
            }
        }

        return ConditionsSeries(spotID: spotID,
                                fetchedAt: Date(),
                                hours: hours,
                                hasWaterTemp: marine?.isEmpty == false,
                                hasTideSource: false)
    }

    // MARK: Requests

    private func fetchForecast(latitude: Double, longitude: Double) async throws -> [HourConditions] {
        var components = URLComponents(string: WeatherSource.forecastHost)!
        components.queryItems = [
            URLQueryItem(name: "latitude", value: String(format: "%.4f", latitude)),
            URLQueryItem(name: "longitude", value: String(format: "%.4f", longitude)),
            URLQueryItem(name: "hourly",
                         value: "pressure_msl,temperature_2m,wind_speed_10m,wind_direction_10m,cloud_cover,precipitation"),
            URLQueryItem(name: "wind_speed_unit", value: "ms"),
            URLQueryItem(name: "past_days", value: "2"),
            URLQueryItem(name: "forecast_days", value: "3"),
            URLQueryItem(name: "timeformat", value: "unixtime"),
            URLQueryItem(name: "timezone", value: "UTC")
        ]
        let payload: ForecastPayload = try await get(components.url!)

        let times = payload.hourly.time
        let pressure: [Double?] = payload.hourly.pressure_msl ?? []
        let airTemp: [Double?] = payload.hourly.temperature_2m ?? []
        let windSpeed: [Double?] = payload.hourly.wind_speed_10m ?? []
        let windDirection: [Double?] = payload.hourly.wind_direction_10m ?? []
        let cloud: [Double?] = payload.hourly.cloud_cover ?? []
        let rain: [Double?] = payload.hourly.precipitation ?? []

        var result: [HourConditions] = []
        result.reserveCapacity(times.count)
        for (index, stamp) in times.enumerated() {
            var hour = HourConditions(time: Date(timeIntervalSince1970: TimeInterval(stamp)))
            hour.pressureHpa = pressure[safe: index] ?? nil
            hour.airTempC = airTemp[safe: index] ?? nil
            hour.windSpeedMs = windSpeed[safe: index] ?? nil
            hour.windDirectionDeg = windDirection[safe: index] ?? nil
            hour.cloudPercent = cloud[safe: index] ?? nil
            hour.precipitationMm = rain[safe: index] ?? nil
            result.append(hour)
        }
        return result
    }

    private func fetchMarine(latitude: Double, longitude: Double) async throws -> [Date: Double] {
        var components = URLComponents(string: WeatherSource.marineHost)!
        components.queryItems = [
            URLQueryItem(name: "latitude", value: String(format: "%.4f", latitude)),
            URLQueryItem(name: "longitude", value: String(format: "%.4f", longitude)),
            URLQueryItem(name: "hourly", value: "sea_surface_temperature"),
            URLQueryItem(name: "past_days", value: "2"),
            URLQueryItem(name: "forecast_days", value: "3"),
            URLQueryItem(name: "timeformat", value: "unixtime"),
            URLQueryItem(name: "timezone", value: "UTC")
        ]
        let payload: MarinePayload = try await get(components.url!)
        var result: [Date: Double] = [:]
        for (index, stamp) in payload.hourly.time.enumerated() {
            if let value = payload.hourly.sea_surface_temperature?[safe: index] ?? nil {
                result[Date(timeIntervalSince1970: TimeInterval(stamp))] = value
            }
        }
        return result
    }

    private func get<T: Decodable>(_ url: URL) async throws -> T {
        do {
            let (data, response) = try await session.data(from: url)
            if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                throw ConditionsError.server(http.statusCode)
            }
            do {
                return try JSONDecoder().decode(T.self, from: data)
            } catch {
                throw ConditionsError.malformed
            }
        } catch let error as ConditionsError {
            throw error
        } catch {
            throw ConditionsError.offline
        }
    }

    // MARK: Payloads

    private struct ForecastPayload: Decodable {
        struct Hourly: Decodable {
            let time: [Int]
            let pressure_msl: [Double?]?
            let temperature_2m: [Double?]?
            let wind_speed_10m: [Double?]?
            let wind_direction_10m: [Double?]?
            let cloud_cover: [Double?]?
            let precipitation: [Double?]?
        }
        let hourly: Hourly
    }

    private struct MarinePayload: Decodable {
        struct Hourly: Decodable {
            let time: [Int]
            let sea_surface_temperature: [Double?]?
        }
        let hourly: Hourly
    }
}

extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
