import Foundation
import SwiftUI
import Combine

struct Place: Codable, Hashable, Identifiable {
    var name: String
    var region: String?
    var latitude: Double
    var longitude: Double
    var timeZone: String

    var id: String { "\(name)|\(latitude)|\(longitude)" }
    var tz: TimeZone { TimeZone(identifier: timeZone) ?? .current }
    var displayName: String { [name, region].compactMap { $0 }.joined(separator: ", ") }

    static let defaultCities: [Place] = [
        Place(name: "New York", region: "United States", latitude: 40.71, longitude: -74.01, timeZone: "America/New_York"),
        Place(name: "London", region: "United Kingdom", latitude: 51.51, longitude: -0.13, timeZone: "Europe/London"),
        Place(name: "Tokyo", region: "Japan", latitude: 35.69, longitude: 139.69, timeZone: "Asia/Tokyo"),
    ]
}

enum GlassStyle: String, Codable, CaseIterable, Identifiable {
    case frosted, clear, tinted, none
    var id: String { rawValue }
    var label: String { self == .none ? "No background" : rawValue.capitalized }
}

enum DisplayMode: String, Codable, CaseIterable, Identifiable {
    case main, all
    var id: String { rawValue }
    var label: String { self == .main ? "Main display" : "All displays" }
}

struct RGBA: Codable, Hashable {
    var r: Double, g: Double, b: Double, a: Double
    var color: Color { Color(.sRGB, red: r, green: g, blue: b, opacity: a) }
    init(r: Double, g: Double, b: Double, a: Double) { self.r = r; self.g = g; self.b = b; self.a = a }
    init(_ color: Color) {
        let c = NSColor(color).usingColorSpace(.sRGB) ?? .systemBlue
        self.init(r: Double(c.redComponent), g: Double(c.greenComponent), b: Double(c.blueComponent), a: Double(c.alphaComponent))
    }
}

struct AppConfig: Codable {
    var enabled = true
    var widgets: [WidgetInstance] = AppConfig.defaultWidgets
    var location: Place?
    var celsius = Locale.current.measurementSystem != .us
    var glass: GlassStyle = .frosted
    var tint = RGBA(r: 0.15, g: 0.3, b: 0.75, a: 0.35)
    var displays: DisplayMode = .main
    var claudeUsage = true
    var agentsDir = "~/.claude/cues/sessions"
    /// nil means every calendar.
    var calendarIDs: [String]?
    var showInDock = false
    var showMenuBarIcon = true
    /// How long the display stays on once locked: minutes, 0 for the system setting, -1 until unlocked.
    var lockedDisplayMinutes = 0
    var lockedDisplayOnBattery = false
    var lockedDisplayWhileAgentsWork = false

    init() {}

    static let defaultWidgets: [WidgetInstance] = [
        WidgetInstance.new(.nextEvent, x: 0.04, y: 0.08),
        { var w = WidgetInstance.new(.weather, x: 0.04, y: 0.15); w.size = .medium; return w }(),
        WidgetInstance.new(.nowPlaying, x: 0.04, y: 0.36),
        WidgetInstance.new(.agents, x: 0.74, y: 0.08),
        WidgetInstance.new(.claudeUsage, x: 0.74, y: 0.15),
        WidgetInstance.new(.dayBar, x: 0.04, y: 0.57),
    ]

    // Missing keys fall back to defaults, and widgets that no longer decode are dropped, so an
    // older or hand-edited config never resets everything.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = AppConfig()
        enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? d.enabled
        if let lossy = try? c.decodeIfPresent([Lossy<WidgetInstance>].self, forKey: .widgets) {
            widgets = lossy.compactMap(\.value)
        } else {
            widgets = d.widgets
        }
        location = try? c.decodeIfPresent(Place.self, forKey: .location)
        celsius = (try? c.decodeIfPresent(Bool.self, forKey: .celsius)) ?? d.celsius
        glass = (try? c.decodeIfPresent(GlassStyle.self, forKey: .glass)) ?? d.glass
        tint = (try? c.decodeIfPresent(RGBA.self, forKey: .tint)) ?? d.tint
        displays = (try? c.decodeIfPresent(DisplayMode.self, forKey: .displays)) ?? d.displays
        claudeUsage = (try? c.decodeIfPresent(Bool.self, forKey: .claudeUsage)) ?? d.claudeUsage
        agentsDir = (try? c.decodeIfPresent(String.self, forKey: .agentsDir)) ?? d.agentsDir
        calendarIDs = try? c.decodeIfPresent([String].self, forKey: .calendarIDs)
        showInDock = (try? c.decodeIfPresent(Bool.self, forKey: .showInDock)) ?? d.showInDock
        showMenuBarIcon = (try? c.decodeIfPresent(Bool.self, forKey: .showMenuBarIcon)) ?? d.showMenuBarIcon
        lockedDisplayMinutes = (try? c.decodeIfPresent(Int.self, forKey: .lockedDisplayMinutes)) ?? d.lockedDisplayMinutes
        lockedDisplayOnBattery = (try? c.decodeIfPresent(Bool.self, forKey: .lockedDisplayOnBattery)) ?? d.lockedDisplayOnBattery
        lockedDisplayWhileAgentsWork = (try? c.decodeIfPresent(Bool.self, forKey: .lockedDisplayWhileAgentsWork)) ?? d.lockedDisplayWhileAgentsWork
    }
}

private struct Lossy<T: Decodable>: Decodable {
    let value: T?
    init(from decoder: Decoder) throws { value = try? T(from: decoder) }
}

/// Loads and saves the config at ~/Library/Application Support/LockGlance/config.json (owner-only).
@MainActor
final class ConfigStore: ObservableObject {
    static let shared = ConfigStore()

    @Published var config: AppConfig {
        didSet { scheduleSave() }
    }
    private(set) var isFirstRun = false
    /// Off for the --render debug mode, which swaps in a throwaway layout.
    var persistenceEnabled = true
    private var saveWork: DispatchWorkItem?

    static var directory: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("LockGlance", isDirectory: true)
    }
    static var fileURL: URL { directory.appendingPathComponent("config.json") }

    private init() {
        if let data = try? Data(contentsOf: Self.fileURL),
           let cfg = try? JSONDecoder().decode(AppConfig.self, from: data) {
            config = cfg
        } else {
            config = AppConfig()
            isFirstRun = true
        }
    }

    private func scheduleSave() {
        saveWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.save() }
        saveWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: work)
    }

    func save() {
        guard persistenceEnabled else { return }
        let fm = FileManager.default
        do {
            try fm.createDirectory(at: Self.directory, withIntermediateDirectories: true,
                                   attributes: [.posixPermissions: 0o700])
            let enc = JSONEncoder()
            enc.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try enc.encode(config)
            try data.write(to: Self.fileURL, options: .atomic)
            try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: Self.fileURL.path)
        } catch {
            NSLog("LockGlance: couldn't save config: \(error)")
        }
    }

    func binding(for id: UUID) -> Binding<WidgetInstance>? {
        guard let w = config.widgets.first(where: { $0.id == id }) else { return nil }
        return Binding(
            get: { self.config.widgets.first(where: { $0.id == id }) ?? w },
            set: { new in
                if let i = self.config.widgets.firstIndex(where: { $0.id == id }) { self.config.widgets[i] = new }
            }
        )
    }
}
