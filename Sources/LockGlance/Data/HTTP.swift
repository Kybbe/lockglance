import Foundation

struct AppError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

/// One ephemeral session for every request: no cookies, no disk cache, nothing persisted.
enum HTTP {
    static let session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 15
        c.timeoutIntervalForResource = 30
        c.urlCache = nil
        c.httpCookieStorage = nil
        c.httpShouldSetCookies = false
        // Yahoo answers 429 to clients without a browser-like User-Agent.
        c.httpAdditionalHeaders = ["User-Agent": "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7)"]
        return URLSession(configuration: c)
    }()

    static func data(_ url: URL, headers: [String: String] = [:]) async throws -> Data {
        var req = URLRequest(url: url)
        for (k, v) in headers { req.setValue(v, forHTTPHeaderField: k) }
        let (data, resp) = try await session.data(for: req)
        let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else { throw AppError(message: "\(url.host ?? "server") answered \(status)") }
        return data
    }

    static func json(_ url: URL, headers: [String: String] = [:]) async throws -> [String: Any] {
        let data = try await data(url, headers: headers)
        guard let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw AppError(message: "Unexpected answer from \(url.host ?? "server")")
        }
        return obj
    }

    static func url(_ base: String, _ query: [String: String]) -> URL {
        var c = URLComponents(string: base)!
        c.queryItems = query.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
        return c.url!
    }
}

extension Dictionary where Key == String, Value == Any {
    func double(_ k: String) -> Double? {
        if let d = self[k] as? Double { return d }
        if let n = self[k] as? NSNumber { return n.doubleValue }
        return nil
    }
    func dict(_ k: String) -> [String: Any]? { self[k] as? [String: Any] }
    func doubles(_ k: String) -> [Double?] { (self[k] as? [Any])?.map { ($0 as? NSNumber)?.doubleValue } ?? [] }
}
