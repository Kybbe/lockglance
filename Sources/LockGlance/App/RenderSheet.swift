import SwiftUI
import AppKit

/// `LockGlance --render out.png`: draws every widget in every size onto one image, with live data.
/// For checking layouts without locking the Mac.
@MainActor
enum RenderSheet {
    static func run(to path: String) async {
        let hub = DataHub.shared
        let store = ConfigStore.shared
        store.persistenceEnabled = false
        var cfg = store.config
        if cfg.location == nil {
            cfg.location = Place(name: "Stockholm", region: "Sweden", latitude: 59.33, longitude: 18.07, timeZone: "Europe/Stockholm")
        }
        // Every kind × size, laid out in rows (in memory only; the saved config isn't touched).
        var widgets: [WidgetInstance] = []
        for kind in WidgetKind.allCases {
            for size in kind.sizes {
                for vertical in size.isBar ? [false, true] : [false] {
                    for style in kind.styles.isEmpty ? [""] : kind.styles.map(\.id) {
                        var w = WidgetInstance.new(kind)
                        w.size = size
                        w.options.vertical = vertical
                        if !style.isEmpty { w.options.style = style }
                        widgets.append(w)
                    }
                }
            }
        }
        cfg.widgets = widgets
        store.config = cfg
        hub.acquire(lock: false)
        try? await Task.sleep(for: .seconds(6))

        let sheet = Sheet(widgets: widgets).environmentObject(store).environmentObject(hub)
        let r = ImageRenderer(content: sheet)
        r.scale = 1
        guard let img = r.nsImage, let tiff = img.tiffRepresentation,
              let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) else {
            print("render failed"); return
        }
        try? png.write(to: URL(fileURLWithPath: path))
        print("wrote \(path)")
    }

    struct Sheet: View {
        let widgets: [WidgetInstance]
        var body: some View {
            let rows = Dictionary(grouping: widgets, by: \.kind)
            VStack(alignment: .leading, spacing: 18) {
                ForEach(WidgetKind.allCases) { kind in
                    HStack(alignment: .top, spacing: 18) {
                        Text(kind.title).font(.system(size: 13, weight: .bold)).foregroundStyle(.white).frame(width: 90, alignment: .leading)
                        ForEach(rows[kind] ?? []) { w in
                            WidgetHost(widget: w, context: .editor)
                                .frame(width: w.frameSize.width, height: w.frameSize.height)
                        }
                    }
                }
            }
            .padding(24)
            .background(LinearGradient(colors: [Color(red: 0.15, green: 0.22, blue: 0.4), Color(red: 0.45, green: 0.3, blue: 0.45)],
                                       startPoint: .topLeading, endPoint: .bottomTrailing))
        }
    }
}
