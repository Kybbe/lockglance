import SwiftUI
import AppKit

struct WidgetInspector: View {
    @Binding var widget: WidgetInstance
    let onRemove: () -> Void
    let onDuplicate: () -> Void
    @EnvironmentObject var store: ConfigStore

    var body: some View {
        Form {
            Section {
                HStack(spacing: 10) {
                    Image(systemName: widget.kind.symbol).font(.title2).frame(width: 30)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(widget.kind.title).font(.headline)
                        Text(widget.kind.summary).font(.caption).foregroundStyle(.secondary)
                    }
                }
                Picker("Size", selection: $widget.size) {
                    ForEach(widget.kind.sizes) { Text($0.label).tag($0) }
                }
                if widget.size.isBar {
                    Picker("Direction", selection: bool(\.vertical, default: false)) {
                        Text("Horizontal").tag(false)
                        Text("Vertical").tag(true)
                    }
                    .pickerStyle(.segmented)
                    if widget.kind.canFitContent {
                        Toggle("Fit to content", isOn: bool(\.fitContent, default: false))
                    }
                }
                Picker("Background", selection: Binding(get: { widget.background }, set: {
                    widget.options.background = $0 == .auto ? nil : $0.rawValue
                })) {
                    ForEach(WidgetBackground.allCases) { b in
                        Text(b == .auto ? "Default (\(store.config.glass.label))" : b.label).tag(b)
                    }
                }
                if !widget.kind.styles.isEmpty {
                    Picker("Style", selection: Binding(get: { widget.style }, set: { widget.options.style = $0 })) {
                        ForEach(widget.kind.styles) { Text($0.label).tag($0.id) }
                    }
                }
                if widget.kind.needsLocation && store.config.location == nil {
                    Label("Set a location under General.", systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
                }
            }

            kindSection

            Section {
                HStack {
                    Button("Duplicate", action: onDuplicate)
                    Button("Bring to Front") {
                        if let i = store.config.widgets.firstIndex(where: { $0.id == widget.id }) {
                            let w = store.config.widgets.remove(at: i)
                            store.config.widgets.append(w)
                        }
                    }
                    Spacer()
                    Button("Remove", role: .destructive, action: onRemove)
                }
            }
        }
        .formStyle(.grouped)
    }

    private func bool(_ kp: WritableKeyPath<WidgetOptions, Bool?>, default d: Bool) -> Binding<Bool> {
        Binding(get: { widget.options[keyPath: kp] ?? d }, set: { widget.options[keyPath: kp] = $0 })
    }

    @ViewBuilder private var kindSection: some View {
        switch widget.kind {
        case .clock:
            Section { Toggle("Show seconds", isOn: bool(\.showSeconds, default: false)) }
        case .worldClock:
            Section("Cities") {
                ForEach(widget.options.cities ?? []) { c in
                    HStack {
                        Text(c.displayName).lineLimit(1)
                        Spacer()
                        Text(c.timeZone).font(.caption).foregroundStyle(.secondary)
                        Button { widget.options.cities?.removeAll { $0.id == c.id } } label: { Image(systemName: "minus.circle.fill") }
                            .buttonStyle(.borderless).foregroundStyle(.red)
                    }
                }
                CitySearch(prompt: "Add a city") { place in
                    var list = widget.options.cities ?? []
                    if !list.contains(place) { list.append(place) }
                    widget.options.cities = list
                }
            }
        case .calendar:
            Section {
                Toggle("Hide event titles (show “Busy”)", isOn: bool(\.hideTitles, default: false))
                Toggle("Include all-day events", isOn: bool(\.includeAllDay, default: true))
            } footer: { Text("Choose which calendars are used under General.") }
        case .nextEvent:
            Section {
                Toggle("Show event title", isOn: bool(\.showTitles, default: false))
                Toggle("Include all-day events", isOn: bool(\.includeAllDay, default: false))
                Toggle("Hide when nothing is coming up", isOn: bool(\.hideWhenEmpty, default: true))
            } footer: { Text("Without the title only the time is shown. A 1-tile bar has no room for the title unless it fits to content.") }
        case .photos:
            PhotoOptions(widget: $widget)
        case .nowPlaying:
            Section {
                Toggle("Hide when nothing is playing", isOn: bool(\.hideWhenEmpty, default: false))
            } footer: { Text("Reads Music and Spotify. Allow access under General.") }
        case .rainBar:
            Section {
                Picker("Look ahead", selection: Binding(get: { widget.options.hours ?? 6 }, set: { widget.options.hours = $0 })) {
                    Text("2 hours").tag(2); Text("6 hours").tag(6); Text("12 hours").tag(12)
                }
                Toggle("Hide when no rain is coming", isOn: bool(\.hideWhenEmpty, default: false))
            } footer: { Text("15-minute precipitation from Open-Meteo for your location.") }
        case .tickerBar:
            Section("Symbols") {
                SymbolsField(symbols: Binding(get: { widget.options.symbols ?? [] }, set: { widget.options.symbols = $0 }))
            }
        case .stockChart:
            Section {
                if widget.style == "watchlist" {
                    SymbolsField(symbols: Binding(get: { widget.options.symbols ?? [] }, set: { widget.options.symbols = $0 }))
                } else {
                    SymbolsField(symbols: Binding(get: { [widget.options.symbol ?? ""].filter { !$0.isEmpty } },
                                                  set: { widget.options.symbol = $0.first }), single: true)
                    Picker("Range", selection: Binding(get: { widget.options.chartRange ?? "1d" }, set: { widget.options.chartRange = $0 })) {
                        ForEach(ChartRange.allCases) { Text($0.label).tag($0.rawValue) }
                    }
                }
            } footer: { Text("Yahoo Finance tickers, e.g. AAPL, VOLV-B.ST, ^GSPC, EURUSD=X, BTC-USD. Refreshed every 5 minutes while shown.") }
        case .agents:
            Section {
                Toggle("Show chat titles", isOn: bool(\.showTitles, default: false))
                Toggle("Hide when no agents are running", isOn: bool(\.hideWhenEmpty, default: false))
            } footer: {
                Text("Shows working, needs you, done or failed. Hidden while no chat was running when you locked and none started since; a chat that finishes while locked stays as a ✓. Never folders or links.")
            }
        case .devices:
            Section {
                Toggle("Hide when no devices are connected", isOn: bool(\.hideWhenEmpty, default: false))
            }
        default:
            EmptyView()
        }
    }
}

/// Comma- or space-separated ticker symbols, checked and upper-cased.
struct SymbolsField: View {
    @Binding var symbols: [String]
    var single = false
    @Local private var text = ""
    @Local private var invalid: [String] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            TextField(single ? "Symbol" : "Symbols", text: $text, prompt: Text(single ? "AAPL" : "AAPL, MSFT, ^GSPC"))
                .onSubmit(commit)
                .onAppear { text = symbols.joined(separator: ", ") }
            if !invalid.isEmpty {
                Text("Ignored: \(invalid.joined(separator: ", "))").font(.caption).foregroundStyle(.orange)
            }
            Button("Apply", action: commit).controlSize(.small)
        }
    }

    private func commit() {
        let parts = text.split(whereSeparator: { $0 == "," || $0 == " " || $0 == "\n" }).map(String.init)
        invalid = parts.filter { !StockService.isValid($0) }
        var list = StockService.normalize(parts)
        if single { list = Array(list.prefix(1)) }
        symbols = list
        text = list.joined(separator: ", ")
    }
}

struct PhotoOptions: View {
    @Binding var widget: WidgetInstance
    @Local private var albums: [(id: String, name: String)] = []
    @Local private var access = PhotoLibrary.hasAccess

    private var source: Binding<PhotoSource> {
        Binding(get: { widget.options.photoSource ?? PhotoSource() }, set: { widget.options.photoSource = $0 })
    }

    var body: some View {
        Section("Photos") {
            Picker("Source", selection: source.kind) {
                ForEach(PhotoSourceKind.allCases) { Text($0.label).tag($0) }
            }
            switch source.wrappedValue.kind {
            case .favorites, .album:
                if !access {
                    Button("Allow Photos Access") {
                        Task { access = await PhotoLibrary.requestAccess(); albums = PhotoLibrary.albums() }
                    }
                } else if source.wrappedValue.kind == .album {
                    Picker("Album", selection: Binding(get: { source.wrappedValue.albumID ?? "" }, set: { id in
                        source.wrappedValue.albumID = id
                        source.wrappedValue.albumName = albums.first { $0.id == id }?.name
                    })) {
                        Text("Choose…").tag("")
                        ForEach(albums, id: \.id) { Text($0.name).tag($0.id) }
                    }
                }
            case .folder:
                HStack {
                    Text(source.wrappedValue.folderPath.map { ($0 as NSString).abbreviatingWithTildeInPath } ?? "No folder")
                        .lineLimit(1).truncationMode(.middle).foregroundStyle(.secondary)
                    Spacer()
                    Button("Choose…") {
                        let p = NSOpenPanel()
                        p.canChooseDirectories = true
                        p.canChooseFiles = false
                        p.allowsMultipleSelection = false
                        if p.runModal() == .OK, let url = p.url { source.wrappedValue.folderPath = url.path }
                    }
                }
            }
            Stepper("Change every \(widget.options.photoMinutes ?? 10) min",
                    value: Binding(get: { widget.options.photoMinutes ?? 10 }, set: { widget.options.photoMinutes = $0 }),
                    in: 1...240)
        }
        .onAppear { albums = PhotoLibrary.albums() }
    }
}

/// Searches Open-Meteo's geocoder and hands back the chosen place.
struct CitySearch: View {
    let prompt: String
    let onPick: (Place) -> Void
    @Local private var query = ""
    @Local private var results: [Place] = []
    @Local private var searching = false
    @Local private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                TextField(prompt, text: $query).onSubmit(search)
                if searching { ProgressView().controlSize(.small) }
                Button("Search", action: search).disabled(query.trimmingCharacters(in: .whitespaces).count < 2)
            }
            if let error { Text(error).font(.caption).foregroundStyle(.red) }
            ForEach(results) { p in
                Button {
                    onPick(p)
                    results = []
                    query = ""
                } label: {
                    HStack {
                        Text(p.displayName).lineLimit(1)
                        Spacer()
                        Text(p.timeZone).font(.caption).foregroundStyle(.secondary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func search() {
        searching = true
        error = nil
        Task {
            do {
                results = try await Geocoder.search(query)
                if results.isEmpty { error = "No places found" }
            } catch {
                self.error = error.localizedDescription
            }
            searching = false
        }
    }
}
