import Foundation
import SwiftUI

/// The fixed sizes a widget can have, in points, like the system widget families.
enum WidgetSize: String, Codable, CaseIterable, Identifiable {
    case mini, miniBar, small, medium, wide, tall, large, vertical

    var id: String { rawValue }

    var points: CGSize {
        switch self {
        case .mini: CGSize(width: 76, height: 76)
        case .miniBar: CGSize(width: 300, height: 48)
        case .small: CGSize(width: 164, height: 164)
        case .medium: CGSize(width: 344, height: 164)
        case .wide: CGSize(width: 524, height: 164)
        case .tall: CGSize(width: 164, height: 344)
        case .large: CGSize(width: 344, height: 344)
        case .vertical: CGSize(width: 84, height: 344)
        }
    }

    var label: String {
        switch self {
        case .mini: "Mini"
        case .miniBar: "Bar"
        case .small: "Small"
        case .medium: "Medium"
        case .wide: "Wide"
        case .tall: "Tall"
        case .large: "Large"
        case .vertical: "Vertical"
        }
    }

    /// Bars and minis float as pills rather than cards.
    var isCompact: Bool { self == .mini || self == .miniBar }
}

struct StyleOption: Hashable, Identifiable {
    let id: String
    let label: String
}

enum WidgetKind: String, Codable, CaseIterable, Identifiable {
    case clock, worldClock, calendar, nextEvent, photos, nowPlaying
    case weather, rainBar, dayBar
    case battery, system, devices
    case tickerBar, stockChart
    case agents, claudeUsage

    var id: String { rawValue }

    var title: String {
        switch self {
        case .clock: "Clock"
        case .worldClock: "World Clocks"
        case .calendar: "Calendar"
        case .nextEvent: "Next Event"
        case .photos: "Photos"
        case .nowPlaying: "Now Playing"
        case .weather: "Weather"
        case .rainBar: "Rain"
        case .dayBar: "Day Bar"
        case .battery: "Battery"
        case .system: "System"
        case .devices: "Devices"
        case .tickerBar: "Ticker Bar"
        case .stockChart: "Stocks"
        case .agents: "Agent Status"
        case .claudeUsage: "Claude Usage"
        }
    }

    var summary: String {
        switch self {
        case .clock: "The time, digital or analogue."
        case .worldClock: "The time in the cities you choose."
        case .calendar: "Today's date, your agenda or the month."
        case .nextEvent: "Only the time of your next event, never its title."
        case .photos: "Rotating photos from an album or a folder."
        case .nowPlaying: "What's playing in Music or Spotify."
        case .weather: "Current conditions and forecast."
        case .rainBar: "When and how much it will rain."
        case .dayBar: "Today's daylight as a vertical bar, with now marked."
        case .battery: "This Mac's charge."
        case .system: "CPU, memory, disk and network."
        case .devices: "Batteries of connected keyboards, mice, trackpads and AirPods."
        case .tickerBar: "Your watchlist in one line."
        case .stockChart: "One stock's chart, or a watchlist."
        case .agents: "Claude Code and OpenCode: working, needs you or done. Status only."
        case .claudeUsage: "Your Claude 5-hour and weekly limits."
        }
    }

    var symbol: String {
        switch self {
        case .clock: "clock"
        case .worldClock: "globe"
        case .calendar: "calendar"
        case .nextEvent: "calendar.badge.clock"
        case .photos: "photo.on.rectangle"
        case .nowPlaying: "music.note"
        case .weather: "cloud.sun"
        case .rainBar: "cloud.rain"
        case .dayBar: "sun.horizon"
        case .battery: "battery.75percent"
        case .system: "cpu"
        case .devices: "keyboard"
        case .tickerBar: "chart.line.uptrend.xyaxis"
        case .stockChart: "chart.xyaxis.line"
        case .agents: "sparkles"
        case .claudeUsage: "gauge.with.dots.needle.50percent"
        }
    }

    var sizes: [WidgetSize] {
        switch self {
        case .clock: [.small, .medium, .miniBar]
        case .worldClock: [.small, .medium, .wide, .miniBar]
        case .calendar: [.small, .medium, .large]
        case .nextEvent: [.miniBar, .small]
        case .photos: [.small, .medium, .large, .tall, .wide]
        case .nowPlaying: [.medium, .small, .wide, .miniBar]
        case .weather: [.small, .medium, .wide, .mini]
        case .rainBar: [.miniBar, .medium, .wide]
        case .dayBar: [.vertical, .tall]
        case .battery: [.mini, .small, .miniBar]
        case .system: [.small, .medium]
        case .devices: [.small, .medium, .miniBar]
        case .tickerBar: [.miniBar, .wide]
        case .stockChart: [.small, .medium, .large]
        case .agents: [.miniBar, .small, .medium]
        case .claudeUsage: [.miniBar, .small, .medium]
        }
    }

    var styles: [StyleOption] {
        switch self {
        case .clock: [.init(id: "digital", label: "Digital"), .init(id: "analog", label: "Analogue")]
        case .worldClock: [.init(id: "list", label: "List"), .init(id: "analog", label: "Dials")]
        case .calendar: [.init(id: "date", label: "Date"), .init(id: "agenda", label: "Agenda"), .init(id: "month", label: "Month")]
        case .stockChart: [.init(id: "chart", label: "Chart"), .init(id: "watchlist", label: "Watchlist")]
        default: []
        }
    }

    /// Widgets whose data needs the location in General settings.
    var needsLocation: Bool { self == .weather || self == .rainBar || self == .dayBar }
}

enum PhotoSourceKind: String, Codable, CaseIterable, Identifiable {
    case favorites, album, folder
    var id: String { rawValue }
    var label: String {
        switch self {
        case .favorites: "Favourites"
        case .album: "Album"
        case .folder: "Folder"
        }
    }
}

struct PhotoSource: Codable, Hashable {
    var kind: PhotoSourceKind = .favorites
    var albumID: String?
    var albumName: String?
    var folderPath: String?

    var cacheKey: String { "\(kind.rawValue)|\(albumID ?? "")|\(folderPath ?? "")" }
}

/// Per-widget settings. Every field is optional so old config files keep decoding.
struct WidgetOptions: Codable, Hashable {
    var style: String?
    var cities: [Place]?
    var symbols: [String]?
    var symbol: String?
    var chartRange: String?
    var hideTitles: Bool?
    var includeAllDay: Bool?
    var hours: Int?
    var hideWhenEmpty: Bool?
    var showSeconds: Bool?
    var photoSource: PhotoSource?
    var photoMinutes: Int?
}

struct WidgetInstance: Codable, Hashable, Identifiable {
    var id = UUID()
    var kind: WidgetKind
    var size: WidgetSize
    /// Top-left corner as a fraction of the screen, so one layout fits every display.
    var x: Double
    var y: Double
    var options = WidgetOptions()

    var style: String { options.style ?? kind.styles.first?.id ?? "" }

    static func new(_ kind: WidgetKind, x: Double = 0.06, y: Double = 0.35) -> WidgetInstance {
        var w = WidgetInstance(kind: kind, size: kind.sizes[0], x: x, y: y)
        switch kind {
        case .worldClock:
            w.options.cities = Place.defaultCities
        case .tickerBar:
            w.options.symbols = ["AAPL", "MSFT", "NVDA", "^GSPC"]
        case .stockChart:
            w.options.symbol = "AAPL"
            w.options.symbols = ["AAPL", "MSFT", "NVDA"]
            w.options.chartRange = "1d"
        case .nextEvent:
            w.options.hideWhenEmpty = true
        case .rainBar:
            w.options.hours = 6
        case .photos:
            w.options.photoSource = PhotoSource()
            w.options.photoMinutes = 10
        default:
            break
        }
        return w
    }
}
