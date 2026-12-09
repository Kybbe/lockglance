import AppKit

/// Puts windows on the lock screen through SkyLight, the private framework behind the macOS window server.
///
/// macOS has no public API for this. Like the other lock-screen apps (and the MIT-licensed SkyLightWindow
/// package this is based on), it creates a space at the level the system uses for notifications on the lock
/// screen and moves our windows into it. Windows there are only drawn: they never take the keyboard, and
/// ours also ignore the mouse, so unlocking (password, Touch ID) stays entirely with macOS.
///
/// Private API: a macOS update can change it. Every symbol is looked up at runtime, and if one is
/// missing `isAvailable` is false and nothing is called.
final class SkyLight {
    static let shared = SkyLight()

    private typealias MainConnectionID = @convention(c) () -> Int32
    private typealias SpaceCreate = @convention(c) (Int32, Int32, Int32) -> Int32
    private typealias SpaceSetAbsoluteLevel = @convention(c) (Int32, Int32, Int32) -> Int32
    private typealias ShowSpaces = @convention(c) (Int32, CFArray) -> Int32
    private typealias AddWindows = @convention(c) (Int32, Int32, CFArray, Int32) -> Int32

    /// kSLSSpaceAbsoluteLevelNotificationCenterAtScreenLock: above the lock screen (300), below boot progress (500).
    private static let lockScreenNotificationLevel: Int32 = 400

    private var connection: Int32 = 0
    private var space: Int32 = 0
    private var addWindows: AddWindows?
    private(set) var isAvailable = false

    private init() {
        guard let h = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/Versions/A/SkyLight", RTLD_NOW) else { return }
        func sym<T>(_ name: String, _ type: T.Type) -> T? {
            guard let p = dlsym(h, name) else { return nil }
            return unsafeBitCast(p, to: type)
        }
        guard let mainConnection = sym("SLSMainConnectionID", MainConnectionID.self),
              let create = sym("SLSSpaceCreate", SpaceCreate.self),
              let setLevel = sym("SLSSpaceSetAbsoluteLevel", SpaceSetAbsoluteLevel.self),
              let show = sym("SLSShowSpaces", ShowSpaces.self),
              let add = sym("SLSSpaceAddWindowsAndRemoveFromSpaces", AddWindows.self)
        else { return }

        connection = mainConnection()
        space = create(connection, 1, 0)
        guard space != 0 else { return }
        _ = setLevel(connection, space, Self.lockScreenNotificationLevel)
        _ = show(connection, [space] as CFArray)
        addWindows = add
        isAvailable = true
    }

    /// Moves an on-screen window into the lock screen space. Call after ordering it front.
    func moveToLockScreen(_ window: NSWindow) {
        guard isAvailable, let addWindows, window.windowNumber > 0 else { return }
        _ = addWindows(connection, space, [window.windowNumber] as CFArray, 7)
    }
}
