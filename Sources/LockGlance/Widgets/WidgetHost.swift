import SwiftUI

/// Draws one widget: its card (or none) and the right content view. Widgets that are "hidden when
/// empty" disappear on the lock screen and show faded in the editor. Bars set to fit their content
/// only draw their card around what they show, starting at the widget's left (or top) edge.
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
            Group {
                if widget.fitsContent {
                    if widget.isVertical {
                        styled(content.fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity))
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    } else {
                        styled(content.fixedSize(horizontal: true, vertical: false).frame(maxHeight: .infinity))
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                    }
                } else {
                    styled(content.frame(maxWidth: .infinity, maxHeight: .infinity))
                }
            }
            .environment(\.colorScheme, .dark)
            .opacity(hidden ? 0.4 : 1)
        }
    }

    /// No card: either this widget is set to None, or it follows the global setting and that's "No background".
    private var plain: Bool {
        switch widget.background {
        case .none: true
        case .glass: false
        case .auto: store.config.glass == .none
        }
    }

    @ViewBuilder private func styled<V: View>(_ v: V) -> some View {
        let padded = v.padding(padding).foregroundStyle(.white)
        if plain {
            // Straight on the wallpaper: a soft shadow keeps text readable on light pictures.
            if widget.kind == .photos {
                padded.clipShape(shape).shadow(color: .black.opacity(0.25), radius: 8, y: 3)
            } else {
                padded.shadow(color: .black.opacity(0.55), radius: 3, y: 1)
            }
        } else {
            padded
                .background(GlassCard(shape: shape, context: context))
                .clipShape(shape)
                .shadow(color: .black.opacity(0.18), radius: 10, y: 4)
        }
    }

    private var shape: AnyShape {
        switch widget.size {
        case .bar, .longBar: AnyShape(Capsule())
        case .mini: AnyShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        default: AnyShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        }
    }

    private var padding: EdgeInsets {
        if widget.kind == .photos { return EdgeInsets() }
        switch widget.size {
        case .bar, .longBar:
            return widget.isVertical ? EdgeInsets(top: 16, leading: 6, bottom: 16, trailing: 6)
                                     : EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16)
        case .mini: return EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8)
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
