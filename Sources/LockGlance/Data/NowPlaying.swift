import Foundation
import AppKit
import CoreServices

struct NowPlayingInfo: Equatable {
    let player: String         // "Music" or "Spotify"
    let title: String
    let artist: String
    let album: String
    let isPlaying: Bool
    let duration: Double       // seconds
    let position: Double       // seconds, at `sampled`
    let sampled: Date
    var trackKey: String { "\(player)|\(title)|\(artist)|\(album)" }

    func position(at date: Date) -> Double {
        isPlaying ? min(duration, position + date.timeIntervalSince(sampled)) : position
    }
}

/// Reads the current track from Music and Spotify with AppleScript. Only asks an app that is already
/// running (so nothing gets launched), and only once Automation access was granted in Settings.
enum NowPlayingService {
    struct Player { let name: String; let bundleID: String }
    static let players = [Player(name: "Music", bundleID: "com.apple.Music"),
                          Player(name: "Spotify", bundleID: "com.spotify.client")]

    enum Access { case granted, denied, notAsked, notRunning }

    /// The Automation permission for one player. With `ask`, shows the macOS prompt (blocks; run off the main thread).
    static func access(_ bundleID: String, ask: Bool) -> Access {
        var addr = AEAddressDesc()
        let data = Array(bundleID.utf8)
        let created = data.withUnsafeBytes { AECreateDesc(DescType(0x62756E64 /* 'bund' */), $0.baseAddress, data.count, &addr) }
        guard created == noErr else { return .denied }
        defer { AEDisposeDesc(&addr) }
        let wild = AEEventClass(0x2A2A2A2A) // typeWildCard '****'
        let status = AEDeterminePermissionToAutomateTarget(&addr, wild, AEEventID(wild), ask)
        switch status {
        case noErr: return .granted
        case OSStatus(errAEEventWouldRequireUserConsent): return .notAsked
        case OSStatus(procNotFound): return .notRunning
        default: return .denied
        }
    }

    static func isRunning(_ bundleID: String) -> Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).isEmpty
    }

    @MainActor
    static func current() -> NowPlayingInfo? {
        var found: [NowPlayingInfo] = []
        for p in players where isRunning(p.bundleID) {
            guard access(p.bundleID, ask: false) == .granted else { continue }
            if let info = query(p) { found.append(info) }
        }
        return found.first(where: \.isPlaying) ?? found.first
    }

    @MainActor
    private static func query(_ p: Player) -> NowPlayingInfo? {
        let isSpotify = p.name == "Spotify"
        let source = """
        tell application id "\(p.bundleID)"
            if player state is stopped then return ""
            set t to current track
            set ps to player state as text
            return ps & linefeed & (name of t) & linefeed & (artist of t) & linefeed & (album of t) & linefeed & ((duration of t) as text) & linefeed & ((player position) as text)
        end tell
        """
        var err: NSDictionary?
        guard let out = NSAppleScript(source: source)?.executeAndReturnError(&err).stringValue, !out.isEmpty else { return nil }
        let parts = out.components(separatedBy: "\n")
        guard parts.count >= 6 else { return nil }
        let num: (String) -> Double = { Double($0.replacingOccurrences(of: ",", with: ".")) ?? 0 }
        var duration = num(parts[4])
        if isSpotify { duration /= 1000 } // Spotify reports milliseconds
        return NowPlayingInfo(player: p.name, title: parts[1], artist: parts[2], album: parts[3],
                              isPlaying: parts[0].lowercased().contains("playing"),
                              duration: duration, position: num(parts[5]), sampled: Date())
    }

    /// Artwork: Music hands over the image data, Spotify a URL on its own CDN.
    @MainActor
    static func artwork(for info: NowPlayingInfo) async -> NSImage? {
        guard let p = players.first(where: { $0.name == info.player }) else { return nil }
        if p.name == "Music" {
            var err: NSDictionary?
            let src = "tell application id \"\(p.bundleID)\" to get raw data of artwork 1 of current track"
            guard let desc = NSAppleScript(source: src)?.executeAndReturnError(&err) else { return nil }
            return NSImage(data: desc.data)
        } else {
            var err: NSDictionary?
            let src = "tell application id \"\(p.bundleID)\" to get artwork url of current track"
            guard let s = NSAppleScript(source: src)?.executeAndReturnError(&err).stringValue,
                  let url = URL(string: s), url.scheme == "https" else { return nil }
            guard let data = try? await HTTP.data(url) else { return nil }
            return NSImage(data: data)
        }
    }
}
