import Foundation
import IOKit.pwr_mgt

/// Keeps the display on for a while after the Mac locks, so the widgets stay visible.
///
/// macOS has a single "turn display off when inactive" timer. When a profile requires the password as soon
/// as the display turns off, that one timer is both the lock timeout and the time the lock screen stays lit.
/// This holds a "prevent idle display sleep" power assertion, but only while the Mac is already locked, so
/// the time until the Mac locks is untouched. On unlock, or when the chosen time is up, the assertion is
/// released and macOS turns the display off as usual.
@MainActor
final class LockedDisplayKeeper {
    private var isLocked = false
    private var keepOnUntil: Date?
    private var assertionID: IOPMAssertionID?
    private var checkTimer: Timer?

    private var config: AppConfig { ConfigStore.shared.config }

    func screenLocked() {
        isLocked = true
        startWindow()
        checkTimer?.invalidate()
        checkTimer = Timer.scheduledTimer(withTimeInterval: 15, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.update() }
        }
        update()
    }

    func screenUnlocked() {
        isLocked = false
        keepOnUntil = nil
        checkTimer?.invalidate()
        checkTimer = nil
        releaseAssertion()
    }

    /// Someone woke the display while locked (e.g. to glance at it): give them the full time again.
    func displayWoke() {
        guard isLocked else { return }
        startWindow()
        update()
    }

    /// Settings changed while locked (only possible from another session, but cheap to handle).
    func settingsChanged() {
        guard isLocked else { return }
        update()
    }

    private func startWindow() {
        let minutes = config.lockedDisplayMinutes
        if minutes > 0 {
            keepOnUntil = Date().addingTimeInterval(TimeInterval(minutes) * 60)
        } else if minutes == LockedDisplayOption.untilUnlocked {
            keepOnUntil = .distantFuture
        } else {
            keepOnUntil = nil
        }
    }

    private func update() {
        if shouldKeepDisplayOn() {
            createAssertion()
        } else {
            releaseAssertion()
        }
    }

    private func shouldKeepDisplayOn() -> Bool {
        guard isLocked, config.enabled else { return false }

        let power = PowerSource.read()
        let onBattery = power.hasBattery && !power.onAC
        if onBattery && !config.lockedDisplayOnBattery { return false }

        let withinChosenTime = keepOnUntil.map { Date() < $0 } ?? false
        if withinChosenTime { return true }

        if config.lockedDisplayWhileAgentsWork && agentIsWorkingOrWaiting() { return true }
        return false
    }

    private func agentIsWorkingOrWaiting() -> Bool {
        let tracker = AgentTracker()
        tracker.begin(dir: config.agentsDir)
        return tracker.list.contains { session in
            session.state == .working || session.state == .asking
        }
    }

    private func createAssertion() {
        guard assertionID == nil else { return }
        var newAssertionID: IOPMAssertionID = 0
        let result = IOPMAssertionCreateWithName(
            kIOPMAssertPreventUserIdleDisplaySleep as CFString,
            IOPMAssertionLevel(kIOPMAssertionLevelOn),
            "LockGlance keeps the lock screen widgets visible" as CFString,
            &newAssertionID
        )
        if result == kIOReturnSuccess { assertionID = newAssertionID }
    }

    private func releaseAssertion() {
        guard let id = assertionID else { return }
        IOPMAssertionRelease(id)
        assertionID = nil
    }
}

/// The choices for how long the display stays on once locked.
enum LockedDisplayOption {
    /// The system's own timer decides (LockGlance does nothing).
    static let systemDefault = 0
    /// Stay on until the Mac is unlocked.
    static let untilUnlocked = -1

    static let choices: [(minutes: Int, label: String)] = [
        (systemDefault, "System setting"),
        (2, "2 minutes"),
        (5, "5 minutes"),
        (10, "10 minutes"),
        (15, "15 minutes"),
        (30, "30 minutes"),
        (60, "1 hour"),
        (120, "2 hours"),
        (untilUnlocked, "Until unlocked"),
    ]
}
