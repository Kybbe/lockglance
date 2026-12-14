import Foundation

/// `LockGlance --check`: runs every data source once and prints what it got, then exits.
/// Handy after a macOS update or when a widget stays empty. Prints no tokens or event titles.
@MainActor
enum SelfCheck {
    static func run() async {
        func line(_ name: String, _ text: String) { print(name.padding(toLength: 14, withPad: " ", startingAt: 0) + text) }
        let cfg = ConfigStore.shared.config

        line("SkyLight", SkyLight.shared.isAvailable ? "available" : "NOT available")
        line("Locked", LockMonitor.currentlyLocked() ? "yes" : "no")
        line("Lid", LockedDisplayKeeper.isLidClosed() ? "closed" : "open")
        line("Config", ConfigStore.fileURL.path + (ConfigStore.shared.isFirstRun ? " (not created yet)" : ""))

        let p = PowerSource.read()
        line("Battery", p.hasBattery ? "\(p.percent)% \(p.charging ? "charging" : p.onAC ? "on AC" : "on battery")" : "none")

        let sampler = SystemSampler()
        _ = sampler.sample()
        try? await Task.sleep(for: .seconds(1))
        let s = sampler.sample()
        line("System", "cpu \(Int(s.cpu * 100))% · mem \(Int(s.memory * 100))% · disk \(Int(s.disk * 100))% · ↓\(Fmt.bytesPerSec(s.rxPerSec))")

        let hid = DeviceSource.hidDevices()
        let audio = await DeviceSource.bluetoothAudio()
        line("Devices", (hid + audio).isEmpty ? "none connected" : (hid + audio).map { "\($0.name) \($0.percent)%" }.joined(separator: ", "))

        let place = cfg.location ?? Place(name: "Stockholm", region: nil, latitude: 59.33, longitude: 18.07, timeZone: "Europe/Stockholm")
        do {
            let w = try await WeatherService.fetch(place, celsius: cfg.celsius)
            let rain = RainBarWidget.analyse(w, hours: 6, celsius: cfg.celsius)
            line("Weather", "\(place.name): \(Int(w.temp.rounded()))° \(WeatherCode.text(w.code)), \(w.slots.count) rain slots · \(rain.summary)")
        } catch { line("Weather", "FAILED: \(error.localizedDescription)") }

        let day = Solar.day(containing: Date(), latitude: place.latitude, longitude: place.longitude)
        line("Sun", "rise \(day.sunrise.map { Fmt.time($0) } ?? "—") · set \(day.sunset.map { Fmt.time($0) } ?? "—")")

        do {
            let q = try await StockService.fetch("AAPL", range: .day)
            line("Stocks", "\(q.symbol) \(Fmt.price(q.price)) \(Fmt.percent(q.changePercent)) · \(q.points.count) points")
        } catch { line("Stocks", "FAILED: \(error.localizedDescription)") }

        let cal = CalendarSource()
        line("Calendar", cal.hasAccess ? "\(cal.events(calendarIDs: cfg.calendarIDs).count) events in range" : "no access (allow in Settings)")
        line("Photos", PhotoLibrary.hasAccess ? "access granted" : "no access")

        for player in NowPlayingService.players {
            let running = NowPlayingService.isRunning(player.bundleID)
            line(player.name, running ? "running, automation \(NowPlayingService.access(player.bundleID, ask: false))" : "not running")
        }
        if let np = NowPlayingService.current() { line("Now playing", "\(np.player): \(np.isPlaying ? "playing" : "paused")") }

        let tracker = AgentTracker()
        tracker.begin(dir: cfg.agentsDir)
        line("Agents", tracker.directoryExists ? tracker.list.map { "\($0.agentName) \($0.state.label)" }.joined(separator: ", ").ifEmpty("none active") : "folder not found: \(cfg.agentsDir)")

        if cfg.claudeUsage {
            do {
                let u = try await ClaudeUsageService.fetch()
                line("Claude usage", "5h \(Int(u.fiveHour?.percent ?? 0))% · week \(Int(u.sevenDay?.percent ?? 0))%")
            } catch { line("Claude usage", "FAILED: \(error.localizedDescription)") }
        }
    }
}

extension String {
    func ifEmpty(_ fallback: String) -> String { isEmpty ? fallback : self }
}
