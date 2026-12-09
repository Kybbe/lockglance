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
        let out = try await Shell.run("/usr/bin/security", ["find-generic-password", "-s", keychainService, "-w"], timeout: 10)
        guard let json = try? JSONSerialization.jsonObject(with: out) as? [String: Any],
              let token = (json["claudeAiOauth"] as? [String: Any])?["accessToken"] as? String
        else { throw AppError(message: "No Claude Code login found") }
        return token
    }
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
                else { finish(.failure(AppError(message: "\((path as NSString).lastPathComponent) failed"))) }
            }
            DispatchQueue.global().asyncAfter(deadline: .now() + timeout) {
                if p.isRunning { p.terminate(); finish(.failure(AppError(message: "Timed out"))) }
            }
        }
    }
}
