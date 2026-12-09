import SwiftUI

// MARK: - Photos

struct PhotosWidget: View {
    let widget: WidgetInstance
    @EnvironmentObject var hub: DataHub

    var body: some View {
        if let img = hub.photos[widget.id] {
            GeometryReader { geo in
                Image(nsImage: img).resizable().aspectRatio(contentMode: .fill)
                    .frame(width: geo.size.width, height: geo.size.height).clipped()
            }
        } else {
            let src = widget.options.photoSource ?? PhotoSource()
            Placeholder(symbol: "photo.on.rectangle",
                        text: src.kind != .folder && !PhotoLibrary.hasAccess ? "Allow Photos access in Settings" : "No photos yet")
                .padding(12)
        }
    }
}

// MARK: - Now playing

struct NowPlayingWidget: View {
    let widget: WidgetInstance
    @EnvironmentObject var hub: DataHub

    var body: some View {
        if let np = hub.nowPlaying {
            if widget.isVertical {
                vertical(np)
            } else {
                switch widget.size {
                case .bar: shortBar(np)
                case .longBar: bar(np)
                case .small: small(np)
                default: card(np)
                }
            }
        } else {
            Placeholder(symbol: "music.note",
                        text: widget.isVertical ? "" : widget.size.isBar ? "Nothing playing" : "Nothing playing in Music or Spotify",
                        compact: widget.size.isBar)
        }
    }

    private func art(_ size: CGFloat, radius: CGFloat) -> some View {
        Group {
            if let a = hub.artwork {
                Image(nsImage: a).resizable().aspectRatio(contentMode: .fill)
            } else {
                ZStack {
                    LinearGradient(colors: [.pink.opacity(0.7), .purple.opacity(0.7)], startPoint: .topLeading, endPoint: .bottomTrailing)
                    Image(systemName: "music.note").font(.system(size: size * 0.4, weight: .semibold))
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
    }

    private func stateIcon(_ np: NowPlayingInfo) -> some View {
        Image(systemName: np.isPlaying ? "waveform" : "pause.fill")
            .font(.system(size: 12, weight: .bold))
            .foregroundStyle(np.isPlaying ? Color.up : Color.secondaryText)
    }

    private func progress(_ np: NowPlayingInfo) -> some View {
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            let pos = np.position(at: ctx.date)
            VStack(spacing: 3) {
                MeterBar(fraction: np.duration > 0 ? pos / np.duration : 0, color: .white, height: 4)
                HStack {
                    Text(timeString(pos)); Spacer(); Text("−" + timeString(max(0, np.duration - pos)))
                }
                .font(.system(size: 10, weight: .medium)).foregroundStyle(Color.tertiaryText).monospacedDigit()
            }
        }
    }

    private func timeString(_ s: Double) -> String {
        let t = Int(s)
        return String(format: "%d:%02d", t / 60, t % 60)
    }

    private func vertical(_ np: NowPlayingInfo) -> some View {
        VStack(spacing: 8) {
            art(40, radius: 9)
            stateIcon(np)
        }
    }

    private func shortBar(_ np: NowPlayingInfo) -> some View {
        HStack(spacing: 8) {
            art(30, radius: 7)
            Text(np.title).font(.system(size: 12, weight: .semibold)).lineLimit(1)
            Spacer(minLength: 0)
        }
        .padding(.leading, -8)
    }

    private func bar(_ np: NowPlayingInfo) -> some View {
        HStack(spacing: 10) {
            art(32, radius: 7)
            VStack(alignment: .leading, spacing: 0) {
                Text(np.title).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                Text(np.artist).font(.system(size: 11)).foregroundStyle(Color.secondaryText).lineLimit(1)
            }
            Spacer(minLength: 4)
            stateIcon(np)
        }
        .padding(.leading, -8)
    }

    private func small(_ np: NowPlayingInfo) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top) {
                art(64, radius: 10)
                Spacer()
                stateIcon(np)
            }
            Spacer(minLength: 0)
            Text(np.title).font(.system(size: 14, weight: .semibold)).lineLimit(1)
            Text(np.artist).font(.system(size: 12)).foregroundStyle(Color.secondaryText).lineLimit(1)
        }
    }

    private func card(_ np: NowPlayingInfo) -> some View {
        let large = widget.size == .large
        return HStack(spacing: 14) {
            art(large ? 136 : 128, radius: 14)
            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text(np.player.uppercased()).font(.system(size: 10, weight: .bold)).foregroundStyle(Color.tertiaryText)
                    Spacer()
                    stateIcon(np)
                }
                Spacer(minLength: 0)
                Text(np.title).font(.system(size: large ? 19 : 16, weight: .bold)).lineLimit(2)
                Text(np.artist).font(.system(size: 13, weight: .medium)).foregroundStyle(Color.secondaryText).lineLimit(1)
                if large {
                    Text(np.album).font(.system(size: 12)).foregroundStyle(Color.tertiaryText).lineLimit(1)
                }
                Spacer(minLength: 0)
                progress(np)
            }
        }
    }
}

// MARK: - Weather

struct WeatherWidget: View {
    let widget: WidgetInstance
    @EnvironmentObject var hub: DataHub
    @EnvironmentObject var store: ConfigStore

    var body: some View {
        if let w = hub.weather {
            if widget.isVertical {
                VStack(spacing: 4) { icon(w.code, w.isDay, size: 22); Text(deg(w.temp)).font(.rounded(17)) }
            } else {
                switch widget.size {
                case .mini: mini(w)
                case .bar, .longBar: bar(w)
                case .small: small(w)
                case .medium: medium(w)
                default: wide(w)
                }
            }
        } else {
            Placeholder(symbol: "cloud.sun", text: store.config.location == nil ? "Set a location in Settings" : (hub.weatherError ?? "Loading…"),
                        compact: widget.size.isBar || widget.size == .mini)
        }
    }

    private func deg(_ v: Double) -> String { "\(Int(v.rounded()))°" }

    private func icon(_ code: Int, _ isDay: Bool = true, size: CGFloat) -> some View {
        Image(systemName: WeatherCode.symbol(code, isDay: isDay)).symbolRenderingMode(.multicolor).font(.system(size: size))
    }

    private func mini(_ w: WeatherData) -> some View {
        VStack(spacing: 2) {
            icon(w.code, w.isDay, size: 22)
            Text(deg(w.temp)).font(.rounded(18))
        }
    }

    private func bar(_ w: WeatherData) -> some View {
        HStack(spacing: 7) {
            icon(w.code, w.isDay, size: 17)
            Text(deg(w.temp)).font(.rounded(18))
            Text("\(deg(w.high)) / \(deg(w.low))").font(.system(size: 12, weight: .medium)).foregroundStyle(Color.secondaryText)
        }
        .lineLimit(1)
    }

    private func header(_ w: WeatherData, big: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                Text(store.config.location?.name ?? "").font(.system(size: 14, weight: .semibold)).lineLimit(1)
                Image(systemName: "location.fill").font(.system(size: 9)).foregroundStyle(Color.secondaryText)
            }
            Text(deg(w.temp)).font(.rounded(big, .regular))
            Spacer(minLength: 0)
            icon(w.code, w.isDay, size: 18)
            Text(WeatherCode.text(w.code)).font(.system(size: 12, weight: .semibold)).lineLimit(1)
            Text("H:\(deg(w.high))  L:\(deg(w.low))").font(.system(size: 12, weight: .medium)).foregroundStyle(Color.secondaryText)
        }
    }

    private func small(_ w: WeatherData) -> some View {
        header(w, big: 42).frame(maxWidth: .infinity, alignment: .leading)
    }

    private func hourly(_ w: WeatherData, count: Int) -> some View {
        let now = Date()
        let hours = Array(w.hours.filter { $0.time > now.addingTimeInterval(-3600) }.prefix(count))
        return HStack(spacing: 0) {
            ForEach(Array(hours.enumerated()), id: \.offset) { i, h in
                VStack(spacing: 6) {
                    Text(i == 0 ? "Now" : h.time.formatted(.dateTime.hour())).font(.system(size: 11, weight: .semibold)).foregroundStyle(Color.secondaryText)
                    let isDay = DayBarWidget.isDay(h.time, store.config.location)
                    icon(h.code, isDay, size: 17).frame(height: 22)
                    if h.probability >= 30 {
                        Text("\(Int(h.probability))%").font(.system(size: 9, weight: .bold)).foregroundStyle(Color(red: 0.5, green: 0.8, blue: 1))
                    }
                    Text(deg(h.temp)).font(.system(size: 13, weight: .semibold))
                }
                .frame(maxWidth: .infinity)
            }
        }
    }

    private func medium(_ w: WeatherData) -> some View {
        HStack(spacing: 10) {
            header(w, big: 40).frame(width: 110, alignment: .leading)
            hourly(w, count: 5)
        }
    }

    private func wide(_ w: WeatherData) -> some View {
        HStack(spacing: 14) {
            header(w, big: 40).frame(width: 110, alignment: .leading)
            hourly(w, count: 5)
            Divider().overlay(Color.white.opacity(0.15))
            daily(w).frame(width: 150)
        }
    }

    private func daily(_ w: WeatherData) -> some View {
        let days = Array(w.days.prefix(5))
        let lo = days.map(\.low).min() ?? 0, hi = days.map(\.high).max() ?? 1
        return VStack(spacing: 0) {
            ForEach(Array(days.enumerated()), id: \.offset) { i, d in
                HStack(spacing: 6) {
                    Text(i == 0 ? "Today" : d.date.formatted(.dateTime.weekday(.abbreviated)))
                        .font(.system(size: 11, weight: .semibold)).frame(width: 38, alignment: .leading)
                    icon(d.code, size: 12).frame(width: 18)
                    Text(deg(d.low)).font(.system(size: 11)).foregroundStyle(Color.secondaryText).frame(width: 26, alignment: .trailing)
                    GeometryReader { g in
                        let span = max(hi - lo, 1)
                        Capsule().fill(Color.white.opacity(0.15))
                            .overlay(alignment: .leading) {
                                Capsule().fill(LinearGradient(colors: [.cyan, .yellow, .orange], startPoint: .leading, endPoint: .trailing))
                                    .frame(width: max(4, g.size.width * (d.high - d.low) / span))
                                    .offset(x: g.size.width * (d.low - lo) / span)
                            }
                    }
                    .frame(height: 4)
                    Text(deg(d.high)).font(.system(size: 11, weight: .semibold)).frame(width: 26, alignment: .trailing)
                }
                .frame(maxHeight: .infinity)
            }
        }
    }
}

extension DayBarWidget {
    /// Whether the sun is up at `date` (for day/night weather icons).
    static func isDay(_ date: Date, _ place: Place?) -> Bool {
        guard let place else { return true }
        return Solar.elevation(at: date, latitude: place.latitude, longitude: place.longitude) > -0.833
    }
}

// MARK: - Rain

struct RainBarWidget: View {
    let widget: WidgetInstance
    @EnvironmentObject var hub: DataHub
    @EnvironmentObject var store: ConfigStore

    struct Analysis {
        let rates: [(Date, Double)]  // per-hour intensity for each 15-minute slot
        let peak: Double
        let hasRain: Bool
        let summary: String
        let short: String
        let detail: String
        let unit: String
    }

    static func analyse(_ w: WeatherData, hours: Int, celsius: Bool) -> Analysis {
        let now = Date()
        let slots = w.slots.filter { $0.time.addingTimeInterval(15 * 60) > now }.prefix(hours * 4)
        let rates = slots.map { ($0.time, $0.mm * 4) }
        let threshold = celsius ? 0.1 : 0.004
        let unit = celsius ? "mm/h" : "in/h"
        let peak = rates.map(\.1).max() ?? 0
        let wet = rates.map { $0.1 >= threshold }
        let fmt: (Double) -> String = { v in v.formatted(.number.precision(.fractionLength(celsius ? 1 : 2))) }
        guard let first = wet.firstIndex(of: true) else {
            return Analysis(rates: rates, peak: peak, hasRain: false, summary: "No rain next \(hours) h", short: "Dry \(hours) h", detail: "", unit: unit)
        }
        let start = rates[first].0
        let summary: String, short: String
        if first == 0 {
            short = "Rain now"
            if let dry = wet.dropFirst().firstIndex(of: false) {
                summary = "Rain now · stops ~\(Fmt.time(rates[dry].0))"
            } else {
                summary = "Rain for the next \(hours) h"
            }
        } else {
            short = "Rain \(Fmt.time(start))"
            summary = "Rain from \(Fmt.time(start)) · \(Fmt.relative(start.timeIntervalSince(now)))"
        }
        let prob = Int(w.probability(at: start))
        let detail = "Up to \(fmt(peak)) \(unit)" + (prob > 0 ? " · \(prob)% chance" : "")
        return Analysis(rates: rates, peak: peak, hasRain: true, summary: summary, short: short, detail: detail, unit: unit)
    }

    private static func color(_ rate: Double, _ celsius: Bool) -> Color {
        let mm = celsius ? rate : rate * 25.4
        if mm >= 4 { return Color(red: 0.25, green: 0.45, blue: 1) }
        if mm >= 1 { return Color(red: 0.35, green: 0.65, blue: 1) }
        return Color(red: 0.55, green: 0.82, blue: 1)
    }

    private var scale: Double { store.config.celsius ? 2 : 0.08 }

    var body: some View {
        let hours = widget.options.hours ?? 6
        if let w = hub.weather {
            TimelineView(.everyMinute) { _ in
                let a = Self.analyse(w, hours: hours, celsius: store.config.celsius)
                let icon = Image(systemName: a.hasRain ? "cloud.rain.fill" : "cloud.fill").symbolRenderingMode(.multicolor)
                if widget.isVertical {
                    VStack(spacing: 6) {
                        icon.font(.system(size: 15))
                        Text("Now").font(.system(size: 9, weight: .semibold)).foregroundStyle(Color.tertiaryText)
                        verticalBars(a)
                        Text(a.rates.last.map { Fmt.time($0.0.addingTimeInterval(15 * 60)) } ?? "")
                            .font(.system(size: 9, weight: .semibold)).foregroundStyle(Color.tertiaryText).lineLimit(1).minimumScaleFactor(0.7)
                    }
                } else if widget.size == .bar {
                    HStack(spacing: 7) {
                        icon.font(.system(size: 15))
                        Text(a.short).font(.system(size: 13, weight: .semibold)).lineLimit(1).fixedSize()
                        if a.hasRain { bars(a).frame(height: 20) } else { Spacer(minLength: 0) }
                    }
                } else if widget.size == .longBar {
                    HStack(spacing: 10) {
                        icon.font(.system(size: 16))
                        Text(a.summary).font(.system(size: 13, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8)
                        Spacer(minLength: 0)
                        if a.hasRain { bars(a).frame(width: 80, height: 22) }
                    }
                } else {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 6) {
                            icon
                            Text(a.summary).font(.system(size: 14, weight: .semibold)).lineLimit(1)
                        }
                        Text(a.hasRain ? a.detail : "Next \(hours) hours").font(.system(size: 12)).foregroundStyle(Color.secondaryText)
                        bars(a).frame(maxHeight: .infinity)
                        axis(a)
                    }
                }
            }
        } else {
            Placeholder(symbol: "cloud.rain", text: widget.isVertical ? "" : store.config.location == nil ? "Set a location" : (hub.weatherError ?? "Loading…"),
                        compact: widget.size.isBar)
        }
    }

    private func bars(_ a: Analysis) -> some View {
        let scale = max(a.peak, self.scale)
        return GeometryReader { geo in
            HStack(alignment: .bottom, spacing: max(1, geo.size.width / CGFloat(max(a.rates.count, 1)) * 0.25)) {
                ForEach(Array(a.rates.enumerated()), id: \.offset) { _, r in
                    let h = r.1 <= 0 ? 2 : max(3, geo.size.height * CGFloat(min(1, sqrt(r.1 / scale))))
                    Capsule().fill(r.1 <= 0 ? Color.white.opacity(0.15) : Self.color(r.1, store.config.celsius))
                        .frame(height: h)
                        .frame(maxWidth: .infinity)
                }
            }
            .frame(maxHeight: .infinity, alignment: .bottom)
        }
    }

    /// Time runs downwards from now; each slot's bar grows to the right with its intensity.
    private func verticalBars(_ a: Analysis) -> some View {
        let scale = max(a.peak, self.scale)
        return GeometryReader { geo in
            VStack(alignment: .leading, spacing: max(0.5, geo.size.height / CGFloat(max(a.rates.count, 1)) * 0.25)) {
                ForEach(Array(a.rates.enumerated()), id: \.offset) { _, r in
                    let w = r.1 <= 0 ? 2 : max(3, geo.size.width * CGFloat(min(1, sqrt(r.1 / scale))))
                    Capsule().fill(r.1 <= 0 ? Color.white.opacity(0.15) : Self.color(r.1, store.config.celsius))
                        .frame(width: w)
                        .frame(maxHeight: .infinity)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func axis(_ a: Analysis) -> some View {
        // About four labels, on whole hours (every 4 slots).
        let step = max(4, Int((Double(a.rates.count) / 16).rounded(.up)) * 4)
        let marks = a.rates.enumerated().filter { $0.offset % step == 0 }
        return GeometryReader { geo in
            ForEach(marks, id: \.offset) { m in
                Text(m.offset == 0 ? "Now" : Fmt.time(m.element.0))
                    .font(.system(size: 9, weight: .medium)).foregroundStyle(Color.tertiaryText).monospacedDigit()
                    .fixedSize()
                    .offset(x: geo.size.width * CGFloat(m.offset) / CGFloat(max(a.rates.count, 1)))
            }
        }
        .frame(height: 11)
    }
}
