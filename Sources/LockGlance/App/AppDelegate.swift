import AppKit
import SwiftUI
import ServiceManagement

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem!
    private let monitor = LockMonitor()
    private var settingsWindow: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let img = NSImage(systemSymbolName: "lock.rectangle.stack", accessibilityDescription: "LockGlance")
        img?.isTemplate = true
        statusItem.button?.image = img
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu

        monitor.onLock = { OverlayController.shared.showOnLockScreen() }
        monitor.onUnlock = { OverlayController.shared.hideLockScreen() }
        monitor.onDisplaySleep = { asleep in DataHub.shared.setPaused(asleep) }
        monitor.start()

        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { OverlayController.shared.rebuildIfShowing() }
        }

        if !SkyLight.shared.isAvailable {
            NSLog("LockGlance: SkyLight lock-screen API not available on this macOS; widgets may not appear when locked")
        }
        if ConfigStore.shared.isFirstRun {
            ConfigStore.shared.save()
            openSettings()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        ConfigStore.shared.save()
    }

    // MARK: Menu

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let cfg = ConfigStore.shared.config
        let header = NSMenuItem(title: "LockGlance", action: nil, keyEquivalent: "")
        header.isEnabled = false
        menu.addItem(header)
        if !SkyLight.shared.isAvailable {
            let warn = NSMenuItem(title: "Lock screen access unavailable on this macOS", action: nil, keyEquivalent: "")
            warn.isEnabled = false
            menu.addItem(warn)
        }
        menu.addItem(.separator())
        menu.addItem(item("Show Widgets When Locked", #selector(toggleEnabled), state: cfg.enabled))
        menu.addItem(item("Settings…", #selector(openSettingsAction), key: ","))
        menu.addItem(item("Preview", #selector(preview), key: "p"))
        menu.addItem(item("Lock Screen Now", #selector(lockNow)))
        menu.addItem(.separator())
        menu.addItem(item("Launch at Login", #selector(toggleLogin), state: SMAppService.mainApp.status == .enabled))
        menu.addItem(item("Quit LockGlance", #selector(quit), key: "q"))
    }

    private func item(_ title: String, _ action: Selector, key: String = "", state: Bool? = nil) -> NSMenuItem {
        let i = NSMenuItem(title: title, action: action, keyEquivalent: key)
        i.target = self
        if let state { i.state = state ? .on : .off }
        return i
    }

    @objc private func toggleEnabled() { ConfigStore.shared.config.enabled.toggle() }
    @objc private func openSettingsAction() { openSettings() }
    @objc private func preview() { OverlayController.shared.showPreview() }
    @objc private func quit() { NSApp.terminate(nil) }

    /// Locks like ⌃⌘Q does.
    @objc private func lockNow() {
        let h = dlopen("/System/Library/PrivateFrameworks/login.framework/Versions/Current/login", RTLD_NOW)
        if let sym = dlsym(h, "SACLockScreenImmediate") {
            typealias Fn = @convention(c) () -> Int32
            _ = unsafeBitCast(sym, to: Fn.self)()
        }
    }

    @objc private func toggleLogin() {
        do {
            if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() }
            else { try SMAppService.mainApp.register() }
        } catch {
            let alert = NSAlert(error: error)
            alert.runModal()
        }
    }

    func openSettings() {
        if settingsWindow == nil {
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1240, height: 760),
                             styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                             backing: .buffered, defer: false)
            w.title = "LockGlance"
            w.titlebarAppearsTransparent = true
            w.isReleasedWhenClosed = false
            w.minSize = NSSize(width: 980, height: 620)
            w.contentView = NSHostingView(rootView: SettingsView()
                .environmentObject(ConfigStore.shared)
                .environmentObject(DataHub.shared))
            w.center()
            NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: w, queue: .main) { _ in
                MainActor.assumeIsolated {
                    DataHub.shared.release()
                    ConfigStore.shared.save()
                }
            }
            settingsWindow = w
        }
        if settingsWindow?.isVisible != true { DataHub.shared.acquire(lock: false) }
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }
}
