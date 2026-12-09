import Foundation

/// City search with Open-Meteo's free geocoder (no key). Also gives the city's time zone, used by world clocks.
enum Geocoder {
    static func search(_ query: String) async throws -> [Place] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard q.count >= 2 else { return [] }
        let url = HTTP.url("https://geocoding-api.open-meteo.com/v1/search",
                           ["name": q, "count": "8", "language": "en", "format": "json"])
        let json = try await HTTP.json(url)
        let results = json["results"] as? [[String: Any]] ?? []
        return results.compactMap { r in
            guard let name = r["name"] as? String, let lat = r.double("latitude"), let lon = r.double("longitude") else { return nil }
            let region = [r["admin1"] as? String, r["country"] as? String].compactMap { $0 }.joined(separator: ", ")
            return Place(name: name, region: region.isEmpty ? nil : region, latitude: lat, longitude: lon,
                         timeZone: r["timezone"] as? String ?? TimeZone.current.identifier)
        }
    }
}

struct WeatherData {
    struct Hour { let time: Date; let temp: Double; let code: Int; let precip: Double; let probability: Double }
    struct Day { let date: Date; let code: Int; let high: Double; let low: Double }
    struct Slot { let time: Date; let mm: Double }   // 15 minutes

    let temp: Double
    let feelsLike: Double
    let code: Int
    let isDay: Bool
    let wind: Double
    let high: Double
    let low: Double
    let hours: [Hour]
    let days: [Day]
    let slots: [Slot]
    let updated: Date

    /// Rain probability for the hour containing `date`.
    func probability(at date: Date) -> Double {
        hours.last(where: { $0.time <= date })?.probability ?? 0
    }
}

/// Weather from Open-Meteo (free, no key, no account). Only the coordinates you set are sent.
enum WeatherService {
    static func fetch(_ place: Place, celsius: Bool) async throws -> WeatherData {
        var q = [
            "latitude": String(format: "%.3f", place.latitude),
            "longitude": String(format: "%.3f", place.longitude),
            "current": "temperature_2m,apparent_temperature,weather_code,is_day,wind_speed_10m",
            "hourly": "temperature_2m,weather_code,precipitation,precipitation_probability",
            "daily": "weather_code,temperature_2m_max,temperature_2m_min",
            "minutely_15": "precipitation",
            "forecast_minutely_15": "56",
            "forecast_days": "6",
            "timezone": "auto",
            "timeformat": "unixtime",
            "wind_speed_unit": celsius ? "ms" : "mph",
        ]
        if !celsius { q["temperature_unit"] = "fahrenheit"; q["precipitation_unit"] = "inch" }
        let json = try await HTTP.json(HTTP.url("https://api.open-meteo.com/v1/forecast", q))

        guard let cur = json.dict("current") else { throw AppError(message: "No current weather") }
        let hourly = json.dict("hourly") ?? [:]
        let daily = json.dict("daily") ?? [:]
        let minutely = json.dict("minutely_15") ?? [:]

        let now = Date()
        let hTimes = hourly.doubles("time"), hTemp = hourly.doubles("temperature_2m"), hCode = hourly.doubles("weather_code")
        let hPrecip = hourly.doubles("precipitation"), hProb = hourly.doubles("precipitation_probability")
        var hours: [WeatherData.Hour] = []
        for i in hTimes.indices {
            guard let t = hTimes[i] else { continue }
            let time = Date(timeIntervalSince1970: t)
            guard time > now.addingTimeInterval(-3600), time < now.addingTimeInterval(36 * 3600) else { continue }
            hours.append(.init(time: time, temp: hTemp[safe: i] ?? 0, code: Int(hCode[safe: i] ?? 0),
                               precip: hPrecip[safe: i] ?? 0, probability: hProb[safe: i] ?? 0))
        }

        let dTimes = daily.doubles("time"), dCode = daily.doubles("weather_code")
        let dMax = daily.doubles("temperature_2m_max"), dMin = daily.doubles("temperature_2m_min")
        let days: [WeatherData.Day] = dTimes.indices.compactMap { i in
            guard let t = dTimes[i] else { return nil }
            return .init(date: Date(timeIntervalSince1970: t), code: Int(dCode[safe: i] ?? 0),
                         high: dMax[safe: i] ?? 0, low: dMin[safe: i] ?? 0)
        }

        let mTimes = minutely.doubles("time"), mPrecip = minutely.doubles("precipitation")
        let slots: [WeatherData.Slot] = mTimes.indices.compactMap { i in
            guard let t = mTimes[i] else { return nil }
            let time = Date(timeIntervalSince1970: t)
            guard time > now.addingTimeInterval(-15 * 60) else { return nil }
            return .init(time: time, mm: mPrecip[safe: i] ?? 0)
        }

        return WeatherData(
            temp: cur.double("temperature_2m") ?? 0,
            feelsLike: cur.double("apparent_temperature") ?? 0,
            code: Int(cur.double("weather_code") ?? 0),
            isDay: (cur.double("is_day") ?? 1) > 0,
            wind: cur.double("wind_speed_10m") ?? 0,
            high: days.first?.high ?? 0,
            low: days.first?.low ?? 0,
            hours: hours, days: days, slots: slots, updated: now
        )
    }
}

/// WMO weather codes, as Open-Meteo reports them.
enum WeatherCode {
    static func symbol(_ code: Int, isDay: Bool = true) -> String {
        switch code {
        case 0: isDay ? "sun.max.fill" : "moon.stars.fill"
        case 1: isDay ? "sun.max.fill" : "moon.fill"
        case 2: isDay ? "cloud.sun.fill" : "cloud.moon.fill"
        case 3: "cloud.fill"
        case 45, 48: "cloud.fog.fill"
        case 51, 53, 55: "cloud.drizzle.fill"
        case 56, 57, 66, 67: "cloud.sleet.fill"
        case 61, 63: "cloud.rain.fill"
        case 65: "cloud.heavyrain.fill"
        case 71, 73, 75, 77, 85, 86: "cloud.snow.fill"
        case 80, 81: isDay ? "cloud.sun.rain.fill" : "cloud.moon.rain.fill"
        case 82: "cloud.heavyrain.fill"
        case 95, 96, 99: "cloud.bolt.rain.fill"
        default: "cloud.fill"
        }
    }

    static func text(_ code: Int) -> String {
        switch code {
        case 0: "Clear"
        case 1: "Mainly clear"
        case 2: "Partly cloudy"
        case 3: "Overcast"
        case 45, 48: "Fog"
        case 51, 53, 55: "Drizzle"
        case 56, 57: "Freezing drizzle"
        case 61: "Light rain"
        case 63: "Rain"
        case 65: "Heavy rain"
        case 66, 67: "Freezing rain"
        case 71, 73, 75: "Snow"
        case 77: "Snow grains"
        case 80, 81: "Showers"
        case 82: "Heavy showers"
        case 85, 86: "Snow showers"
        case 95: "Thunderstorm"
        case 96, 99: "Thunder and hail"
        default: "—"
        }
    }
}

extension Array {
    subscript(safe i: Int) -> Element? { indices.contains(i) ? self[i] : nil }
}

extension Array where Element == Double? {
    subscript(safe i: Int) -> Double? { indices.contains(i) ? self[i] : nil }
}
