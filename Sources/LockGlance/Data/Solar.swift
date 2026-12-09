import Foundation

/// Sun position, computed on the Mac (no network). Accurate to well under a degree, plenty for a day bar.
enum Solar {
    /// The sun's elevation above the horizon in degrees.
    static func elevation(at date: Date, latitude: Double, longitude: Double) -> Double {
        let rad = Double.pi / 180
        let n = date.timeIntervalSince1970 / 86400 + 2440587.5 - 2451545.0
        let L = (280.460 + 0.9856474 * n).truncatingRemainder(dividingBy: 360)
        let g = ((357.528 + 0.9856003 * n).truncatingRemainder(dividingBy: 360)) * rad
        let lambda = (L + 1.915 * sin(g) + 0.020 * sin(2 * g)) * rad
        let eps = (23.439 - 0.0000004 * n) * rad
        let ra = atan2(cos(eps) * sin(lambda), cos(lambda))
        let dec = asin(sin(eps) * sin(lambda))
        var gmst = (18.697374558 + 24.06570982441908 * n).truncatingRemainder(dividingBy: 24)
        if gmst < 0 { gmst += 24 }
        let hourAngle = (gmst * 15 + longitude) * rad - ra
        let lat = latitude * rad
        return asin(sin(lat) * sin(dec) + cos(lat) * cos(dec) * cos(hourAngle)) / rad
    }

    struct Day {
        /// Elevation samples from local midnight, every `step` seconds.
        let samples: [Double]
        let start: Date
        let end: Date
        let sunrise: Date?
        let sunset: Date?
    }

    /// Today (in `calendar`'s time zone) sampled every 10 minutes, with sunrise and sunset found by interpolation.
    static func day(containing date: Date, latitude: Double, longitude: Double, calendar: Calendar = .current) -> Day {
        let start = calendar.startOfDay(for: date)
        let end = calendar.date(byAdding: .day, value: 1, to: start)!
        let step: TimeInterval = 600
        let count = Int(end.timeIntervalSince(start) / step) + 1
        let samples = (0..<count).map { elevation(at: start.addingTimeInterval(Double($0) * step), latitude: latitude, longitude: longitude) }
        let horizon = -0.833
        var sunrise: Date?, sunset: Date?
        for i in 1..<samples.count {
            let a = samples[i - 1] - horizon, b = samples[i] - horizon
            guard (a < 0) != (b < 0) else { continue }
            let t = start.addingTimeInterval((Double(i - 1) + a / (a - b)) * step)
            if a < 0 { sunrise = sunrise ?? t } else { sunset = t }
        }
        return Day(samples: samples, start: start, end: end, sunrise: sunrise, sunset: sunset)
    }
}
