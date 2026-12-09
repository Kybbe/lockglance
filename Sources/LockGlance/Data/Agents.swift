import Foundation

/// One coding-agent chat, as far as the lock screen is concerned: which tool, what state, since when.
/// The title is only shown if the widget's "Show titles" is on. Never a folder or link.
struct AgentSession: Identifiable, Equatable {
    enum State: Int, Comparable {
        case asking = 0, failed, working, done, stopped
        static func < (a: State, b: State) -> Bool { a.rawValue < b.rawValue }
        var label: String {
            switch self {
            case .asking: "Needs you"
            case .failed: "Failed"
            case .working: "Working"
            case .done: "Done"
            case .stopped: "Stopped"
            }
        }
    }
    let id: String
    let agent: String          // "claude", "opencode", "codex", …
    var state: State
    let start: Date
    var changed: Date
    var subagents: Int
    var title: String?

    var agentName: String {
        switch agent {
        case "claude": "Claude"
        case "opencode": "OpenCode"
        case "codex": "Codex"
        default: agent.capitalized
        }
    }
}

/// Follows the session files claude-cues writes (one JSON per session, see ~/.claude/hooks/notch-status.sh).
///
/// When the Mac locks, sessions that are working or waiting are noted. While locked, those and any that
/// start later stay listed, so a chat that finishes shows a checkmark instead of disappearing. Sessions
/// that had already finished before the lock aren't shown.
final class AgentTracker {
    private(set) var sessions: [String: AgentSession] = [:]
    private var since = Date()
    private(set) var directoryExists = false

    func begin(at date: Date = Date(), dir: String) {
        sessions = [:]
        since = date
        scan(dir: dir, initial: true)
    }

    func scan(dir: String, initial: Bool = false) {
        let url = URL(fileURLWithPath: (dir as NSString).expandingTildeInPath, isDirectory: true)
        let fm = FileManager.default
        var isDir: ObjCBool = false
        directoryExists = fm.fileExists(atPath: url.path, isDirectory: &isDir) && isDir.boolValue
        let files = (try? fm.contentsOfDirectory(at: url, includingPropertiesForKeys: nil)) ?? []
        var seen = Set<String>()
        let now = Date()

        for file in files where file.pathExtension == "json" && !file.lastPathComponent.hasPrefix(".") {
            guard let data = try? Data(contentsOf: file),
                  let j = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { continue }
            let id = file.deletingPathExtension().lastPathComponent
            let pid = (j["pid"] as? NSNumber)?.int32Value ?? 0
            // The agent process died without saying so: treat it as gone.
            if pid > 1, kill(pid, 0) != 0, errno == ESRCH { continue }
            let raw = j["state"] as? String ?? ""
            let state: AgentSession.State
            switch raw {
            case "working": state = .working
            case "asking": state = .asking
            case "done": state = .done
            case "failed": state = .failed
            default: continue
            }
            let updated = Date(timeIntervalSince1970: (j["updated"] as? NSNumber)?.doubleValue ?? 0)
            let active = state == .working || state == .asking
            // Follow what is running now, what we already follow, and anything that changed after the lock.
            guard active || sessions[id] != nil || (!initial && updated >= since) else { continue }
            seen.insert(id)
            let subagents = (j["subagents"] as? NSNumber)?.intValue ?? 0
            if var s = sessions[id] {
                if s.state != state { s.state = state; s.changed = max(updated, since) }
                s.subagents = subagents
                s.title = j["project"] as? String
                sessions[id] = s
            } else {
                sessions[id] = AgentSession(
                    id: id, agent: j["agent"] as? String ?? "claude", state: state,
                    start: Date(timeIntervalSince1970: (j["start"] as? NSNumber)?.doubleValue ?? now.timeIntervalSince1970),
                    changed: updated, subagents: subagents, title: j["project"] as? String)
            }
        }

        // A followed session whose file disappeared: it was interrupted or closed.
        for (id, s) in sessions where !seen.contains(id) {
            if s.state == .working || s.state == .asking {
                sessions[id]?.state = .stopped
                sessions[id]?.changed = now
                sessions[id]?.subagents = 0
            }
        }
    }

    /// Most urgent first, then the longest running.
    var list: [AgentSession] {
        sessions.values.sorted { $0.state != $1.state ? $0.state < $1.state : $0.start < $1.start }
    }
}
