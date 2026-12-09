import Foundation
import AppKit
import Combine

/// Holds the latest data for every widget and runs the refresh loops, but only while something is shown:
/// the lock screen, the preview or the settings window. With nothing shown, nothing runs.
@MainActor
final class DataHub: ObservableObject {
    static let shared = DataHub()

    @Published var weather: WeatherData?
    @Published var weatherError: String?
    @Published var quotes: [String: Quote] = [:]          // "SYMBOL|range"
    @Published var events: [CalEvent] = []
    @Published var photos: [UUID: NSImage] = [:]
    @Published var nowPlaying: NowPlayingInfo?
    @Published var artwork: NSImage?
    @Published var power: PowerInfo?
    @Published var system: SystemInfo?
    @Published var devices: [DeviceBattery] = []
    @Published var agents: [AgentSession] = []
    @Published var agentsDirFound = false
    @Published var usage: ClaudeUsage?
    @Published var usageError: String?
    @Published var usageProblem: ClaudeUsageService.LoginProblem?

    let calendar = CalendarSource()
    private let sampler = SystemSampler()
    private let tracker = AgentTracker()
    private var hidDevices: [DeviceBattery] = []
    private var audioDevices: [DeviceBattery] = []
    private var artworkKey: String?

    private struct PhotoState { var items: [PhotoItem]; var index: Int; var changed: Date; var sourceKey: String }
    private var photoState: [UUID: PhotoState] = [:]

    private var consumers = 0
    private var paused = false
    private var tasks: [Task<Void, Never>] = []
    private var configSub: AnyCancellable?

    private var config: AppConfig { ConfigStore.shared.config }

    private init() {
        // Restart the loops when the layout or settings change, so new widgets get data right away.
        configSub = ConfigStore.shared.$config
            .debounce(for: .seconds(0.8), scheduler: RunLoop.main)
            .sink { [weak self] _ in self?.restart() }
    }

    // MARK: Lifecycle

    /// Something started showing widgets. `lock` resets the agent list to what's running at this moment.
    func acquire(lock: Bool) {
        if lock || consumers == 0 { tracker.begin(dir: config.agentsDir) }
        consumers += 1
        if consumers == 1 { startAll() }
    }

    func release() {
        consumers = max(0, consumers - 1)
        if consumers == 0 { stopAll() }
    }

    /// The display went to sleep: nobody can see the widgets, so stop working until it wakes.
    func setPaused(_ value: Bool) {
        guard value != paused else { return }
        paused = value
        if paused { stopAll() } else if consumers > 0 { startAll() }
    }

    private func restart() {
        guard consumers > 0, !paused else { return }
        stopAll()
        startAll()
    }

    private func stopAll() {
        tasks.forEach { $0.cancel() }
        tasks = []
    }

    private var lastRun: [String: (at: Date, signature: String)] = [:]

    /// Runs `body` every `seconds` while active. Restarting (after a layout change, a lock or a wake) doesn't
    /// fetch again early unless the inputs (`signature`) changed, so dragging widgets around doesn't hammer
    /// the weather, stock or usage servers.
    private func every(_ key: String, _ seconds: Double, signature: String = "", _ body: @escaping @MainActor () async -> Void) {
        tasks.append(Task { @MainActor in
            if let last = lastRun[key], last.signature == signature {
                let wait = seconds - Date().timeIntervalSince(last.at)
                if wait > 0 { try? await Task.sleep(for: .seconds(wait)) }
            }
            while !Task.isCancelled {
                let started = Date()
                await body()
                // A run cut short by a restart doesn't count, so the next start fetches again right away.
                guard !Task.isCancelled else { break }
                lastRun[key] = (started, signature)
                try? await Task.sleep(for: .seconds(seconds))
            }
        })
    }

    private func startAll() {
        guard tasks.isEmpty, !paused else { return }
        let widgets = config.widgets
        let kinds = Set(widgets.map(\.kind))

        if !kinds.isDisjoint(with: [.weather, .rainBar]) {
            let sig = "\(config.location?.id ?? "")|\(config.celsius)"
            every("weather", 15 * 60, signature: sig) { await self.refreshWeather() }
        }
        if !kinds.isDisjoint(with: [.tickerBar, .stockChart]) {
            every("quotes", 5 * 60, signature: wantedQuotes().sorted().joined(separator: ",")) { await self.refreshQuotes() }
        }
        if !kinds.isDisjoint(with: [.calendar, .nextEvent]) {
            every("events", 5 * 60, signature: (config.calendarIDs ?? []).joined(separator: ",")) { self.refreshEvents() }
        }
        if kinds.contains(.photos) {
            every("photos", 30) { await self.refreshPhotos() }
        }
        if kinds.contains(.nowPlaying) {
            every("nowPlaying", 4) { await self.refreshNowPlaying() }
        }
        if kinds.contains(.battery) {
            every("battery", 60) { self.power = PowerSource.read() }
        }
        if kinds.contains(.system) {
            every("system", 3) { self.system = self.sampler.sample() }
        }
        if kinds.contains(.devices) {
            every("hid", 60) { self.hidDevices = DeviceSource.hidDevices(); self.mergeDevices() }
            every("audio", 5 * 60) { self.audioDevices = await DeviceSource.bluetoothAudio(); self.mergeDevices() }
        }
        if kinds.contains(.agents) {
            every("agents", 2, signature: config.agentsDir) { self.refreshAgents() }
        }
        if kinds.contains(.claudeUsage), config.claudeUsage {
            every("usage", 10 * 60) { await self.refreshUsage() }
        }
    }

    // MARK: Refreshers

    func refreshWeather() async {
        guard let place = config.location else { weatherError = "Set a location in Settings"; return }
        do {
            weather = try await WeatherService.fetch(place, celsius: config.celsius)
            weatherError = nil
        } catch {
            if Self.isCancellation(error) { return }
            weatherError = error.localizedDescription
        }
    }

    func refreshQuotes() async {
        let wanted = wantedQuotes()
        await withTaskGroup(of: (String, Quote?).self) { group in
            for key in wanted {
                let parts = key.split(separator: "|").map(String.init)
                let range = ChartRange(rawValue: parts[1]) ?? .day
                group.addTask { (key, try? await StockService.fetch(parts[0], range: range)) }
            }
            for await (key, q) in group {
                if let q { quotes[key] = q }
            }
        }
    }

    /// "SYMBOL|range" for every quote some widget shows.
    private func wantedQuotes() -> Set<String> {
        var wanted = Set<String>()
        for w in config.widgets {
            switch w.kind {
            case .tickerBar:
                StockService.normalize(w.options.symbols ?? []).forEach { wanted.insert("\($0)|1d") }
            case .stockChart:
                if w.style == "watchlist" {
                    StockService.normalize(w.options.symbols ?? []).forEach { wanted.insert("\($0)|1d") }
                } else if let s = StockService.normalize([w.options.symbol ?? ""]).first {
                    wanted.insert("\(s)|\(w.options.chartRange ?? "1d")")
                }
            default: break
            }
        }
        return wanted
    }

    func refreshEvents() {
        events = calendar.events(calendarIDs: config.calendarIDs)
    }

    func refreshPhotos() async {
        let now = Date()
        for w in config.widgets where w.kind == .photos {
            let source = w.options.photoSource ?? PhotoSource()
            let minutes = Double(max(1, w.options.photoMinutes ?? 10))
            var st = photoState[w.id]
            if st == nil || st!.sourceKey != source.cacheKey {
                let items = PhotoLibrary.items(for: source).shuffled()
                st = PhotoState(items: items, index: 0, changed: .distantPast, sourceKey: source.cacheKey)
            }
            guard var s = st, !s.items.isEmpty else { photoState[w.id] = st; photos[w.id] = nil; continue }
            if photos[w.id] == nil || now.timeIntervalSince(s.changed) >= minutes * 60 {
                if s.changed != .distantPast { s.index = (s.index + 1) % s.items.count }
                s.changed = now
                photoState[w.id] = s
                if let img = await PhotoLibrary.image(s.items[s.index]) { photos[w.id] = img }
            } else {
                photoState[w.id] = s
            }
        }
    }

    func refreshNowPlaying() async {
        let info = NowPlayingService.current()
        if info != nowPlaying { nowPlaying = info }
        guard let info else { artwork = nil; artworkKey = nil; return }
        if info.trackKey != artworkKey {
            artworkKey = info.trackKey
            artwork = await NowPlayingService.artwork(for: info)
        }
    }

    private func mergeDevices() {
        var seen = Set<String>()
        devices = (audioDevices + hidDevices).filter { seen.insert($0.name).inserted }
            .sorted { $0.name.localizedCompare($1.name) == .orderedAscending }
    }

    func refreshAgents() {
        tracker.scan(dir: config.agentsDir)
        agentsDirFound = tracker.directoryExists
        let list = tracker.list
        if list != agents { agents = list }
    }

    /// A request stopped because its loop was restarted: not worth showing, the next run fetches again.
    private static func isCancellation(_ error: Error) -> Bool {
        error is CancellationError || (error as? URLError)?.code == .cancelled || Task.isCancelled
    }

    func refreshUsage() async {
        do {
            usage = try await ClaudeUsageService.fetch()
            usageError = nil
            usageProblem = nil
        } catch {
            if Self.isCancellation(error) { return }
            usageError = error.localizedDescription
            usageProblem = error as? ClaudeUsageService.LoginProblem
        }
    }
}
