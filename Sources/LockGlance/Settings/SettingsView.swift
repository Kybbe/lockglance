import SwiftUI
import AppKit

struct SettingsView: View {
    @EnvironmentObject var store: ConfigStore
    @EnvironmentObject var hub: DataHub
    @Local private var selection: UUID?
    @Local private var tab = Tab.widget

    enum Tab: String, CaseIterable { case widget = "Widget", general = "General" }

    var body: some View {
        HStack(spacing: 0) {
            WidgetGallery(onAdd: add)
                .background(.background.opacity(0.4))

            Divider()

            VStack(spacing: 12) {
                toolbar
                LayoutEditor(selection: $selection, onDrop: { w in store.config.widgets.append(w); selection = w.id })
                Text("Drag widgets to arrange them; they snap to a grid where tiles line up. The dashed areas are where macOS draws its clock and login. Widgets appear when you lock the Mac (⌃⌘Q).")
                    .font(.caption).foregroundStyle(.secondary)
            }
            .padding(.top, 34)
            .padding([.horizontal, .bottom], 18)
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            Divider()

            VStack(spacing: 0) {
                Picker("", selection: $tab) {
                    ForEach(Tab.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .padding(.horizontal, 16).padding(.top, 34).padding(.bottom, 4)

                if tab == .widget {
                    if let id = selection, let binding = store.binding(for: id) {
                        WidgetInspector(widget: binding, onRemove: { remove(id) }, onDuplicate: { duplicate(id) })
                            .id(id)
                    } else {
                        VStack(spacing: 8) {
                            Image(systemName: "cursorarrow.click.2").font(.largeTitle).foregroundStyle(.tertiary)
                            Text("Select a widget to change it,\nor add one from the list on the left.").multilineTextAlignment(.center).foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                } else {
                    GeneralSettings()
                }
            }
            .frame(width: 360)
            .background(.background.opacity(0.4))
        }
        .onChange(of: selection) { _, new in if new != nil { tab = .widget } }
    }

    private var toolbar: some View {
        HStack(spacing: 10) {
            Button { OverlayController.shared.showPreview() } label: { Label("Preview", systemImage: "eye") }

            Spacer()

            Toggle("Show widgets when locked", isOn: $store.config.enabled)
                .toggleStyle(.switch)
        }
    }

    /// Adds a copy of a gallery widget in the middle-left, slightly offset each time so they don't stack exactly.
    private func add(_ sample: WidgetInstance) {
        let n = Double(store.config.widgets.count % 6)
        var w = sample
        w.id = UUID()
        w.x = 0.08 + n * 0.02
        w.y = 0.36 + n * 0.03
        store.config.widgets.append(w)
        selection = w.id
    }

    private func remove(_ id: UUID) {
        store.config.widgets.removeAll { $0.id == id }
        selection = nil
    }

    private func duplicate(_ id: UUID) {
        guard var w = store.config.widgets.first(where: { $0.id == id }) else { return }
        w.id = UUID()
        w.x = min(0.9, w.x + 0.02); w.y = min(0.9, w.y + 0.03)
        store.config.widgets.append(w)
        selection = w.id
    }
}

// MARK: - Layout editor

struct LayoutEditor: View {
    @Binding var selection: UUID?
    var onDrop: (WidgetInstance) -> Void = { _ in }
    @EnvironmentObject var store: ConfigStore
    @Local private var dragStart: [UUID: CGPoint] = [:]

    private var screen: CGSize {
        (NSScreen.screens.first ?? NSScreen.main)?.frame.size ?? CGSize(width: 1512, height: 982)
    }

    var body: some View {
        GeometryReader { geo in
            let scale = min(geo.size.width / screen.width, geo.size.height / screen.height)
            let canvas = CGSize(width: screen.width * scale, height: screen.height * scale)
            ZStack(alignment: .topLeading) {
                WallpaperBackdrop()
                    .frame(width: canvas.width, height: canvas.height)
                    .contentShape(Rectangle())
                    .onTapGesture { selection = nil }
                zones(canvas)
                ForEach(store.config.widgets) { w in
                    widgetView(w, scale: scale)
                }
            }
            .frame(width: canvas.width, height: canvas.height, alignment: .topLeading)
            .dropDestination(for: String.self) { items, at in
                guard let drag = items.lazy.compactMap(GalleryDrag.init).first else { return false }
                // Centre the widget under the pointer, on the same 18 pt grid as dragging.
                let size = drag.size.points(vertical: drag.vertical && drag.size.isBar)
                let grid: CGFloat = 18
                var x = ((at.x / scale - size.width / 2) / grid).rounded() * grid
                var y = ((at.y / scale - size.height / 2) / grid).rounded() * grid
                x = min(max(0, x), screen.width - size.width)
                y = min(max(0, y), screen.height - size.height)
                onDrop(drag.instance(x: Double(x / screen.width), y: Double(y / screen.height)))
                return true
            }
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(.separator))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .focusable()
            .focusEffectDisabled()
            .onDeleteCommand {
                if let id = selection { store.config.widgets.removeAll { $0.id == id }; selection = nil }
            }
        }
    }

    private func widgetView(_ w: WidgetInstance, scale: CGFloat) -> some View {
        let size = w.frameSize
        let o = LayoutCanvas.origin(of: w, in: screen)
        let selected = selection == w.id
        return WidgetHost(widget: w, context: .editor)
            .frame(width: size.width, height: size.height)
            .scaleEffect(scale, anchor: .topLeading)
            .frame(width: size.width * scale, height: size.height * scale, alignment: .topLeading)
            .overlay(
                RoundedRectangle(cornerRadius: (w.size.isBar ? min(size.width, size.height) / 2 : 24) * scale + 3, style: .continuous)
                    .stroke(Color.accentColor, lineWidth: selected ? 2.5 : 0)
                    .padding(-3)
            )
            .contentShape(Rectangle())
            .offset(x: o.x * scale, y: o.y * scale)
            .gesture(
                DragGesture(minimumDistance: 1)
                    .onChanged { v in
                        if dragStart[w.id] == nil { dragStart[w.id] = o; selection = w.id }
                        guard let start = dragStart[w.id], let i = store.config.widgets.firstIndex(where: { $0.id == w.id }) else { return }
                        // 18 pt steps: a tile plus its gap (180) is exactly 10 steps, so tiles line up.
                        let grid: CGFloat = 18
                        var nx = ((start.x + v.translation.width / scale) / grid).rounded() * grid
                        var ny = ((start.y + v.translation.height / scale) / grid).rounded() * grid
                        nx = min(max(0, nx), screen.width - size.width)
                        ny = min(max(0, ny), screen.height - size.height)
                        store.config.widgets[i].x = Double(nx / screen.width)
                        store.config.widgets[i].y = Double(ny / screen.height)
                    }
                    .onEnded { _ in dragStart[w.id] = nil }
            )
            .simultaneousGesture(TapGesture().onEnded { selection = w.id })
    }

    /// Roughly where macOS draws the large clock and the login controls on the lock screen.
    private func zones(_ canvas: CGSize) -> some View {
        ZStack(alignment: .topLeading) {
            zone("macOS clock", CGRect(x: 0.33, y: 0.06, width: 0.34, height: 0.24), canvas)
            zone("Login", CGRect(x: 0.41, y: 0.79, width: 0.18, height: 0.16), canvas)
        }
        .allowsHitTesting(false)
    }

    private func zone(_ label: String, _ r: CGRect, _ canvas: CGSize) -> some View {
        RoundedRectangle(cornerRadius: 10)
            .strokeBorder(Color.white.opacity(0.45), style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
            .background(RoundedRectangle(cornerRadius: 10).fill(Color.black.opacity(0.12)))
            .overlay(Text(label).font(.caption2.weight(.semibold)).foregroundStyle(.white.opacity(0.7)))
            .frame(width: r.width * canvas.width, height: r.height * canvas.height)
            .offset(x: r.minX * canvas.width, y: r.minY * canvas.height)
    }
}
