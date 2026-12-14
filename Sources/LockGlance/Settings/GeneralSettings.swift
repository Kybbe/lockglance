import SwiftUI
import EventKit
import ServiceManagement

struct GeneralSettings: View {
    @EnvironmentObject var store: ConfigStore
    @EnvironmentObject var hub: DataHub
    @Local private var refresh = 0
    @Local private var calendars: [EKCalendar] = []
    @Local private var playerAccess: [String: NowPlayingService.Access] = [:]
    @Local private var loginEnabled = SMAppService.mainApp.status == .enabled

    var body: some View {
        Form {
            Section("Lock screen") {
                Picker("Show on", selection: $store.config.displays) {
                    ForEach(DisplayMode.allCases) { Text($0.label).tag($0) }
                }
                Picker("Glass", selection: $store.config.glass) {
                    ForEach(GlassStyle.allCases) { Text($0.label).tag($0) }
                }
                if store.config.glass == .tinted {
                    ColorPicker("Tint", selection: Binding(get: { store.config.tint.color }, set: { store.config.tint = RGBA($0) }))
                }
                if !SkyLight.shared.isAvailable {
                    Label("This macOS doesn't offer the lock-screen API LockGlance uses.", systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.orange)
                }
            }

            Section {
                Picker("Keep display on", selection: $store.config.lockedDisplayMinutes) {
                    ForEach(LockedDisplayOption.choices, id: \.minutes) { choice in
                        Text(choice.label).tag(choice.minutes)
                    }
                }
                if store.config.lockedDisplayMinutes != LockedDisplayOption.systemDefault {
                    Toggle("Also on battery", isOn: $store.config.lockedDisplayOnBattery)
                }
                Toggle("Keep on while agents are working", isOn: $store.config.lockedDisplayWhileAgentsWork)
            } header: {
                Text("Display while locked")
            } footer: {
                Text("Counts from when the Mac locks, or from when you wake the display while it's locked. Only applies while the Mac is locked: the time until it locks still follows System Settings. Never with the lid closed; closing the lid still puts the Mac to sleep.")
            }

            Section {
                if let p = store.config.location {
                    HStack {
                        Label(p.displayName, systemImage: "location.fill").lineLimit(1)
                        Spacer()
                        Button("Clear") { store.config.location = nil }.controlSize(.small)
                    }
                }
                CitySearch(prompt: store.config.location == nil ? "Search for your city" : "Change city") { store.config.location = $0 }
                Toggle("Celsius and millimetres", isOn: $store.config.celsius)
            } header: {
                Text("Location")
            } footer: {
                Text("Used for weather, rain and the day bar. Only these coordinates are sent to Open-Meteo; Location Services aren't used.")
            }

            Section("Calendars") {
                if hub.calendar.hasAccess {
                    ForEach(calendars, id: \.calendarIdentifier) { c in
                        Toggle(isOn: calendarBinding(c.calendarIdentifier)) {
                            HStack(spacing: 6) {
                                Circle().fill(Color(cgColor: c.cgColor)).frame(width: 9, height: 9)
                                Text(c.title)
                                Text(c.source.title).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                } else {
                    permissionRow("Calendar", status: hub.calendar.status == .denied ? "Denied in System Settings" : "Not allowed yet") {
                        Task {
                            _ = await hub.calendar.requestAccess()
                            calendars = hub.calendar.calendars()
                            hub.refreshEvents()
                            refresh += 1
                        }
                    }
                }
            }

            Section {
                ForEach(NowPlayingService.players, id: \.bundleID) { p in
                    let a = playerAccess[p.bundleID]
                    HStack {
                        Text(p.name)
                        Spacer()
                        switch a {
                        case .granted: Label("Allowed", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                        case .denied: Text("Denied in System Settings").foregroundStyle(.secondary)
                        case .notRunning: Text("Open \(p.name) to allow").foregroundStyle(.secondary)
                        default:
                            Button("Allow") {
                                Task.detached {
                                    let r = NowPlayingService.access(p.bundleID, ask: true)
                                    await MainActor.run { playerAccess[p.bundleID] = r }
                                }
                            }
                        }
                    }
                }
                permissionRow("Photos", status: PhotoLibrary.hasAccess ? nil : "Not allowed yet") {
                    Task { _ = await PhotoLibrary.requestAccess(); refresh += 1 }
                }
            } header: {
                Text("Music, Spotify and Photos")
            } footer: {
                Text("macOS asks once per app. Allow these here: prompts can't be answered while the Mac is locked.")
            }

            Section {
                HStack {
                    Text("Session folder")
                    TextField("", text: $store.config.agentsDir).multilineTextAlignment(.trailing)
                }
                LabeledContent("Status", value: hub.agentsDirFound ? "Found · \(hub.agents.count) followed" : "Folder not found")
                Toggle("Claude usage limits", isOn: $store.config.claudeUsage)
                if store.config.claudeUsage {
                    LabeledContent("Usage", value: hub.usage.map { "5h \(Int($0.fiveHour?.percent ?? 0))% · week \(Int($0.sevenDay?.percent ?? 0))%" } ?? (hub.usageError ?? "Not loaded yet"))
                    if let problem = hub.usageProblem {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(problem.advice).font(.caption).foregroundStyle(.secondary)
                            if problem == .cliMissing {
                                Link("Install Claude Code…", destination: ClaudeUsageService.LoginProblem.installURL)
                            }
                            Button("Check again") { Task { await hub.refreshUsage() } }
                        }
                    }
                }
            } header: {
                Text("Coding agents")
            } footer: {
                Text("Agent status comes from one JSON file per chat in this folder, written by your agent hooks or plugins (format in the README). Usage is read with the Claude Code login in your keychain and only sent to api.anthropic.com.")
            }

            Section {
                Toggle("Show in Dock", isOn: $store.config.showInDock)
                Toggle("Show menu bar icon", isOn: $store.config.showMenuBarIcon)
                if !store.config.showMenuBarIcon {
                    Text("Open LockGlance again (\(store.config.showInDock ? "Dock, " : "")Applications or Spotlight) to get back to Settings.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Toggle("Launch at login", isOn: $loginEnabled)
                    .onChange(of: loginEnabled) { _, on in
                        do {
                            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
                        } catch {
                            loginEnabled = SMAppService.mainApp.status == .enabled
                        }
                    }
                LabeledContent("Settings file", value: (ConfigStore.fileURL.path as NSString).abbreviatingWithTildeInPath)
            }
        }
        .formStyle(.grouped)
        .id(refresh)
        .onAppear(perform: load)
    }

    private func load() {
        calendars = hub.calendar.calendars()
        for p in NowPlayingService.players {
            let bundleID = p.bundleID
            Task.detached {
                let a = NowPlayingService.access(bundleID, ask: false)
                await MainActor.run { playerAccess[bundleID] = a }
            }
        }
    }

    private func calendarBinding(_ id: String) -> Binding<Bool> {
        Binding(
            get: { store.config.calendarIDs?.contains(id) ?? true },
            set: { on in
                var ids = store.config.calendarIDs ?? calendars.map(\.calendarIdentifier)
                if on { if !ids.contains(id) { ids.append(id) } } else { ids.removeAll { $0 == id } }
                store.config.calendarIDs = ids.count == calendars.count ? nil : ids
                hub.refreshEvents()
            }
        )
    }

    @ViewBuilder private func permissionRow(_ name: String, status: String?, request: @escaping () -> Void) -> some View {
        HStack {
            Text(name)
            Spacer()
            if let status {
                Text(status).foregroundStyle(.secondary)
                Button("Allow", action: request)
            } else {
                Label("Allowed", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
            }
        }
    }
}
