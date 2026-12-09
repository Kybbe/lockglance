import SwiftUI

// MARK: - Analogue face

struct AnalogFace: View {
    let date: Date
    var tz: TimeZone = .current
    var showSeconds = false

    var body: some View {
        Canvas { ctx, size in
            let r = min(size.width, size.height) / 2
            let c = CGPoint(x: size.width / 2, y: size.height / 2)
            ctx.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)), with: .color(.white.opacity(0.08)))
            for i in 0..<60 {
                let major = i % 5 == 0
                if !major && r < 24 { continue }
                let a = Double(i) / 60 * 2 * .pi
                let inner = r * (major ? 0.82 : 0.9), outer = r * 0.96
                var p = Path()
                p.move(to: CGPoint(x: c.x + inner * sin(a), y: c.y - inner * cos(a)))
                p.addLine(to: CGPoint(x: c.x + outer * sin(a), y: c.y - outer * cos(a)))
                ctx.stroke(p, with: .color(.white.opacity(major ? 0.85 : 0.3)), lineWidth: major ? max(1.2, r * 0.035) : 1)
            }
            var cal = Calendar(identifier: .gregorian)
            cal.timeZone = tz
            let comps = cal.dateComponents([.hour, .minute, .second], from: date)
            let s = Double(comps.second ?? 0)
            let m = Double(comps.minute ?? 0) + s / 60
            let h = Double((comps.hour ?? 0) % 12) + m / 60
            func hand(_ fraction: Double, _ length: CGFloat, _ width: CGFloat, _ color: Color) {
                let a = fraction * 2 * .pi
                let sa = CGFloat(Foundation.sin(a)), ca = CGFloat(Foundation.cos(a))
                var p = Path()
                p.move(to: CGPoint(x: c.x - r * 0.08 * sa, y: c.y + r * 0.08 * ca))
                p.addLine(to: CGPoint(x: c.x + length * sa, y: c.y - length * ca))
                ctx.stroke(p, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round))
            }
            hand(h / 12, r * 0.5, max(2, r * 0.07), .white)
            hand(m / 60, r * 0.75, max(1.5, r * 0.05), .white)
            if showSeconds { hand(s / 60, r * 0.82, 1.2, .orange) }
            let dot = max(2, r * 0.06)
            ctx.fill(Path(ellipseIn: CGRect(x: c.x - dot, y: c.y - dot, width: 2 * dot, height: 2 * dot)), with: .color(showSeconds ? .orange : .white))
        }
        .aspectRatio(1, contentMode: .fit)
    }
}

private func clockSchedule(seconds: Bool) -> PeriodicTimelineSchedule {
    .periodic(from: Calendar.current.startOfDay(for: .now), by: seconds ? 1 : 10)
}

/// "16:04" → ("16", "04"); "4:04 PM" → ("4", "04").
private func hourMinute(_ d: Date) -> (String, String) {
    let parts = Fmt.time(d).split(separator: ":")
    return (String(parts.first ?? ""), String(parts.dropFirst().first ?? "").filter(\.isNumber))
}

// MARK: - Clock

struct ClockWidget: View {
    let widget: WidgetInstance

    var body: some View {
        let seconds = widget.options.showSeconds ?? false
        TimelineView(clockSchedule(seconds: seconds)) { ctx in
            let d = ctx.date
            if widget.style == "analog" {
                analog(d, seconds)
            } else {
                digital(d, seconds)
            }
        }
    }

    @ViewBuilder private func digital(_ d: Date, _ seconds: Bool) -> some View {
        let time = seconds ? d.formatted(.dateTime.hour().minute().second()) : Fmt.time(d)
        if widget.isVertical {
            let (h, m) = hourMinute(d)
            VStack(spacing: 0) {
                Text(h).font(.rounded(24)).monospacedDigit()
                Text(m).font(.rounded(24)).monospacedDigit().foregroundStyle(.white.opacity(0.8))
                if widget.size == .longBar {
                    Spacer(minLength: 6)
                    Text(d.formatted(.dateTime.weekday(.abbreviated)).uppercased()).font(.system(size: 10, weight: .bold)).foregroundStyle(Color.secondaryText)
                    Text(d.formatted(.dateTime.day())).font(.rounded(20))
                    Text(d.formatted(.dateTime.month(.abbreviated))).font(.system(size: 10, weight: .semibold)).foregroundStyle(Color.secondaryText)
                }
            }
            .frame(maxHeight: .infinity, alignment: widget.size == .longBar ? .center : .center)
        } else {
            switch widget.size {
            case .bar:
                HStack(spacing: 7) {
                    Text(time).font(.rounded(seconds ? 16 : 20)).monospacedDigit()
                    Text(d.formatted(.dateTime.weekday(.abbreviated))).font(.system(size: 13, weight: .medium)).foregroundStyle(Color.secondaryText)
                }
                .lineLimit(1)
            case .longBar:
                HStack(spacing: 8) {
                    Text(time).font(.rounded(20)).monospacedDigit()
                    Text(d.formatted(.dateTime.weekday(.wide).day().month(.wide)))
                        .font(.system(size: 14, weight: .medium)).foregroundStyle(Color.secondaryText)
                }
                .lineLimit(1)
            case .small:
                VStack(spacing: 4) {
                    Text(d.formatted(.dateTime.weekday(.wide))).font(.system(size: 13, weight: .semibold)).foregroundStyle(Color.secondaryText)
                    Text(time).font(.rounded(seconds ? 34 : 44)).monospacedDigit().minimumScaleFactor(0.5).lineLimit(1)
                    Text(d.formatted(.dateTime.day().month(.wide))).font(.system(size: 13, weight: .medium)).foregroundStyle(Color.secondaryText)
                }
            default:
                VStack(spacing: 2) {
                    Text(time).font(.rounded(64)).monospacedDigit().minimumScaleFactor(0.5).lineLimit(1)
                    Text(d.formatted(.dateTime.weekday(.wide).day().month(.wide))).font(.system(size: 16, weight: .medium)).foregroundStyle(Color.secondaryText)
                }
            }
        }
    }

    @ViewBuilder private func analog(_ d: Date, _ seconds: Bool) -> some View {
        if widget.isVertical {
            VStack(spacing: 8) {
                AnalogFace(date: d, showSeconds: seconds).frame(width: 42)
                if widget.size == .longBar {
                    Text(d.formatted(.dateTime.weekday(.abbreviated)).uppercased()).font(.system(size: 10, weight: .bold)).foregroundStyle(Color.secondaryText)
                    Text(d.formatted(.dateTime.day())).font(.rounded(20))
                }
            }
        } else {
            switch widget.size {
            case .bar, .longBar:
                HStack(spacing: 10) {
                    AnalogFace(date: d, showSeconds: seconds).frame(width: 32)
                    Text(widget.size == .bar ? d.formatted(.dateTime.weekday(.abbreviated).day())
                                             : d.formatted(.dateTime.weekday(.wide).day().month(.wide)))
                        .font(.system(size: 14, weight: .medium)).lineLimit(1)
                }
            case .small:
                AnalogFace(date: d, showSeconds: seconds).padding(2)
            default:
                HStack(spacing: 20) {
                    AnalogFace(date: d, showSeconds: seconds)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(d.formatted(.dateTime.weekday(.wide))).font(.system(size: 15, weight: .semibold)).foregroundStyle(Color.secondaryText)
                        Text(d.formatted(.dateTime.day().month(.wide))).font(.rounded(24)).lineLimit(1).minimumScaleFactor(0.6)
                        Text(Fmt.time(d)).font(.rounded(17, .medium)).foregroundStyle(Color.secondaryText).monospacedDigit()
                    }
                    Spacer(minLength: 0)
                }
            }
        }
    }
}

// MARK: - World clocks

struct WorldClockWidget: View {
    let widget: WidgetInstance

    private var cities: [Place] { widget.options.cities ?? [] }

    var body: some View {
        if cities.isEmpty {
            Placeholder(symbol: "globe", text: "Add cities in Settings", compact: widget.size.isBar)
        } else {
            TimelineView(clockSchedule(seconds: false)) { ctx in
                if widget.isVertical {
                    vertical(ctx.date)
                } else if widget.size.isBar {
                    bar(ctx.date)
                } else if widget.style == "analog" {
                    dials(ctx.date)
                } else if widget.size == .large {
                    columns(ctx.date)
                } else {
                    list(ctx.date)
                }
            }
        }
    }

    private func code(_ c: Place) -> String { String(c.name.prefix(3)).uppercased() }

    private func offsetLabel(_ tz: TimeZone, _ d: Date) -> String {
        var cal = Calendar.current
        let here = cal.dateComponents([.year, .month, .day], from: d)
        cal.timeZone = tz
        let there = cal.dateComponents([.year, .month, .day], from: d)
        let diff = Double(tz.secondsFromGMT(for: d) - TimeZone.current.secondsFromGMT(for: d)) / 3600
        let hours = diff == diff.rounded() ? "\(Int(diff))" : String(format: "%.1f", diff)
        let day: String
        if there == here { day = "Today" }
        else if (there.year ?? 0, there.month ?? 0, there.day ?? 0) > (here.year ?? 0, here.month ?? 0, here.day ?? 0) { day = "Tomorrow" }
        else { day = "Yesterday" }
        return diff == 0 ? day : "\(day), \(diff > 0 ? "+" : "")\(hours) h"
    }

    private func bar(_ d: Date) -> some View {
        HStack(spacing: 14) {
            ForEach(cities.prefix(3)) { c in
                HStack(spacing: 5) {
                    Text(code(c)).font(.system(size: 12, weight: .bold)).foregroundStyle(Color.secondaryText)
                    Text(Fmt.time(d, tz: c.tz)).font(.rounded(16)).monospacedDigit()
                }
            }
        }
        .lineLimit(1)
    }

    private func vertical(_ d: Date) -> some View {
        VStack(spacing: 10) {
            ForEach(cities.prefix(5)) { c in
                VStack(spacing: 0) {
                    Text(code(c)).font(.system(size: 10, weight: .bold)).foregroundStyle(Color.secondaryText)
                    Text(Fmt.time(d, tz: c.tz)).font(.rounded(13)).monospacedDigit().minimumScaleFactor(0.7)
                }
            }
        }
        .lineLimit(1)
    }

    private func list(_ d: Date) -> some View {
        let shown = Array(cities.prefix(3))
        let compact = widget.size == .small
        return VStack(spacing: 0) {
            ForEach(Array(shown.enumerated()), id: \.element.id) { i, c in
                if i > 0 { Divider().overlay(Color.white.opacity(0.12)) }
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(c.name).font(.system(size: compact ? 13 : 15, weight: .semibold)).lineLimit(1)
                        if !compact {
                            Text(offsetLabel(c.tz, d)).font(.system(size: 11)).foregroundStyle(Color.secondaryText)
                        }
                    }
                    Spacer(minLength: 4)
                    Text(Fmt.time(d, tz: c.tz)).font(.rounded(compact ? 20 : 24, .medium)).monospacedDigit()
                }
                .frame(maxHeight: .infinity)
            }
        }
    }

    private func columns(_ d: Date) -> some View {
        HStack(spacing: 0) {
            ForEach(Array(cities.prefix(4).enumerated()), id: \.element.id) { i, c in
                if i > 0 { Divider().overlay(Color.white.opacity(0.12)) }
                VStack(alignment: .leading, spacing: 4) {
                    Text(c.name).font(.system(size: 14, weight: .semibold)).lineLimit(1)
                    Text(offsetLabel(c.tz, d)).font(.system(size: 11)).foregroundStyle(Color.secondaryText).lineLimit(1)
                    Spacer(minLength: 0)
                    Text(Fmt.time(d, tz: c.tz)).font(.rounded(30, .medium)).monospacedDigit().minimumScaleFactor(0.6).lineLimit(1)
                }
                .padding(.horizontal, 10)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func dials(_ d: Date) -> some View {
        let count = widget.size == .small ? 1 : widget.size == .medium ? 3 : 4
        return HStack(spacing: 12) {
            ForEach(cities.prefix(count)) { c in
                VStack(spacing: 6) {
                    AnalogFace(date: d, tz: c.tz)
                    Text(c.name).font(.system(size: 12, weight: .semibold)).lineLimit(1)
                    Text(Fmt.time(d, tz: c.tz)).font(.system(size: 11, weight: .medium)).foregroundStyle(Color.secondaryText).monospacedDigit()
                }
                .frame(maxWidth: .infinity)
            }
        }
    }
}

// MARK: - Calendar

struct CalendarWidget: View {
    let widget: WidgetInstance
    @EnvironmentObject var hub: DataHub

    private var hideTitles: Bool { widget.options.hideTitles ?? false }
    private var includeAllDay: Bool { widget.options.includeAllDay ?? true }

    private func upcoming(_ now: Date) -> [CalEvent] {
        hub.events.filter { $0.end > now && (includeAllDay || !$0.isAllDay) }
    }

    var body: some View {
        TimelineView(.everyMinute) { ctx in
            let now = ctx.date
            switch widget.style {
            case "agenda": agenda(now)
            case "month": month(now)
            default: dateStyle(now)
            }
        }
    }

    private var noAccess: Bool { !hub.calendar.hasAccess }

    private func dateBlock(_ now: Date, big: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(now.formatted(.dateTime.weekday(.wide)).uppercased())
                .font(.system(size: 12, weight: .bold)).foregroundStyle(Color(red: 1, green: 0.42, blue: 0.4))
            Text(now.formatted(.dateTime.day())).font(.rounded(big, .medium)).monospacedDigit()
            Text(now.formatted(.dateTime.month(.wide))).font(.system(size: 13, weight: .medium)).foregroundStyle(Color.secondaryText)
        }
    }

    @ViewBuilder private func dateStyle(_ now: Date) -> some View {
        switch widget.size {
        case .small:
            VStack(alignment: .leading, spacing: 6) {
                dateBlock(now, big: 44)
                Spacer(minLength: 0)
                eventRows(Array(upcoming(now).prefix(1)), now: now, compact: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        case .medium:
            HStack(alignment: .top, spacing: 16) {
                dateBlock(now, big: 52).frame(width: 96, alignment: .leading)
                eventRows(Array(upcoming(now).prefix(3)), now: now, compact: false)
            }
        case .large:
            HStack(alignment: .top, spacing: 16) {
                dateBlock(now, big: 52).frame(width: 96, alignment: .leading)
                eventRows(Array(upcoming(now).prefix(3)), now: now, compact: false)
                MonthGrid(now: now, events: hub.events).frame(width: 170)
            }
        default:
            VStack(alignment: .leading, spacing: 12) {
                dateBlock(now, big: 52)
                eventRows(Array(upcoming(now).prefix(6)), now: now, compact: false)
            }
        }
    }

    @ViewBuilder private func agenda(_ now: Date) -> some View {
        if widget.size == .large {
            HStack(alignment: .top, spacing: 16) {
                dateBlock(now, big: 52).frame(width: 96, alignment: .leading)
                eventRows(Array(upcoming(now).prefix(3)), now: now, compact: false)
                eventRows(Array(upcoming(now).dropFirst(3).prefix(3)), now: now, compact: false, emptyText: "")
            }
        } else {
            let n = widget.size == .big ? 8 : 3
            VStack(alignment: .leading, spacing: 6) {
                Text(now.formatted(.dateTime.weekday(.wide).day().month(.wide))).font(.system(size: 13, weight: .semibold)).foregroundStyle(Color.secondaryText)
                eventRows(Array(upcoming(now).prefix(n)), now: now, compact: widget.size == .small, showDay: true)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    @ViewBuilder private func eventRows(_ items: [CalEvent], now: Date, compact: Bool, showDay: Bool = true,
                                        emptyText: String = "No upcoming events") -> some View {
        if noAccess {
            Placeholder(symbol: "calendar", text: emptyText.isEmpty ? "" : "Allow Calendar access in Settings")
        } else if items.isEmpty {
            Text(emptyText).font(.system(size: 13, weight: .medium)).foregroundStyle(Color.secondaryText)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        } else {
            VStack(alignment: .leading, spacing: compact ? 4 : 7) {
                ForEach(Array(items.enumerated()), id: \.element.id) { i, e in
                    let newDay = showDay && !Calendar.current.isDateInToday(e.start) &&
                        (i == 0 || !Calendar.current.isDate(items[i - 1].start, inSameDayAs: e.start))
                    if newDay {
                        Text(Fmt.dayLabel(e.start).uppercased()).font(.system(size: 10, weight: .bold)).foregroundStyle(Color.tertiaryText)
                    }
                    HStack(spacing: 7) {
                        RoundedRectangle(cornerRadius: 2).fill(e.color).frame(width: 3)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(hideTitles ? "Busy" : e.title).font(.system(size: compact ? 12 : 13, weight: .semibold)).lineLimit(1)
                            Text(e.isAllDay ? "All day" : (e.start <= now ? "Now – \(Fmt.time(e.end))" : "\(Fmt.time(e.start)) – \(Fmt.time(e.end))"))
                                .font(.system(size: 11, weight: .medium)).foregroundStyle(Color.secondaryText).monospacedDigit()
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    @ViewBuilder private func month(_ now: Date) -> some View {
        switch widget.size {
        case .medium:
            HStack(spacing: 16) {
                dateBlock(now, big: 46).frame(width: 90, alignment: .leading)
                MonthGrid(now: now, events: hub.events)
            }
        case .large:
            HStack(spacing: 16) {
                dateBlock(now, big: 46).frame(width: 90, alignment: .leading)
                MonthGrid(now: now, events: hub.events).frame(width: 190)
                eventRows(Array(upcoming(now).prefix(3)), now: now, compact: true)
            }
        case .big:
            VStack(alignment: .leading, spacing: 10) {
                Text(now.formatted(.dateTime.month(.wide).year())).font(.system(size: 15, weight: .bold))
                MonthGrid(now: now, events: hub.events).frame(height: 170)
                eventRows(Array(upcoming(now).prefix(3)), now: now, compact: true)
            }
        default:
            VStack(alignment: .leading, spacing: 4) {
                Text(now.formatted(.dateTime.month(.wide))).font(.system(size: 12, weight: .bold)).foregroundStyle(Color(red: 1, green: 0.42, blue: 0.4))
                MonthGrid(now: now, events: hub.events)
            }
        }
    }
}

struct MonthGrid: View {
    let now: Date
    let events: [CalEvent]

    var body: some View {
        let cal = Calendar.current
        let monthStart = cal.date(from: cal.dateComponents([.year, .month], from: now))!
        let days = cal.range(of: .day, in: .month, for: monthStart)!.count
        let lead = (cal.component(.weekday, from: monthStart) - cal.firstWeekday + 7) % 7
        let eventDays = Set(events.filter { cal.isDate($0.start, equalTo: now, toGranularity: .month) }.map { cal.component(.day, from: $0.start) })
        let today = cal.component(.day, from: now)
        let symbols = cal.veryShortStandaloneWeekdaySymbols
        let ordered = (0..<7).map { symbols[($0 + cal.firstWeekday - 1) % 7] }
        let cells: [Int?] = Array(repeating: nil, count: lead) + (1...days).map { Optional($0) }
        let rows = Int(ceil(Double(cells.count) / 7))

        GeometryReader { geo in
            let rowH = geo.size.height / CGFloat(rows + 1)
            let font = min(rowH * 0.62, 13)
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    ForEach(0..<7, id: \.self) { i in
                        Text(ordered[i]).font(.system(size: font * 0.85, weight: .bold)).foregroundStyle(Color.tertiaryText).frame(maxWidth: .infinity)
                    }
                }
                .frame(height: rowH)
                ForEach(0..<rows, id: \.self) { r in
                    HStack(spacing: 0) {
                        ForEach(0..<7, id: \.self) { c in
                            let idx = r * 7 + c
                            ZStack {
                                if idx < cells.count, let day = cells[idx] {
                                    if day == today {
                                        Circle().fill(Color(red: 1, green: 0.32, blue: 0.3)).frame(width: rowH * 0.95, height: rowH * 0.95)
                                    }
                                    Text("\(day)").font(.system(size: font, weight: day == today ? .bold : .medium)).monospacedDigit()
                                        .foregroundStyle(day < today ? Color.tertiaryText : .white)
                                    if eventDays.contains(day) && day != today {
                                        Circle().fill(Color.white.opacity(0.7)).frame(width: 3, height: 3).offset(y: font * 0.75)
                                    }
                                }
                            }
                            .frame(maxWidth: .infinity)
                        }
                    }
                    .frame(height: rowH)
                }
            }
        }
    }
}

// MARK: - Next event

struct NextEventWidget: View {
    let widget: WidgetInstance
    @EnvironmentObject var hub: DataHub

    /// Events that haven't ended, soonest first.
    static func upcoming(_ events: [CalEvent], includeAllDay: Bool, now: Date = Date()) -> [CalEvent] {
        events.filter { $0.end > now && (includeAllDay || !$0.isAllDay) }
    }

    private var showTitle: Bool { widget.options.showTitles ?? false }
    private let accent = Color(red: 1, green: 0.42, blue: 0.4)

    var body: some View {
        TimelineView(.everyMinute) { ctx in
            let now = ctx.date
            let list = Self.upcoming(hub.events, includeAllDay: widget.options.includeAllDay ?? false, now: now)
            let current = list.first { $0.start <= now && !$0.isAllDay }
            let next = list.first { $0.start > now }
            if !hub.calendar.hasAccess {
                Placeholder(symbol: "calendar.badge.exclamationmark",
                            text: widget.size.isBar ? (widget.isVertical ? "" : "No access") : "Allow Calendar access in Settings",
                            compact: widget.size.isBar)
            } else if widget.isVertical {
                vertical(now, current, next)
            } else if widget.size.isBar {
                bar(now, current, next)
            } else {
                small(now, current, next)
            }
        }
    }

    private func whenText(_ e: CalEvent) -> String {
        if e.isAllDay { return Fmt.dayLabel(e.start) }
        if Calendar.current.isDateInToday(e.start) { return Fmt.time(e.start) }
        return "\(Fmt.dayLabel(e.start)) \(Fmt.time(e.start))"
    }

    private func titleText(_ e: CalEvent) -> some View {
        Text(e.title).font(.system(size: 13, weight: .medium)).foregroundStyle(Color.secondaryText)
            .lineLimit(1).truncationMode(.tail)
            .frame(maxWidth: widget.fitsContent ? 180 : nil, alignment: .leading)
    }

    private func bar(_ now: Date, _ current: CalEvent?, _ next: CalEvent?) -> some View {
        let long = widget.size == .longBar || widget.fitsContent
        return HStack(spacing: 7) {
            Image(systemName: "calendar").font(.system(size: 14, weight: .semibold)).foregroundStyle(accent)
            if let next {
                let today = Calendar.current.isDateInToday(next.start) && !next.isAllDay
                if long { Text("Next").font(.system(size: 13, weight: .medium)).foregroundStyle(Color.secondaryText) }
                Text(whenText(next)).font(.rounded(17)).monospacedDigit()
                if today {
                    Text("· " + (long ? Fmt.relative(next.start.timeIntervalSince(now)) : Fmt.short(next.start.timeIntervalSince(now))))
                        .font(.system(size: 13, weight: .medium)).foregroundStyle(Color.secondaryText)
                }
                if showTitle && long { titleText(next) }
            } else if let current {
                Text(long ? "Busy until" : "Until").font(.system(size: 13, weight: .medium)).foregroundStyle(Color.secondaryText)
                Text(Fmt.time(current.end)).font(.rounded(17)).monospacedDigit()
                if showTitle && long { titleText(current) }
            } else {
                Text(long ? "Nothing coming up" : "Free").font(.system(size: 13, weight: .medium)).foregroundStyle(Color.secondaryText)
            }
        }
        .lineLimit(1)
    }

    private func vertical(_ now: Date, _ current: CalEvent?, _ next: CalEvent?) -> some View {
        VStack(spacing: 4) {
            Image(systemName: "calendar").font(.system(size: 14, weight: .semibold)).foregroundStyle(accent)
            if let next {
                let (h, m) = hourMinute(next.start)
                if !Calendar.current.isDateInToday(next.start) {
                    Text(next.start.formatted(.dateTime.weekday(.abbreviated))).font(.system(size: 10, weight: .bold)).foregroundStyle(Color.secondaryText)
                }
                if next.isAllDay {
                    Text("All day").font(.system(size: 10, weight: .semibold))
                } else {
                    Text(h).font(.rounded(18)).monospacedDigit()
                    Text(m).font(.rounded(18)).monospacedDigit().foregroundStyle(.white.opacity(0.8))
                    if Calendar.current.isDateInToday(next.start) {
                        Text(Fmt.short(next.start.timeIntervalSince(now))).font(.system(size: 10, weight: .semibold)).foregroundStyle(Color.secondaryText)
                    }
                }
            } else if let current {
                Text("until").font(.system(size: 10, weight: .semibold)).foregroundStyle(Color.secondaryText)
                Text(Fmt.time(current.end)).font(.rounded(12)).monospacedDigit().minimumScaleFactor(0.7)
            } else {
                Text("Free").font(.system(size: 11, weight: .semibold)).foregroundStyle(Color.secondaryText)
            }
        }
        .lineLimit(1)
    }

    private func small(_ now: Date, _ current: CalEvent?, _ next: CalEvent?) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Label("NEXT", systemImage: "calendar").font(.system(size: 12, weight: .bold)).foregroundStyle(accent)
            Spacer(minLength: 0)
            if let next {
                if !Calendar.current.isDateInToday(next.start) {
                    Text(Fmt.dayLabel(next.start)).font(.system(size: 14, weight: .semibold)).foregroundStyle(Color.secondaryText)
                }
                Text(next.isAllDay ? "All day" : Fmt.time(next.start)).font(.rounded(40)).monospacedDigit().minimumScaleFactor(0.6).lineLimit(1)
                if Calendar.current.isDateInToday(next.start) && !next.isAllDay {
                    Text(Fmt.relative(next.start.timeIntervalSince(now))).font(.system(size: 14, weight: .medium)).foregroundStyle(Color.secondaryText)
                }
                if showTitle {
                    Text(next.title).font(.system(size: 13, weight: .semibold)).lineLimit(2)
                }
            } else {
                Text("Nothing coming up").font(.system(size: 15, weight: .semibold)).foregroundStyle(Color.secondaryText)
            }
            Spacer(minLength: 0)
            if let current {
                Text("Busy until \(Fmt.time(current.end))").font(.system(size: 12, weight: .medium)).foregroundStyle(Color.tertiaryText)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

// MARK: - Day bar

struct DayBarWidget: View {
    let widget: WidgetInstance
    @EnvironmentObject var store: ConfigStore

    var body: some View {
        if let place = store.config.location {
            TimelineView(.everyMinute) { ctx in
                let day = Solar.day(containing: ctx.date, latitude: place.latitude, longitude: place.longitude)
                if widget.size == .tall || widget.isVertical {
                    vertical(ctx.date, place, day)
                } else {
                    horizontal(ctx.date, place, day)
                }
            }
        } else {
            Placeholder(symbol: "sun.horizon", text: widget.isVertical ? "" : "Set a location", compact: widget.size.isBar)
        }
    }

    static func skyColor(_ e: Double) -> Color {
        let stops: [(Double, (Double, Double, Double))] = [
            (-90, (0.02, 0.03, 0.09)),
            (-18, (0.03, 0.04, 0.12)),
            (-12, (0.07, 0.09, 0.26)),
            (-6, (0.24, 0.22, 0.50)),
            (-2, (0.86, 0.44, 0.38)),
            (1, (1.00, 0.64, 0.32)),
            (5, (0.50, 0.72, 0.98)),
            (20, (0.33, 0.62, 1.00)),
            (90, (0.26, 0.55, 0.98)),
        ]
        guard let hi = stops.firstIndex(where: { $0.0 >= e }), hi > 0 else { return Color(red: 0.02, green: 0.03, blue: 0.09) }
        let (e0, c0) = stops[hi - 1], (e1, c1) = stops[hi]
        let t = (e - e0) / (e1 - e0)
        return Color(red: c0.0 + (c1.0 - c0.0) * t, green: c0.1 + (c1.1 - c0.1) * t, blue: c0.2 + (c1.2 - c0.2) * t)
    }

    private func gradient(_ day: Solar.Day) -> Gradient {
        Gradient(stops: day.samples.enumerated().map {
            .init(color: Self.skyColor($0.element), location: CGFloat($0.offset) / CGFloat(day.samples.count - 1))
        })
    }

    private func fraction(_ d: Date, _ day: Solar.Day) -> CGFloat {
        CGFloat(d.timeIntervalSince(day.start) / day.end.timeIntervalSince(day.start))
    }

    private func sunText(_ now: Date, _ place: Place, _ day: Solar.Day) -> (String, String) {
        let e = Solar.elevation(at: now, latitude: place.latitude, longitude: place.longitude)
        let length: String
        if let rise = day.sunrise, let set = day.sunset { length = "Daylight \(Fmt.duration(set.timeIntervalSince(rise)))" }
        else { length = e > 0 ? "Midnight sun" : "Polar night" }
        let pos = e > -0.833 ? "Sun \(Int(e.rounded()))° up" : "Sun \(Int((-e).rounded()))° down"
        return (length, pos)
    }

    // MARK: Horizontal

    @ViewBuilder private func horizontal(_ now: Date, _ place: Place, _ day: Solar.Day) -> some View {
        let card = !widget.size.isBar
        let barH: CGFloat = card ? 22 : 12
        VStack(alignment: .leading, spacing: card ? 8 : 2) {
            if card {
                let (length, pos) = sunText(now, place, day)
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(length).font(.system(size: 14, weight: .semibold))
                        Text(pos).font(.system(size: 12)).foregroundStyle(Color.secondaryText)
                    }
                    Spacer()
                    Text(Fmt.time(now)).font(.rounded(22)).monospacedDigit()
                }
                Spacer(minLength: 0)
            }
            GeometryReader { geo in
                let w = geo.size.width
                ZStack(alignment: .leading) {
                    Capsule().fill(LinearGradient(gradient: gradient(day), startPoint: .leading, endPoint: .trailing))
                        .overlay(Capsule().stroke(Color.white.opacity(0.2), lineWidth: 1))
                        .frame(height: barH)
                    Capsule().fill(.white).frame(width: 3, height: barH + 8).shadow(radius: 2)
                        .offset(x: fraction(now, day) * w - 1.5)
                }
                .frame(height: barH + 8)
            }
            .frame(height: barH + 8)
            GeometryReader { geo in
                let w = geo.size.width
                let place: (Date) -> CGFloat = { min(max(22, fraction($0, day) * w), w - 22) }
                // A 1-tile bar has no room for both: show the next one.
                let both = widget.size != .bar
                let showRise = both || day.sunrise.map { $0 > now } ?? false || (day.sunset.map { $0 <= now } ?? true)
                let showSet = both || !showRise
                ZStack {
                    if showRise, let rise = day.sunrise { label("sunrise.fill", Fmt.time(rise), big: card).position(x: place(rise), y: geo.size.height / 2) }
                    if showSet, let set = day.sunset { label("sunset.fill", Fmt.time(set), big: card).position(x: place(set), y: geo.size.height / 2) }
                    if card {
                        ForEach([6, 12, 18], id: \.self) { h in
                            Text(String(format: "%02d", h)).font(.system(size: 9, weight: .medium)).foregroundStyle(Color.tertiaryText)
                                .position(x: w * CGFloat(h) / 24, y: geo.size.height / 2)
                                .opacity([day.sunrise, day.sunset].compactMap { $0 }.contains { abs(fraction($0, day) - CGFloat(h) / 24) < 0.09 } ? 0 : 1)
                        }
                    }
                }
            }
            .frame(height: card ? 16 : 12)
        }
    }

    private func label(_ symbol: String, _ text: String, big: Bool) -> some View {
        HStack(spacing: 2) {
            Image(systemName: symbol).symbolRenderingMode(.multicolor).font(.system(size: big ? 11 : 9))
            Text(text).font(.system(size: big ? 11 : 10, weight: .semibold)).monospacedDigit()
        }
        .fixedSize()
    }

    // MARK: Vertical

    @ViewBuilder private func vertical(_ now: Date, _ place: Place, _ day: Solar.Day) -> some View {
        let wide = widget.size == .tall
        let barWidth: CGFloat = wide ? 30 : 14
        VStack(spacing: 6) {
            GeometryReader { geo in
                let h = geo.size.height
                ZStack(alignment: .topLeading) {
                    RoundedRectangle(cornerRadius: barWidth / 2, style: .continuous)
                        .fill(LinearGradient(gradient: gradient(day), startPoint: .top, endPoint: .bottom))
                        .overlay(RoundedRectangle(cornerRadius: barWidth / 2, style: .continuous).stroke(Color.white.opacity(0.2), lineWidth: 1))
                        .frame(width: barWidth, height: h)
                    let y = fraction(now, day) * h
                    Capsule().fill(.white).frame(width: barWidth + 8, height: 3).shadow(radius: 2)
                        .offset(x: -4, y: y - 1.5)
                    if let rise = day.sunrise {
                        marker(symbol: "sunrise.fill", text: Fmt.time(rise), wide: wide)
                            .offset(x: barWidth + (wide ? 6 : 3), y: fraction(rise, day) * h - 9)
                    }
                    if let set = day.sunset {
                        marker(symbol: "sunset.fill", text: Fmt.time(set), wide: wide)
                            .offset(x: barWidth + (wide ? 6 : 3), y: fraction(set, day) * h - 9)
                    }
                    if wide {
                        Text(Fmt.time(now)).font(.system(size: 13, weight: .bold)).monospacedDigit()
                            .offset(x: barWidth + 6, y: min(max(0, y - 8), h - 16))
                            .opacity([day.sunrise, day.sunset].compactMap { $0 }.contains { abs(fraction($0, day) * h - y) < 18 } ? 0 : 1)
                    }
                }
            }
            if wide {
                let (length, pos) = sunText(now, place, day)
                VStack(spacing: 1) {
                    Text(length).font(.system(size: 11, weight: .semibold))
                    Text(pos).font(.system(size: 11)).foregroundStyle(Color.secondaryText)
                }
            }
        }
    }

    private func marker(symbol: String, text: String, wide: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Image(systemName: symbol).symbolRenderingMode(.multicolor).font(.system(size: wide ? 13 : 9))
            Text(text).font(.system(size: wide ? 12 : 9, weight: .semibold)).monospacedDigit().fixedSize()
        }
    }
}
