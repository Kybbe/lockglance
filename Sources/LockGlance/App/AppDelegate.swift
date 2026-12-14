import AppKit
import SwiftUI
import ServiceManagement
import Combine

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem?
    private let monitor = LockMonitor()
    private let lockedDisplayKeeper = LockedDisplayKeeper()
    private var lockedDisplaySettingsSubscription: AnyCancellable?
    private var settingsWindow: NSWindow?
    private var appearanceSub: AnyCancellable?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.applicationIconImage = AppIcon.image(size: 512)
        NSApp.mainMenu = makeMainMenu()
        applyPresence(ConfigStore.shared.config)
        appearanceSub = ConfigStore.shared.$config
            .map { ($0.showInDock, $0.showMenuBarIcon) }
            .removeDuplicates { $0 == $1 }
            .dropFirst()
            .sink { [weak self] _ in
                // $config publishes before the value is stored; apply on the next turn.
                DispatchQueue.main.async { self?.applyPresence(ConfigStore.shared.config) }
            }

        let displayKeeper = lockedDisplayKeeper
        monitor.onLock = {
            OverlayController.shared.showOnLockScreen()
            displayKeeper.screenLocked()
        }
        monitor.onUnlock = {
            OverlayController.shared.hideLockScreen()
            displayKeeper.screenUnlocked()
        }
        monitor.onDisplaySleep = { asleep in
            DataHub.shared.setPaused(asleep)
            if !asleep { displayKeeper.displayWoke() }
        }
        lockedDisplaySettingsSubscription = ConfigStore.shared.$config
            .map { "\($0.lockedDisplayMinutes)|\($0.lockedDisplayOnBattery)|\($0.lockedDisplayWhileAgentsWork)|\($0.enabled)" }
            .removeDuplicates()
            .dropFirst()
            .sink { _ in DispatchQueue.main.async { displayKeeper.settingsChanged() } }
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

    /// Opening the app again (Dock, Finder, Spotlight) shows Settings, so it's reachable even with the
    /// menu bar icon hidden.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        openSettings()
        return true
    }

    // MARK: Dock and menu bar

    private func applyPresence(_ cfg: AppConfig) {
        // Both can be off: opening the app again (Applications, Spotlight) still shows Settings.
        let dock = cfg.showInDock
        let wanted: NSApplication.ActivationPolicy = dock ? .regular : .accessory
        if NSApp.activationPolicy() != wanted {
            NSApp.setActivationPolicy(wanted)
            if dock { NSApp.applicationIconImage = AppIcon.image(size: 512) }
            // Leaving the Dock hides the app's windows; bring Settings back if it was open.
            if !dock, settingsWindow?.isVisible == true {
                DispatchQueue.main.async { NSApp.activate(ignoringOtherApps: true); self.settingsWindow?.makeKeyAndOrderFront(nil) }
            }
        }
        if cfg.showMenuBarIcon, statusItem == nil {
            let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
            let img = NSImage(systemSymbolName: "lock.rectangle.stack", accessibilityDescription: "LockGlance")
            img?.isTemplate = true
            item.button?.image = img
            let menu = NSMenu()
            menu.delegate = self
            item.menu = menu
            statusItem = item
        } else if !cfg.showMenuBarIcon, let item = statusItem {
            NSStatusBar.system.removeStatusItem(item)
            statusItem = nil
        }
    }

    /// The app menu shown in the menu bar while LockGlance is a Dock app.
    private func makeMainMenu() -> NSMenu {
        let main = NSMenu()
        let appItem = NSMenuItem()
        main.addItem(appItem)
        let appMenu = NSMenu(title: "LockGlance")
        appMenu.addItem(item("Settings…", #selector(openSettingsAction), key: ","))
        appMenu.addItem(item("Preview", #selector(preview), key: "p"))
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Hide LockGlance", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        appMenu.addItem(.separator())
        appMenu.addItem(item("Quit LockGlance", #selector(quit), key: "q"))
        appItem.submenu = appMenu

        let editItem = NSMenuItem()
        main.addItem(editItem)
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        edit.addItem(.separator())
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = edit

        let windowItem = NSMenuItem()
        main.addItem(windowItem)
        let window = NSMenu(title: "Window")
        window.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        window.addItem(withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        windowItem.submenu = window
        NSApp.windowsMenu = window
        return main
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
        menu.addItem(item("Show in Dock", #selector(toggleDock), state: cfg.showInDock))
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
    @objc private func toggleDock() { ConfigStore.shared.config.showInDock.toggle() }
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
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1460, height: 780),
                             styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                             backing: .buffered, defer: false)
            w.title = "LockGlance"
            w.titlebarAppearsTransparent = true
            w.isReleasedWhenClosed = false
            w.minSize = NSSize(width: 1200, height: 640)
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
