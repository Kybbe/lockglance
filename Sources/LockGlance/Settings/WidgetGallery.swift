import SwiftUI

/// The left sidebar: every widget drawn as it would look, in the size the filter at the top picks.
/// Click one to add it, or drag it onto the layout.
struct WidgetGallery: View {
    let onAdd: (WidgetInstance) -> Void
    @Local private var shape = ShapeFilter.all
    @Local private var tileSize: WidgetSize? = nil
    @Local private var barLength: WidgetSize? = nil
    @Local private var vertical = false

    static let width: CGFloat = 268
    private let previewWidth: CGFloat = width - 40
    private let previewMaxHeight: CGFloat = 190

    enum ShapeFilter: String, CaseIterable { case all = "All", tiles = "Tiles", bars = "Bars" }

    static let tileSizes: [(WidgetSize, String)] = [(.mini, "¼"), (.small, "1"), (.medium, "2"), (.large, "3"), (.tall, "1×2"), (.big, "2×2")]
    static let barLengths: [(WidgetSize, String)] = [(.bar, "1"), (.longBar, "2")]

    var body: some View {
        VStack(spacing: 0) {
            filters
                .padding(.horizontal, 14).padding(.top, 34).padding(.bottom, 10)
            Divider()
            ScrollView {
                LazyVStack(spacing: 18) {
                    let items = WidgetKind.allCases.compactMap(sample)
                    ForEach(items, id: \.kind) { w in item(w) }
                    if items.isEmpty {
                        Text("No widget comes in this size.").font(.callout).foregroundStyle(.white.opacity(0.8)).padding(.top, 30)
                    }
                }
                .padding(.vertical, 16)
                .frame(maxWidth: .infinity)
            }
            .background {
                WallpaperBackdrop().overlay(Color.black.opacity(0.35)).blur(radius: 6).clipped()
            }
        }
        .frame(width: Self.width)
    }

    // MARK: Filters

    private var filters: some View {
        VStack(alignment: .leading, spacing: 8) {
            Picker("", selection: $shape) {
                ForEach(ShapeFilter.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented).labelsHidden()
            .frame(maxWidth: .infinity)

            switch shape {
            case .all:
                hint("Each widget in its default size. Click to add, or drag onto the layout.")
            case .tiles:
                chips(selection: $tileSize, options: Self.tileSizes)
                hint(tileSize.map { "\($0.label). Click it again for every size." } ?? "Pick a size, or see each widget's first tile size.")
            case .bars:
                HStack(spacing: 4) {
                    ForEach(Self.barLengths, id: \.0) { size, label in
                        chip(label, selected: barLength == size, help: size.label) { barLength = barLength == size ? nil : size }
                    }
                    Divider().frame(height: 16).padding(.horizontal, 4)
                    chip(systemImage: "arrow.left.and.right", selected: !vertical, help: "Horizontal") { vertical = false }
                    chip(systemImage: "arrow.up.and.down", selected: vertical, help: "Vertical") { vertical = true }
                }
                hint(barLength.map { "\($0.label), \(vertical ? "vertical" : "horizontal")." } ?? "Pick a length, or see each widget's first bar size.")
            }
        }
    }

    private func hint(_ text: String) -> some View {
        Text(text).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }

    /// One row of size chips; clicking the selected one again clears it (any size).
    private func chips(selection: Binding<WidgetSize?>, options: [(WidgetSize, String)]) -> some View {
        HStack(spacing: 4) {
            ForEach(options, id: \.0) { size, label in
                chip(label, selected: selection.wrappedValue == size, help: size.label) {
                    selection.wrappedValue = selection.wrappedValue == size ? nil : size
                }
            }
        }
    }

    private func chip(_ title: String? = nil, systemImage: String? = nil, selected: Bool, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Group {
                if let systemImage { Image(systemName: systemImage) } else { Text(title ?? "") }
            }
            .font(.callout.weight(selected ? .semibold : .regular))
            .foregroundStyle(selected ? Color.white : Color.primary)
            .frame(maxWidth: .infinity, minHeight: 24)
            .background(RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(selected ? Color.accentColor : Color.primary.opacity(0.08)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(help)
    }

    // MARK: Items

    /// The widget as the filter wants it, or nil when this kind doesn't come in that size.
    private func sample(_ kind: WidgetKind) -> WidgetInstance? {
        let size: WidgetSize?
        switch shape {
        case .all: size = kind.sizes[0]
        case .tiles: size = tileSize.map { kind.sizes.contains($0) ? $0 : nil } ?? kind.sizes.first { !$0.isBar }
        case .bars: size = barLength.map { kind.sizes.contains($0) ? $0 : nil } ?? kind.sizes.first { $0.isBar }
        }
        guard let size else { return nil }
        var w = WidgetInstance.new(kind)
        w.id = Self.previewID(kind)
        w.size = size
        if size.isBar { w.options.vertical = shape == .bars ? vertical : (w.options.vertical ?? false) }
        return w
    }

    /// Stable per kind, so previews don't start over on every redraw.
    private static func previewID(_ kind: WidgetKind) -> UUID {
        let n = WidgetKind.allCases.firstIndex(of: kind) ?? 0
        return UUID(uuidString: String(format: "00000000-0000-0000-0000-%012d", n))!
    }

    private func item(_ w: WidgetInstance) -> some View {
        var shown = w
        shown.options.hideWhenEmpty = false   // show it, not the faded "hidden when empty" look
        let size = w.frameSize
        let scale = min(1, previewWidth / size.width, previewMaxHeight / size.height)
        return Button { onAdd(w) } label: {
            VStack(spacing: 7) {
                WidgetHost(widget: shown, context: .editor)
                    .frame(width: size.width, height: size.height)
                    .scaleEffect(scale, anchor: .topLeading)
                    .frame(width: size.width * scale, height: size.height * scale, alignment: .topLeading)
                    .allowsHitTesting(false)
                HStack(spacing: 4) {
                    Text(w.kind.title).fontWeight(.medium)
                    Text("· \(w.size.label)").foregroundStyle(.white.opacity(0.65))
                }
                .font(.caption)
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.5), radius: 2, y: 1)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Add \(w.kind.title)")
        .draggable(GalleryDrag(w).encoded) {
            WidgetHost(widget: shown, context: .editor)
                .frame(width: size.width, height: size.height)
                .scaleEffect(scale)
                .frame(width: size.width * scale, height: size.height * scale)
        }
    }
}

/// What a drag from the gallery carries: the kind, size and direction, as plain text.
struct GalleryDrag {
    let kind: WidgetKind
    let size: WidgetSize
    let vertical: Bool

    init(_ w: WidgetInstance) { kind = w.kind; size = w.size; vertical = w.isVertical }

    init?(_ text: String) {
        let p = text.split(separator: "|").map(String.init)
        guard p.count == 4, p[0] == "lockglance-widget", let k = WidgetKind(rawValue: p[1]),
              let s = WidgetSize(rawValue: p[2]), k.sizes.contains(s) else { return nil }
        kind = k; size = s; vertical = p[3] == "v"
    }

    var encoded: String { "lockglance-widget|\(kind.rawValue)|\(size.rawValue)|\(vertical ? "v" : "h")" }

    func instance(x: Double, y: Double) -> WidgetInstance {
        var w = WidgetInstance.new(kind, x: x, y: y)
        w.size = size
        if size.isBar { w.options.vertical = vertical }
        return w
    }
}
