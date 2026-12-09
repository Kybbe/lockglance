import AppKit
import SwiftUI

/// A full-screen, transparent window that draws the widgets.
final class OverlayWindow: NSWindow {
    var interactive = false
    var onClose: (() -> Void)?
    override var canBecomeKey: Bool { interactive }
    override var canBecomeMain: Bool { false }

    override func keyDown(with event: NSEvent) {
        if interactive, event.keyCode == 53 { onClose?() } else { super.keyDown(with: event) } // Esc
    }
}

/// Shows the widgets on the lock screen (or as a preview over the desktop) and removes them again.
@MainActor
final class OverlayController {
    static let shared = OverlayController()

    private var lockWindows: [OverlayWindow] = []
    private var previewWindows: [OverlayWindow] = []

    var isShowingLock: Bool { !lockWindows.isEmpty }

    private func screens() -> [NSScreen] {
        let cfg = ConfigStore.shared.config
        if cfg.displays == .all { return NSScreen.screens }
        return [NSScreen.screens.first ?? NSScreen.main].compactMap { $0 }
    }

    private func makeWindow(for screen: NSScreen, preview: Bool) -> OverlayWindow {
        let w = OverlayWindow(contentRect: screen.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        w.isReleasedWhenClosed = false
        w.isOpaque = false
        w.backgroundColor = .clear
        w.hasShadow = false
        w.ignoresMouseEvents = !preview
        w.interactive = preview
        w.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        w.level = preview ? .screenSaver : NSWindow.Level(rawValue: Int(CGShieldingWindowLevel()) + 1)
        w.animationBehavior = .none
        let root = OverlayRoot(screenSize: screen.frame.size, preview: preview, onClose: { [weak self] in self?.hidePreview() })
            .environmentObject(ConfigStore.shared)
            .environmentObject(DataHub.shared)
        let host = NSHostingView(rootView: root)
        host.frame = NSRect(origin: .zero, size: screen.frame.size)
        w.contentView = host
        w.setFrame(screen.frame, display: true)
        return w
    }

    // MARK: Lock screen

    func showOnLockScreen() {
        guard ConfigStore.shared.config.enabled, lockWindows.isEmpty else { return }
        hidePreview()
        DataHub.shared.acquire(lock: true)
        for screen in screens() {
            let w = makeWindow(for: screen, preview: false)
            w.orderFrontRegardless()
            SkyLight.shared.moveToLockScreen(w)
            lockWindows.append(w)
        }
    }

    func hideLockScreen() {
        guard !lockWindows.isEmpty else { return }
        lockWindows.forEach { $0.orderOut(nil); $0.close() }
        lockWindows = []
        DataHub.shared.release()
    }

    /// The displays changed while locked: rebuild the windows.
    func rebuildIfShowing() {
        guard isShowingLock else { return }
        lockWindows.forEach { $0.orderOut(nil); $0.close() }
        lockWindows = []
        DataHub.shared.release()
        showOnLockScreen()
    }

    // MARK: Preview

    func showPreview() {
        guard previewWindows.isEmpty, lockWindows.isEmpty else { return }
        DataHub.shared.acquire(lock: false)
        for screen in screens() {
            let w = makeWindow(for: screen, preview: true)
            w.onClose = { [weak self] in self?.hidePreview() }
            w.makeKeyAndOrderFront(nil)
            previewWindows.append(w)
        }
        NSApp.activate(ignoringOtherApps: true)
    }

    func hidePreview() {
        guard !previewWindows.isEmpty else { return }
        previewWindows.forEach { $0.orderOut(nil); $0.close() }
        previewWindows = []
        DataHub.shared.release()
    }
}

/// What every overlay window shows: the widgets at their positions, plus a wallpaper backdrop in preview.
struct OverlayRoot: View {
    let screenSize: CGSize
    let preview: Bool
    let onClose: () -> Void
    @EnvironmentObject var store: ConfigStore

    var body: some View {
        ZStack(alignment: .topLeading) {
            if preview {
                WallpaperBackdrop()
                    .onTapGesture { onClose() }
                Text("Preview — click anywhere or press Esc to close")
                    .font(.callout).foregroundStyle(.white.opacity(0.8))
                    .padding(.horizontal, 14).padding(.vertical, 8)
                    .background(.black.opacity(0.35), in: Capsule())
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                    .padding(.bottom, 30)
                    .allowsHitTesting(false)
            }
            LayoutCanvas(widgets: store.config.widgets, screenSize: screenSize, scale: 1, context: .lock)
                .allowsHitTesting(false)
        }
        .frame(width: screenSize.width, height: screenSize.height)
        .environment(\.glassBlending, .behindWindow)
    }
}

/// Places widgets at their fractional positions, kept fully on screen.
struct LayoutCanvas: View {
    let widgets: [WidgetInstance]
    let screenSize: CGSize
    let scale: CGFloat
    let context: WidgetContext

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.clear
            ForEach(widgets) { w in
                let size = w.size.points
                let origin = LayoutCanvas.origin(of: w, in: screenSize)
                WidgetHost(widget: w, context: context)
                    .frame(width: size.width, height: size.height)
                    .scaleEffect(scale, anchor: .topLeading)
                    .frame(width: size.width * scale, height: size.height * scale, alignment: .topLeading)
                    .offset(x: origin.x * scale, y: origin.y * scale)
            }
        }
        .frame(width: screenSize.width * scale, height: screenSize.height * scale, alignment: .topLeading)
    }

    static func origin(of w: WidgetInstance, in screen: CGSize) -> CGPoint {
        let s = w.size.points
        return CGPoint(x: min(max(0, w.x * screen.width), max(0, screen.width - s.width)),
                       y: min(max(0, w.y * screen.height), max(0, screen.height - s.height)))
    }
}

/// The desktop picture, used behind the preview and the layout editor so widgets look as they will.
struct WallpaperBackdrop: View {
    var body: some View {
        GeometryReader { geo in
            if let img = Wallpaper.image() {
                Image(nsImage: img).resizable().aspectRatio(contentMode: .fill)
                    .frame(width: geo.size.width, height: geo.size.height).clipped()
            } else {
                LinearGradient(colors: [Color(red: 0.12, green: 0.16, blue: 0.3), Color(red: 0.35, green: 0.25, blue: 0.4)],
                               startPoint: .top, endPoint: .bottom)
            }
        }
    }
}

enum Wallpaper {
    private static var cache: (URL, NSImage)?

    static func image() -> NSImage? {
        guard let screen = NSScreen.main ?? NSScreen.screens.first,
              let url = NSWorkspace.shared.desktopImageURL(for: screen) else { return nil }
        if let c = cache, c.0 == url { return c.1 }
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir), !isDir.boolValue,
              let img = NSImage(contentsOf: url) else { return nil }
        cache = (url, img)
        return img
    }
}
