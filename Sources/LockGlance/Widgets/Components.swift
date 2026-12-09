import SwiftUI
import AppKit

enum WidgetContext { case lock, editor }

private struct GlassBlendingKey: EnvironmentKey {
    static let defaultValue: NSVisualEffectView.BlendingMode = .withinWindow
}

extension EnvironmentValues {
    var glassBlending: NSVisualEffectView.BlendingMode {
        get { self[GlassBlendingKey.self] }
        set { self[GlassBlendingKey.self] = newValue }
    }
}

/// A blur of whatever is behind the window (the lock screen wallpaper). Always "active", because the
/// lock screen windows are never the key window and an inactive effect view would show no blur.
struct VisualEffect: NSViewRepresentable {
    var material: NSVisualEffectView.Material = .hudWindow
    var blending: NSVisualEffectView.BlendingMode = .behindWindow

    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = material
        v.blendingMode = blending
        v.state = .active
        v.isEmphasized = false
        return v
    }

    func updateNSView(_ v: NSVisualEffectView, context: Context) {
        v.material = material
        v.blendingMode = blending
    }
}

struct GlassCard: View {
    let shape: AnyShape
    let context: WidgetContext
    @EnvironmentObject var store: ConfigStore

    var body: some View {
        let cfg = store.config
        ZStack {
            switch cfg.glass {
            case .frosted, .none: // .none only reaches here for widgets set to Glass explicitly
                blur
            case .clear:
                shape.fill(Color.black.opacity(0.2))
            case .tinted:
                blur
                shape.fill(cfg.tint.color)
            }
        }
        .clipShape(shape)
        .overlay(shape.stroke(Color.white.opacity(0.16), lineWidth: 1))
    }

    @ViewBuilder private var blur: some View {
        if context == .lock {
            VisualEffect(material: .hudWindow, blending: .behindWindow)
        } else {
            // The editor shows scaled-down widgets; a SwiftUI material blurs the wallpaper image behind them.
            Rectangle().fill(.ultraThinMaterial)
        }
    }
}

// MARK: - Small building blocks

extension Color {
    static let secondaryText = Color.white.opacity(0.68)
    static let tertiaryText = Color.white.opacity(0.45)
    static let up = Color(red: 0.32, green: 0.85, blue: 0.45)
    static let down = Color(red: 1.0, green: 0.38, blue: 0.35)

    /// Green below 70 %, yellow to 90 %, red above.
    static func level(_ fraction: Double) -> Color {
        fraction >= 0.9 ? .down : fraction >= 0.7 ? Color(red: 1, green: 0.8, blue: 0.25) : .up
    }
}

extension Font {
    static func rounded(_ size: CGFloat, _ weight: Font.Weight = .semibold) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }
}

struct Ring: View {
    let fraction: Double
    var color: Color = .white
    var lineWidth: CGFloat = 6

    var body: some View {
        ZStack {
            Circle().stroke(Color.white.opacity(0.15), lineWidth: lineWidth)
            Circle().trim(from: 0, to: max(0.001, min(1, fraction)))
                .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .padding(lineWidth / 2)
    }
}

struct MeterBar: View {
    let fraction: Double
    var color: Color = .white
    var height: CGFloat = 6

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.15))
                Capsule().fill(color).frame(width: max(height, geo.size.width * max(0, min(1, fraction))))
            }
        }
        .frame(height: height)
    }
}

struct Sparkline: View {
    let values: [Double]
    var color: Color = .white
    var baseline: Double? = nil
    var fill = true

    var body: some View {
        GeometryReader { geo in
            let lo = min(values.min() ?? 0, baseline ?? .infinity)
            let hi = max(values.max() ?? 1, baseline ?? -.infinity)
            let span = max(hi - lo, 1e-9)
            let pt: (Int, Double) -> CGPoint = { i, v in
                CGPoint(x: values.count > 1 ? geo.size.width * CGFloat(i) / CGFloat(values.count - 1) : 0,
                        y: geo.size.height * (1 - CGFloat((v - lo) / span)))
            }
            ZStack {
                if let baseline {
                    Path { p in
                        let y = geo.size.height * (1 - CGFloat((baseline - lo) / span))
                        p.move(to: CGPoint(x: 0, y: y)); p.addLine(to: CGPoint(x: geo.size.width, y: y))
                    }
                    .stroke(Color.white.opacity(0.3), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                }
                if fill, values.count > 1 {
                    Path { p in
                        p.move(to: CGPoint(x: 0, y: geo.size.height))
                        for (i, v) in values.enumerated() { p.addLine(to: pt(i, v)) }
                        p.addLine(to: CGPoint(x: geo.size.width, y: geo.size.height))
                        p.closeSubpath()
                    }
                    .fill(LinearGradient(colors: [color.opacity(0.35), color.opacity(0)], startPoint: .top, endPoint: .bottom))
                }
                Path { p in
                    for (i, v) in values.enumerated() { i == 0 ? p.move(to: pt(i, v)) : p.addLine(to: pt(i, v)) }
                }
                .stroke(color, style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
            }
        }
    }
}

/// A spinning arc, for agents that are working.
struct Spinner: View {
    var color: Color = .white
    var size: CGFloat = 14

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 20)) { ctx in
            let angle = ctx.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.2) / 1.2 * 360
            Circle().trim(from: 0.08, to: 0.75)
                .stroke(color, style: StrokeStyle(lineWidth: size / 6.5, lineCap: .round))
                .rotationEffect(.degrees(angle))
        }
        .frame(width: size, height: size)
    }
}

struct VerticalMeter: View {
    let fraction: Double
    var color: Color = .white
    var width: CGFloat = 6

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .bottom) {
                Capsule().fill(Color.white.opacity(0.15))
                Capsule().fill(color).frame(height: max(width, geo.size.height * max(0, min(1, fraction))))
            }
        }
        .frame(width: width)
    }
}

/// A centred hint for a widget that has nothing to show yet. `compact` puts it on one line, for bars.
struct Placeholder: View {
    let symbol: String
    let text: String
    var compact = false

    var body: some View {
        if compact {
            HStack(spacing: 6) {
                Image(systemName: symbol).font(.system(size: 13, weight: .medium)).foregroundStyle(Color.tertiaryText)
                if !text.isEmpty {
                    Text(text).font(.system(size: 12, weight: .medium)).foregroundStyle(Color.secondaryText).lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            regular
        }
    }

    private var regular: some View {
        VStack(spacing: 6) {
            Image(systemName: symbol).font(.system(size: 20, weight: .medium)).foregroundStyle(Color.tertiaryText)
            Text(text).font(.system(size: 12, weight: .medium)).foregroundStyle(Color.secondaryText)
                .multilineTextAlignment(.center).lineLimit(3)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

enum Fmt {
    static func time(_ d: Date, tz: TimeZone? = nil) -> String {
        var f = Date.FormatStyle.dateTime.hour().minute()
        if let tz { f.timeZone = tz }
        return d.formatted(f)
    }

    /// "in 40 min", "in 2 h 5 min"
    static func relative(_ interval: TimeInterval) -> String {
        let m = Int((interval / 60).rounded(.up))
        if m < 1 { return "now" }
        if m < 60 { return "in \(m) min" }
        let h = m / 60, r = m % 60
        return r == 0 ? "in \(h) h" : "in \(h) h \(r) min"
    }

    /// "40m", "2h", "2h 5m"
    static func short(_ interval: TimeInterval) -> String {
        let m = Int((interval / 60).rounded(.up))
        if m < 1 { return "now" }
        if m < 60 { return "\(m)m" }
        return m % 60 == 0 ? "\(m / 60)h" : "\(m / 60)h \(m % 60)m"
    }

    /// "12 min", "1 h 5 min"
    static func duration(_ interval: TimeInterval) -> String {
        let m = max(0, Int(interval / 60))
        if m < 60 { return "\(m) min" }
        return "\(m / 60) h \(m % 60) min"
    }

    static func dayLabel(_ d: Date) -> String {
        let cal = Calendar.current
        if cal.isDateInToday(d) { return "Today" }
        if cal.isDateInTomorrow(d) { return "Tomorrow" }
        return d.formatted(.dateTime.weekday(.wide))
    }

    static func price(_ v: Double) -> String {
        v.formatted(.number.precision(.fractionLength(v >= 1000 ? 0 : v >= 1 ? 2 : 4)))
    }

    static func percent(_ v: Double, signed: Bool = true) -> String {
        let s = abs(v).formatted(.number.precision(.fractionLength(2)))
        guard signed else { return "\(s)%" }
        return (v >= 0 ? "+" : "−") + s + "%"
    }

    static func bytesPerSec(_ v: Double) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(v), countStyle: .binary) + "/s"
    }

    static func bytes(_ v: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: v, countStyle: .binary)
    }
}
