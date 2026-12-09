import Foundation

/// Claude subscription usage (the numbers behind Claude Code's /usage), read with the Claude Code login
/// stored in the macOS keychain. The token is only sent to Anthropic and is never stored or logged.
/// The endpoint is undocumented, so it may change.
struct ClaudeUsage {
    struct Meter {
        let percent: Double
        let resetsAt: Date?
    }
    let fiveHour: Meter?
    let sevenDay: Meter?
    let updated: Date
}

enum ClaudeUsageService {
    static let url = URL(string: "https://api.anthropic.com/api/oauth/usage")!
    static let keychainService = "Claude Code-credentials"

    static func fetch() async throws -> ClaudeUsage {
        let token = try await accessToken()
        let data = try await HTTP.data(url, headers: [
            "Authorization": "Bearer \(token)",
            "anthropic-beta": "oauth-2025-04-20",
        ])
        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] ?? [:]
        return ClaudeUsage(fiveHour: meter(json["five_hour"]), sevenDay: meter(json["seven_day"]), updated: Date())
    }

    private static func meter(_ raw: Any?) -> ClaudeUsage.Meter? {
        guard let d = raw as? [String: Any], let u = d.double("utilization_precise") ?? d.double("utilization") else { return nil }
        return .init(percent: u, resetsAt: (d["resets_at"] as? String).flatMap(parseDate))
    }

    /// Handles "2026-12-04T12:00:00.221579+00:00" (microseconds, which ISO8601DateFormatter rejects).
    private static func parseDate(_ s: String) -> Date? {
        let trimmed = s.replacingOccurrences(of: #"\.\d+"#, with: "", options: .regularExpression)
        return ISO8601DateFormatter().date(from: trimmed)
    }

    /// Uses /usr/bin/security, which Claude Code's keychain item already allows, so there's no prompt.
    private static func accessToken() async throws -> String {
        let out: Data
        do {
            out = try await Shell.run("/usr/bin/security", ["find-generic-password", "-s", keychainService, "-w"], timeout: 10)
        } catch let e as ShellError where e.status == 44 {   // errSecItemNotFound: no Claude Code login
            throw cliInstalled ? LoginProblem.notLoggedIn : LoginProblem.cliMissing
        }
        guard let json = try? JSONSerialization.jsonObject(with: out) as? [String: Any],
              let token = (json["claudeAiOauth"] as? [String: Any])?["accessToken"] as? String
        else { throw LoginProblem.notLoggedIn }
        return token
    }

    /// Why there's no token to use. The widget shows the short text; Settings adds what to do about it.
    enum LoginProblem: LocalizedError {
        case cliMissing, notLoggedIn
        static let installURL = URL(string: "https://claude.com/claude-code")!
        var errorDescription: String? {
            switch self {
            case .cliMissing: "Claude Code isn't installed"
            case .notLoggedIn: "Not logged in to Claude Code"
            }
        }
        var advice: String {
            switch self {
            case .cliMissing: "Usage is read from the login of the claude command-line tool, which isn't on this Mac. Install it, then run claude in Terminal and sign in with /login. (The Claude desktop app keeps its own login, which LockGlance can't read.)"
            case .notLoggedIn: "Run claude in Terminal and sign in with /login."
            }
        }
    }

    /// Apps started from Finder don't get the shell's PATH, so look in the places the installers use too.
    static var cliInstalled: Bool {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let known = ["\(home)/.local/bin", "\(home)/.claude/local", "/opt/homebrew/bin", "/usr/local/bin",
                     "\(home)/.npm-global/bin", "\(home)/.bun/bin", "\(home)/.volta/bin"]
        let path = (ProcessInfo.processInfo.environment["PATH"] ?? "").split(separator: ":").map(String.init)
        return (known + path).contains { FileManager.default.isExecutableFile(atPath: "\($0)/claude") }
    }
}

/// A program that ran but exited with a non-zero status.
struct ShellError: LocalizedError {
    let program: String
    let status: Int32
    var errorDescription: String? { "\(program) failed (\(status))" }
}

enum Shell {
    /// Runs a program with arguments (no shell) and returns stdout. Throws on a non-zero exit or timeout.
    static func run(_ path: String, _ args: [String], timeout: TimeInterval) async throws -> Data {
        try await withCheckedThrowingContinuation { cont in
            let p = Process()
            let pipe = Pipe()
            p.executableURL = URL(fileURLWithPath: path)
            p.arguments = args
            p.standardOutput = pipe
            p.standardError = FileHandle.nullDevice
            p.standardInput = FileHandle.nullDevice
            let lock = NSLock()
            var output = Data()
            var done = false
            let finish: (Result<Data, Error>) -> Void = { r in
                lock.lock(); defer { lock.unlock() }
                guard !done else { return }
                done = true
                cont.resume(with: r)
            }
            // Wait for both the end of the output and the exit. Reading while it runs means a large
            // output can't fill the pipe and block the program.
            let group = DispatchGroup()
            group.enter(); group.enter()
            p.terminationHandler = { _ in group.leave() }
            do { try p.run() } catch { finish(.failure(error)); return }
            DispatchQueue.global().async {
                let data = pipe.fileHandleForReading.readDataToEndOfFile()
                lock.lock(); output = data; lock.unlock()
                group.leave()
            }
            group.notify(queue: .global()) {
                lock.lock(); let data = output; lock.unlock()
                if p.terminationStatus == 0 { finish(.success(data)) }
                else { finish(.failure(ShellError(program: (path as NSString).lastPathComponent, status: p.terminationStatus))) }
            }
            DispatchQueue.global().asyncAfter(deadline: .now() + timeout) {
                if p.isRunning { p.terminate(); finish(.failure(AppError(message: "Timed out"))) }
            }
        }
    }
}
