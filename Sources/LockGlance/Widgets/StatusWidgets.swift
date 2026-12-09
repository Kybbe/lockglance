import SwiftUI

// MARK: - Battery

struct BatteryWidget: View {
    let widget: WidgetInstance
    @EnvironmentObject var hub: DataHub

    var body: some View {
        if let p = hub.power {
            if !p.hasBattery {
                Placeholder(symbol: "powerplug.fill", text: widget.size == .mini ? "" : "On power adapter")
            } else {
                switch widget.size {
                case .mini: mini(p)
                case .miniBar: bar(p)
                default: small(p)
                }
            }
        } else {
            Placeholder(symbol: "battery.75percent", text: "")
        }
    }

    private func color(_ p: PowerInfo) -> Color {
        p.charging || p.onAC ? .up : p.percent <= 20 ? .down : .white
    }

    private func status(_ p: PowerInfo) -> String {
        if p.charging { return p.minutesToFull.map { "Full in \(Fmt.duration(Double($0) * 60))" } ?? "Charging" }
        if p.onAC { return p.charged ? "Charged" : "On power adapter" }
        return p.minutesToEmpty.map { "\(Fmt.duration(Double($0) * 60)) left" } ?? "On battery"
    }

    private func mini(_ p: PowerInfo) -> some View {
        ZStack {
            Ring(fraction: Double(p.percent) / 100, color: color(p), lineWidth: 5)
            VStack(spacing: 0) {
                if p.charging { Image(systemName: "bolt.fill").font(.system(size: 9, weight: .bold)) }
                Text("\(p.percent)").font(.rounded(15))
            }
        }
    }

    private func small(_ p: PowerInfo) -> some View {
        VStack(spacing: 8) {
            ZStack {
                Ring(fraction: Double(p.percent) / 100, color: color(p), lineWidth: 9)
                VStack(spacing: 0) {
                    Image(systemName: p.charging ? "bolt.fill" : "laptopcomputer").font(.system(size: 14, weight: .semibold))
                    Text("\(p.percent)%").font(.rounded(24))
                }
            }
            .frame(width: 96, height: 96)
            Text(status(p)).font(.system(size: 12, weight: .semibold)).foregroundStyle(Color.secondaryText).lineLimit(1)
        }
    }

    private func bar(_ p: PowerInfo) -> some View {
        HStack(spacing: 10) {
            Image(systemName: p.charging ? "battery.100percent.bolt" : "battery.75percent").font(.system(size: 17))
            Text("\(p.percent)%").font(.rounded(17)).monospacedDigit()
            MeterBar(fraction: Double(p.percent) / 100, color: color(p), height: 6)
            Text(status(p)).font(.system(size: 12, weight: .medium)).foregroundStyle(Color.secondaryText).lineLimit(1).fixedSize()
        }
    }
}

// MARK: - System

struct SystemWidget: View {
    let widget: WidgetInstance
    @EnvironmentObject var hub: DataHub

    var body: some View {
        if let s = hub.system {
            if widget.size == .small { small(s) } else { medium(s) }
        } else {
            Placeholder(symbol: "cpu", text: "")
        }
    }

    private func gauge(_ label: String, _ value: Double) -> some View {
        VStack(spacing: 4) {
            ZStack {
                Ring(fraction: value, color: .level(value), lineWidth: 5)
                Text("\(Int((value * 100).rounded()))").font(.rounded(14))
            }
            .frame(width: 50, height: 50)
            Text(label).font(.system(size: 10, weight: .bold)).foregroundStyle(Color.secondaryText)
        }
    }

    private func small(_ s: SystemInfo) -> some View {
        VStack(spacing: 8) {
            HStack(spacing: 10) { gauge("CPU", s.cpu); gauge("MEM", s.memory) }
            HStack(spacing: 10) {
                gauge("DISK", s.disk)
                VStack(alignment: .leading, spacing: 3) {
                    Label(Fmt.bytesPerSec(s.rxPerSec), systemImage: "arrow.down").font(.system(size: 10, weight: .semibold))
                    Label(Fmt.bytesPerSec(s.txPerSec), systemImage: "arrow.up").font(.system(size: 10, weight: .semibold))
                }
                .foregroundStyle(Color.secondaryText).frame(width: 60, alignment: .leading)
            }
        }
    }

    private func row(_ label: String, _ value: Double, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text(label).font(.system(size: 11, weight: .bold)).foregroundStyle(Color.secondaryText)
                Spacer()
                Text(detail).font(.system(size: 11, weight: .medium)).foregroundStyle(Color.secondaryText).monospacedDigit()
            }
            MeterBar(fraction: value, color: .level(value), height: 5)
        }
    }

    private func medium(_ s: SystemInfo) -> some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text("CPU").font(.system(size: 11, weight: .bold)).foregroundStyle(Color.secondaryText)
                Text("\(Int((s.cpu * 100).rounded()))%").font(.rounded(30))
                Sparkline(values: s.cpuHistory, color: .level(s.cpu)).frame(maxHeight: .infinity)
            }
            .frame(width: 130)
            VStack(spacing: 10) {
                row("MEMORY", s.memory, "\(Fmt.bytes(Int64(s.memoryUsed))) / \(Fmt.bytes(Int64(s.memoryTotal)))")
                row("DISK", s.disk, "\(Fmt.bytes(s.diskFree)) free")
                HStack {
                    Label(Fmt.bytesPerSec(s.rxPerSec), systemImage: "arrow.down")
                    Spacer()
                    Label(Fmt.bytesPerSec(s.txPerSec), systemImage: "arrow.up")
                }
                .font(.system(size: 11, weight: .semibold)).foregroundStyle(Color.secondaryText)
                HStack {
                    Text("UP").font(.system(size: 11, weight: .bold)).foregroundStyle(Color.secondaryText)
                    Spacer()
                    Text(uptime(s.uptime)).font(.system(size: 11, weight: .medium)).foregroundStyle(Color.secondaryText)
                }
            }
        }
    }

    private func uptime(_ t: TimeInterval) -> String {
        let d = Int(t) / 86400, h = Int(t) % 86400 / 3600, m = Int(t) % 3600 / 60
        return d > 0 ? "\(d) d \(h) h" : "\(h) h \(m) min"
    }
}

// MARK: - Devices

struct DevicesWidget: View {
    let widget: WidgetInstance
    @EnvironmentObject var hub: DataHub

    var body: some View {
        if hub.devices.isEmpty {
            if widget.size == .miniBar {
                Label("No devices connected", systemImage: "keyboard").font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Color.secondaryText).frame(maxWidth: .infinity)
            } else {
                Placeholder(symbol: "keyboard", text: "No devices connected")
            }
        } else if widget.size == .miniBar {
            HStack(spacing: 14) {
                ForEach(hub.devices.prefix(4)) { d in
                    HStack(spacing: 4) {
                        Image(systemName: d.symbol).font(.system(size: 13))
                        Text("\(d.percent)%").font(.rounded(14)).monospacedDigit()
                            .foregroundStyle(d.percent <= 20 ? Color.down : .white)
                    }
                }
            }
            .frame(maxWidth: .infinity)
        } else {
            VStack(spacing: 0) {
                ForEach(hub.devices.prefix(4)) { d in
                    HStack(spacing: 8) {
                        Image(systemName: d.symbol).font(.system(size: 14)).frame(width: 22)
                        VStack(alignment: .leading, spacing: 3) {
                            HStack {
                                Text(d.name).font(.system(size: 12, weight: .semibold)).lineLimit(1)
                                Spacer(minLength: 4)
                                if widget.size == .medium, !d.parts.isEmpty {
                                    Text(d.parts.map { "\($0.0) \($0.1)%" }.joined(separator: "  "))
                                        .font(.system(size: 11, weight: .medium)).foregroundStyle(Color.secondaryText)
                                } else {
                                    Text("\(d.percent)%").font(.system(size: 12, weight: .semibold)).monospacedDigit()
                                }
                            }
                            MeterBar(fraction: Double(d.percent) / 100, color: d.percent <= 20 ? .down : .up, height: 4)
                        }
                    }
                    .frame(maxHeight: .infinity)
                }
            }
        }
    }
}

// MARK: - Stocks

struct TickerBarWidget: View {
    let widget: WidgetInstance
    @EnvironmentObject var hub: DataHub

    private var quotes: [Quote] {
        StockService.normalize(widget.options.symbols ?? []).compactMap { hub.quotes["\($0)|1d"] }
    }

    var body: some View {
        if (widget.options.symbols ?? []).isEmpty {
            Placeholder(symbol: "chart.line.uptrend.xyaxis", text: "Add symbols in Settings")
        } else if quotes.isEmpty {
            Text("Loading quotes…").font(.system(size: 13, weight: .medium)).foregroundStyle(Color.secondaryText)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if widget.size == .miniBar {
            Marquee { HStack(spacing: 18) { ForEach(quotes, id: \.symbol) { item($0) } } }
        } else {
            tiles
        }
    }

    private func item(_ q: Quote) -> some View {
        HStack(spacing: 5) {
            Text(q.symbol).font(.system(size: 13, weight: .bold))
            Text(Fmt.price(q.price)).font(.system(size: 13, weight: .medium)).monospacedDigit()
            Text((q.changePercent >= 0 ? "▲" : "▼") + Fmt.percent(q.changePercent, signed: false))
                .font(.system(size: 12, weight: .semibold)).monospacedDigit()
                .foregroundStyle(q.changePercent >= 0 ? Color.up : Color.down)
        }
        .fixedSize()
    }

    private var tiles: some View {
        let shown = Array(quotes.prefix(6))
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10) {
            ForEach(shown, id: \.symbol) { q in
                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Text(q.symbol).font(.system(size: 12, weight: .bold)).lineLimit(1)
                        Spacer(minLength: 2)
                        Text(Fmt.percent(q.changePercent)).font(.system(size: 10, weight: .bold)).monospacedDigit()
                            .foregroundStyle(q.changePercent >= 0 ? Color.up : Color.down)
                    }
                    Text(Fmt.price(q.price)).font(.rounded(17)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
                    Sparkline(values: q.points.map(\.1), color: q.changePercent >= 0 ? .up : .down, baseline: q.previousClose, fill: false)
                        .frame(height: 14)
                }
                .padding(8)
                .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
        }
    }
}

/// Scrolls its content sideways only when it doesn't fit.
struct Marquee<Content: View>: View {
    @ViewBuilder let content: () -> Content
    @Local private var contentWidth: CGFloat = 0

    var body: some View {
        GeometryReader { geo in
            let fits = contentWidth <= geo.size.width
            ZStack(alignment: .leading) {
                if fits {
                    content().frame(width: geo.size.width)
                } else {
                    TimelineView(.animation(minimumInterval: 1 / 24)) { ctx in
                        let gap: CGFloat = 36
                        let cycle = contentWidth + gap
                        let x = CGFloat(ctx.date.timeIntervalSinceReferenceDate * 28).truncatingRemainder(dividingBy: cycle)
                        HStack(spacing: gap) { content(); content() }
                            .fixedSize()
                            .offset(x: -x)
                    }
                }
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .leading)
            .clipped()
            .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.04),
                                         .init(color: .black, location: 0.96), .init(color: .clear, location: 1)],
                                 startPoint: .leading, endPoint: .trailing))
            .background(content().fixedSize().hidden().background(GeometryReader { g in
                Color.clear.onAppear { contentWidth = g.size.width }.onChange(of: g.size.width) { _, w in contentWidth = w }
            }))
        }
    }
}

struct StockChartWidget: View {
    let widget: WidgetInstance
    @EnvironmentObject var hub: DataHub

    var body: some View {
        if widget.style == "watchlist" { watchlist } else { chart }
    }

    @ViewBuilder private var chart: some View {
        let symbol = StockService.normalize([widget.options.symbol ?? ""]).first
        let range = ChartRange(rawValue: widget.options.chartRange ?? "1d") ?? .day
        if let symbol, let q = hub.quotes["\(symbol)|\(range.rawValue)"] {
            let dayChange = hub.quotes["\(symbol)|1d"]?.changePercent ?? q.changePercent
            let rangeChange = range == .day ? dayChange : (q.points.first.map { ($0.1 == 0) ? 0 : (q.price - $0.1) / $0.1 * 100 } ?? dayChange)
            let color: Color = rangeChange >= 0 ? .up : .down
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline) {
                    Text(q.symbol).font(.system(size: 15, weight: .bold))
                    if widget.size != .small {
                        Text(q.name).font(.system(size: 12)).foregroundStyle(Color.secondaryText).lineLimit(1)
                    }
                    Spacer(minLength: 4)
                    Text(range.label).font(.system(size: 10, weight: .bold)).foregroundStyle(Color.tertiaryText)
                }
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(Fmt.price(q.price)).font(.rounded(widget.size == .small ? 22 : 28)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
                    if widget.size != .small { Text(q.currency).font(.system(size: 11, weight: .semibold)).foregroundStyle(Color.tertiaryText) }
                }
                Text(Fmt.percent(rangeChange)).font(.system(size: 12, weight: .bold)).monospacedDigit().foregroundStyle(color)
                Sparkline(values: q.points.map(\.1), color: color, baseline: range == .day ? q.previousClose : nil)
                    .frame(maxHeight: .infinity)
                    .padding(.top, 4)
            }
        } else {
            Placeholder(symbol: "chart.xyaxis.line", text: symbol == nil ? "Set a symbol in Settings" : "Loading \(symbol!)…")
        }
    }

    private var watchlist: some View {
        let quotes = StockService.normalize(widget.options.symbols ?? []).compactMap { hub.quotes["\($0)|1d"] }
        let n = widget.size == .large ? 7 : 3
        return Group {
            if quotes.isEmpty {
                Placeholder(symbol: "list.bullet", text: (widget.options.symbols ?? []).isEmpty ? "Add symbols in Settings" : "Loading quotes…")
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(quotes.prefix(n).enumerated()), id: \.element.symbol) { i, q in
                        if i > 0 { Divider().overlay(Color.white.opacity(0.1)) }
                        HStack(spacing: 8) {
                            VStack(alignment: .leading, spacing: 0) {
                                Text(q.symbol).font(.system(size: 13, weight: .bold)).lineLimit(1)
                                if widget.size != .small {
                                    Text(q.name).font(.system(size: 10)).foregroundStyle(Color.secondaryText).lineLimit(1)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            if widget.size != .small {
                                Sparkline(values: q.points.map(\.1), color: q.changePercent >= 0 ? .up : .down, baseline: q.previousClose, fill: false)
                                    .frame(width: 70, height: 22)
                            }
                            VStack(alignment: .trailing, spacing: 1) {
                                Text(Fmt.price(q.price)).font(.system(size: 12, weight: .semibold)).monospacedDigit()
                                Text(Fmt.percent(q.changePercent)).font(.system(size: 10, weight: .bold)).monospacedDigit()
                                    .padding(.horizontal, 4).padding(.vertical, 1)
                                    .background((q.changePercent >= 0 ? Color.up : Color.down).opacity(0.25), in: Capsule())
                            }
                        }
                        .frame(height: widget.size == .small ? 40 : 38)
                    }
                    Spacer(minLength: 0)
                }
            }
        }
    }
}

// MARK: - Agents

struct AgentsWidget: View {
    let widget: WidgetInstance
    @EnvironmentObject var hub: DataHub

    static func icon(_ s: AgentSession.State, size: CGFloat) -> some View {
        Group {
            switch s {
            case .working: Spinner(color: .white, size: size)
            case .asking: Image(systemName: "questionmark.circle.fill").foregroundStyle(.orange)
            case .done: Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.up)
            case .failed: Image(systemName: "xmark.circle.fill").foregroundStyle(Color.down)
            case .stopped: Image(systemName: "minus.circle.fill").foregroundStyle(Color.tertiaryText)
            }
        }
        .font(.system(size: size))
        .frame(width: size + 2, height: size + 2)
    }

    private func counts(_ list: [AgentSession]) -> [(AgentSession.State, Int)] {
        [AgentSession.State.asking, .working, .done, .failed, .stopped].compactMap { s in
            let n = list.filter { $0.state == s }.count
            return n > 0 ? (s, n) : nil
        }
    }

    private func summary(_ list: [AgentSession]) -> String {
        counts(list).map { s, n in
            switch s {
            case .asking: "\(n) need\(n == 1 ? "s" : "") you"
            case .working: "\(n) working"
            case .done: "\(n) done"
            case .failed: "\(n) failed"
            case .stopped: "\(n) stopped"
            }
        }.joined(separator: " · ")
    }

    var body: some View {
        let list = hub.agents
        if !hub.agentsDirFound && list.isEmpty {
            Placeholder(symbol: "sparkles", text: widget.size == .miniBar ? "" : "Agent status isn't set up (no cues folder)")
        } else if list.isEmpty {
            if widget.size == .miniBar {
                Label("No agents running", systemImage: "sparkles").font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Color.secondaryText).frame(maxWidth: .infinity)
            } else {
                Placeholder(symbol: "sparkles", text: "No agents running")
            }
        } else {
            switch widget.size {
            case .miniBar: bar(list)
            case .small: small(list)
            default: medium(list)
            }
        }
    }

    private func bar(_ list: [AgentSession]) -> some View {
        HStack(spacing: 8) {
            HStack(spacing: 5) {
                ForEach(list.prefix(6)) { s in Self.icon(s.state, size: 15) }
            }
            Text(summary(list)).font(.system(size: 13, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8)
            Spacer(minLength: 0)
        }
    }

    private func small(_ list: [AgentSession]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("AGENTS").font(.system(size: 11, weight: .bold)).foregroundStyle(Color.secondaryText)
                Spacer()
                Self.icon(list[0].state, size: 22)
            }
            Spacer(minLength: 0)
            ForEach(counts(list), id: \.0) { s, n in
                HStack(spacing: 8) {
                    Self.icon(s, size: 14)
                    Text("\(n)").font(.rounded(17)).monospacedDigit()
                    Text(s.label).font(.system(size: 13, weight: .medium)).foregroundStyle(Color.secondaryText)
                }
            }
        }
    }

    private func medium(_ list: [AgentSession]) -> some View {
        TimelineView(.periodic(from: .now, by: 30)) { ctx in
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("AGENTS").font(.system(size: 11, weight: .bold)).foregroundStyle(Color.secondaryText)
                    Spacer()
                    Text(summary(list)).font(.system(size: 11, weight: .semibold)).foregroundStyle(Color.secondaryText).lineLimit(1)
                }
                VStack(spacing: 0) {
                    ForEach(list.prefix(4)) { s in
                        HStack(spacing: 9) {
                            Self.icon(s.state, size: 16)
                            Text(s.agentName).font(.system(size: 13, weight: .semibold))
                            if s.subagents > 0 {
                                Text("+\(s.subagents)").font(.system(size: 10, weight: .bold))
                                    .padding(.horizontal, 5).padding(.vertical, 1)
                                    .background(Color.white.opacity(0.15), in: Capsule())
                            }
                            Spacer(minLength: 4)
                            Text(s.state.label).font(.system(size: 12, weight: .medium))
                                .foregroundStyle(s.state == .asking ? .orange : Color.secondaryText)
                            Text(elapsed(s, ctx.date)).font(.system(size: 11, weight: .medium)).foregroundStyle(Color.tertiaryText)
                                .monospacedDigit().frame(width: 62, alignment: .trailing)
                        }
                        .frame(height: 24)
                    }
                }
                Spacer(minLength: 0)
                if list.count > 4 {
                    Text("+\(list.count - 4) more").font(.system(size: 10, weight: .semibold)).foregroundStyle(Color.tertiaryText)
                }
            }
        }
    }

    private func elapsed(_ s: AgentSession, _ now: Date) -> String {
        switch s.state {
        case .working, .asking: Fmt.duration(now.timeIntervalSince(s.start))
        default: Fmt.duration(now.timeIntervalSince(s.changed)) + " ago"
        }
    }
}

// MARK: - Claude usage

struct ClaudeUsageWidget: View {
    let widget: WidgetInstance
    @EnvironmentObject var hub: DataHub
    @EnvironmentObject var store: ConfigStore

    var body: some View {
        if !store.config.claudeUsage {
            Placeholder(symbol: "gauge.with.dots.needle.50percent", text: "Turned off in Settings")
        } else if let u = hub.usage {
            switch widget.size {
            case .miniBar: bar(u)
            default: card(u)
            }
        } else {
            Placeholder(symbol: "gauge.with.dots.needle.50percent", text: hub.usageError ?? "Loading…")
        }
    }

    private func reset(_ d: Date?, weekly: Bool) -> String {
        guard let d else { return "" }
        if !weekly || Calendar.current.isDateInToday(d) { return "resets \(Fmt.time(d))" }
        return "resets \(d.formatted(.dateTime.weekday(.abbreviated))) \(Fmt.time(d))"
    }

    private func bar(_ u: ClaudeUsage) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "sparkle").font(.system(size: 14, weight: .bold)).foregroundStyle(Color(red: 0.85, green: 0.47, blue: 0.34))
            meterInline("5h", u.fiveHour)
            meterInline("Wk", u.sevenDay)
        }
    }

    private func meterInline(_ label: String, _ m: ClaudeUsage.Meter?) -> some View {
        let f = (m?.percent ?? 0) / 100
        return HStack(spacing: 5) {
            Text(label).font(.system(size: 11, weight: .bold)).foregroundStyle(Color.secondaryText)
            MeterBar(fraction: f, color: .level(f), height: 6)
            Text("\(Int((m?.percent ?? 0).rounded()))%").font(.system(size: 12, weight: .semibold)).monospacedDigit().frame(width: 34, alignment: .trailing)
        }
    }

    private func card(_ u: ClaudeUsage) -> some View {
        let big = widget.size == .medium
        return VStack(alignment: .leading, spacing: big ? 12 : 10) {
            HStack(spacing: 6) {
                Image(systemName: "sparkle").font(.system(size: 13, weight: .bold)).foregroundStyle(Color(red: 0.85, green: 0.47, blue: 0.34))
                Text("CLAUDE USAGE").font(.system(size: 11, weight: .bold)).foregroundStyle(Color.secondaryText)
                Spacer()
                if big {
                    Text("updated \(Fmt.time(u.updated))").font(.system(size: 10)).foregroundStyle(Color.tertiaryText)
                }
            }
            Spacer(minLength: 0)
            meterRow(big ? "5-hour session" : "5 hours", u.fiveHour, weekly: false, big: big)
            meterRow(big ? "This week" : "Week", u.sevenDay, weekly: true, big: big)
            Spacer(minLength: 0)
        }
    }

    private func meterRow(_ label: String, _ m: ClaudeUsage.Meter?, weekly: Bool, big: Bool) -> some View {
        let f = (m?.percent ?? 0) / 100
        return VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text(label).font(.system(size: 12, weight: .semibold))
                Spacer()
                Text("\(Int((m?.percent ?? 0).rounded()))%").font(.rounded(big ? 18 : 15)).monospacedDigit()
            }
            MeterBar(fraction: f, color: .level(f), height: big ? 8 : 6)
            Text(reset(m?.resetsAt, weekly: weekly)).font(.system(size: 10, weight: .medium)).foregroundStyle(Color.tertiaryText)
        }
    }
}
