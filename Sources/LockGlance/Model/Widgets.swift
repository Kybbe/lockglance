import Foundation
import SwiftUI

/// Widget sizes on a grid of square tiles (164 pt, 16 pt apart): Small is one tile, Medium two side by
/// side, Large three. Bars are one or two tiles long and can lie horizontally or stand vertically.
enum WidgetSize: String, CaseIterable, Identifiable, Codable {
    case small = "tile1", medium = "tile2", large = "tile3", tall = "tall", big = "big"
    case mini = "mini", bar = "bar1", longBar = "bar2"

    static let tile: CGFloat = 164
    static let gap: CGFloat = 16
    static let barThickness: CGFloat = 48
    static let verticalBarThickness: CGFloat = 60
    static func span(_ tiles: Int) -> CGFloat { tile * CGFloat(tiles) + gap * CGFloat(tiles - 1) }

    var id: String { rawValue }

    init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        if let s = WidgetSize(rawValue: raw) { self = s; return }
        // Sizes from before the tile grid.
        switch raw {
        case "small": self = .small
        case "medium": self = .medium
        case "wide": self = .large
        case "large": self = .big
        case "miniBar", "vertical": self = .longBar
        default: self = .small
        }
    }

    func points(vertical: Bool) -> CGSize {
        let one = Self.span(1), two = Self.span(2), three = Self.span(3)
        switch self {
        case .small: return CGSize(width: one, height: one)
        case .medium: return CGSize(width: two, height: one)
        case .large: return CGSize(width: three, height: one)
        case .tall: return CGSize(width: one, height: two)
        case .big: return CGSize(width: two, height: two)
        case .mini: return CGSize(width: (one - Self.gap) / 2, height: (one - Self.gap) / 2)
        case .bar: return vertical ? CGSize(width: Self.verticalBarThickness, height: one) : CGSize(width: one, height: Self.barThickness)
        case .longBar: return vertical ? CGSize(width: Self.verticalBarThickness, height: two) : CGSize(width: two, height: Self.barThickness)
        }
    }

    var label: String {
        switch self {
        case .small: "Small · 1 tile"
        case .medium: "Medium · 2 tiles"
        case .large: "Large · 3 tiles"
        case .tall: "Tall · 1×2"
        case .big: "Big · 2×2"
        case .mini: "Mini · ¼ tile"
        case .bar: "Bar · 1 tile"
        case .longBar: "Bar · 2 tiles"
        }
    }

    var isBar: Bool { self == .bar || self == .longBar }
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
        case .nextEvent: "The time of your next event. The title only if you turn it on."
        case .photos: "Rotating photos from an album or a folder."
        case .nowPlaying: "What's playing in Music or Spotify."
        case .weather: "Current conditions and forecast."
        case .rainBar: "When and how much it will rain."
        case .dayBar: "Today's daylight as a bar, with sunrise, sunset and now."
        case .battery: "This Mac's charge."
        case .system: "CPU, memory, disk and network."
        case .devices: "Batteries of connected keyboards, mice, trackpads and AirPods."
        case .tickerBar: "Your watchlist in one line."
        case .stockChart: "One stock's chart, or a watchlist."
        case .agents: "Claude Code and OpenCode: working, needs you or done. Titles only if you turn them on."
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

    /// The first one is the default for a new widget.
    var sizes: [WidgetSize] {
        switch self {
        case .clock: [.small, .medium, .bar, .longBar]
        case .worldClock: [.small, .medium, .large, .longBar]
        case .calendar: [.small, .medium, .large, .big]
        case .nextEvent: [.bar, .longBar, .small]
        case .photos: [.small, .medium, .large, .tall, .big]
        case .nowPlaying: [.medium, .small, .large, .bar, .longBar]
        case .weather: [.small, .medium, .large, .mini, .bar]
        case .rainBar: [.longBar, .bar, .medium, .large]
        case .dayBar: [.longBar, .bar, .medium, .large, .tall]
        case .battery: [.mini, .small, .bar, .longBar]
        case .system: [.small, .medium]
        case .devices: [.small, .medium, .bar, .longBar]
        case .tickerBar: [.longBar, .bar, .medium, .large]
        case .stockChart: [.small, .medium, .large, .big]
        case .agents: [.bar, .longBar, .small, .medium]
        case .claudeUsage: [.small, .medium, .bar, .longBar]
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

    /// Bars of these kinds can shrink to what they show instead of filling their length.
    var canFitContent: Bool { self == .agents || self == .nextEvent || self == .devices }

    /// Widgets whose data needs the location in General settings.
    var needsLocation: Bool { self == .weather || self == .rainBar || self == .dayBar }
}

enum WidgetBackground: String, CaseIterable, Identifiable {
    case auto, glass, none
    var id: String { rawValue }
    var label: String {
        switch self {
        case .auto: "Default"
        case .glass: "Glass"
        case .none: "None"
        }
    }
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
    /// Bars: stand vertically instead of lying horizontally.
    var vertical: Bool?
    /// "glass", "none", or nil for the global setting.
    var background: String?
    /// Bars: only as long as their content.
    var fitContent: Bool?
    /// Agents and Next Event: show chat or event titles.
    var showTitles: Bool?
}

struct WidgetInstance: Codable, Hashable, Identifiable {
    var id = UUID()
    var kind: WidgetKind
    var size: WidgetSize
    /// Top-left corner as a fraction of the screen, so one layout fits every display.
    var x: Double
    var y: Double
    var options = WidgetOptions()

    enum CodingKeys: String, CodingKey { case id, kind, size, x, y, options }

    var style: String { options.style ?? kind.styles.first?.id ?? "" }
    var isVertical: Bool { size.isBar && (options.vertical ?? false) }
    var frameSize: CGSize { size.points(vertical: isVertical) }
    var background: WidgetBackground { WidgetBackground(rawValue: options.background ?? "") ?? .auto }
    var fitsContent: Bool { size.isBar && kind.canFitContent && (options.fitContent ?? false) }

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
        case .agents:
            w.options.hideWhenEmpty = true
            w.options.fitContent = true
        default:
            break
        }
        return w
    }
}

extension WidgetInstance {
    // A size this kind doesn't offer (e.g. from an older version) falls back to its default.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        kind = try c.decode(WidgetKind.self, forKey: .kind)
        let decoded = (try? c.decode(WidgetSize.self, forKey: .size)) ?? kind.sizes[0]
        size = kind.sizes.contains(decoded) ? decoded : kind.sizes[0]
        x = try c.decode(Double.self, forKey: .x)
        y = try c.decode(Double.self, forKey: .y)
        options = (try? c.decodeIfPresent(WidgetOptions.self, forKey: .options)) ?? WidgetOptions()
    }
}
