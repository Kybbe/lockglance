import SwiftUI

/// Draws one widget: its card and the right content view. Widgets that are "hidden when empty"
/// disappear on the lock screen and show faded in the editor.
struct WidgetHost: View {
    let widget: WidgetInstance
    let context: WidgetContext
    @EnvironmentObject var hub: DataHub
    @EnvironmentObject var store: ConfigStore

    var body: some View {
        let hidden = isEmptyAndHidden
        if hidden && context == .lock {
            Color.clear
        } else {
            content
                .padding(padding)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(GlassCard(shape: shape, context: context))
                .clipShape(shape)
                .foregroundStyle(.white)
                .environment(\.colorScheme, .dark)
                .opacity(hidden ? 0.4 : 1)
                .shadow(color: .black.opacity(0.18), radius: 10, y: 4)
        }
    }

    private var shape: AnyShape {
        switch widget.size {
        case .miniBar: AnyShape(Capsule())
        case .mini: AnyShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        default: AnyShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        }
    }

    private var padding: EdgeInsets {
        if widget.kind == .photos { return EdgeInsets() }
        switch widget.size {
        case .miniBar: return EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16)
        case .mini: return EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8)
        case .vertical: return EdgeInsets(top: 14, leading: 10, bottom: 14, trailing: 10)
        default: return EdgeInsets(top: 14, leading: 16, bottom: 14, trailing: 16)
        }
    }

    private var isEmptyAndHidden: Bool {
        guard widget.options.hideWhenEmpty == true else { return false }
        switch widget.kind {
        case .nextEvent: return NextEventWidget.upcoming(hub.events, includeAllDay: widget.options.includeAllDay ?? false).isEmpty
        case .nowPlaying: return hub.nowPlaying == nil
        case .rainBar:
            guard let w = hub.weather else { return true }
            return !RainBarWidget.analyse(w, hours: widget.options.hours ?? 6, celsius: store.config.celsius).hasRain
        case .agents: return hub.agents.isEmpty
        case .devices: return hub.devices.isEmpty
        default: return false
        }
    }

    @ViewBuilder private var content: some View {
        switch widget.kind {
        case .clock: ClockWidget(widget: widget)
        case .worldClock: WorldClockWidget(widget: widget)
        case .calendar: CalendarWidget(widget: widget)
        case .nextEvent: NextEventWidget(widget: widget)
        case .photos: PhotosWidget(widget: widget)
        case .nowPlaying: NowPlayingWidget(widget: widget)
        case .weather: WeatherWidget(widget: widget)
        case .rainBar: RainBarWidget(widget: widget)
        case .dayBar: DayBarWidget(widget: widget)
        case .battery: BatteryWidget(widget: widget)
        case .system: SystemWidget(widget: widget)
        case .devices: DevicesWidget(widget: widget)
        case .tickerBar: TickerBarWidget(widget: widget)
        case .stockChart: StockChartWidget(widget: widget)
        case .agents: AgentsWidget(widget: widget)
        case .claudeUsage: ClaudeUsageWidget(widget: widget)
        }
    }
}
