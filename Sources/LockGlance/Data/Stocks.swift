import Foundation

struct Quote {
    let symbol: String
    let name: String
    let price: Double
    let change: Double
    let changePercent: Double
    let currency: String
    let previousClose: Double?
    let points: [(Date, Double)]
    let updated: Date
}

enum ChartRange: String, CaseIterable, Identifiable {
    case day = "1d", week = "5d", month = "1mo", year = "1y"
    var id: String { rawValue }
    var label: String {
        switch self {
        case .day: "Today"
        case .week: "5 days"
        case .month: "Month"
        case .year: "Year"
        }
    }
    var interval: String {
        switch self {
        case .day: "5m"
        case .week: "30m"
        case .month: "1d"
        case .year: "1wk"
        }
    }
}

/// Quotes from Yahoo Finance's public chart endpoint. No key, but unofficial: it can change without notice.
enum StockService {
    /// Tickers like AAPL, VOLV-B.ST, ^GSPC, EURUSD=X, BTC-USD.
    static func isValid(_ symbol: String) -> Bool {
        symbol.range(of: #"^[A-Za-z0-9.\^=\-]{1,20}$"#, options: .regularExpression) != nil
    }

    static func normalize(_ list: [String]) -> [String] {
        var seen = Set<String>()
        return list.map { $0.trimmingCharacters(in: .whitespaces).uppercased() }
            .filter { isValid($0) && seen.insert($0).inserted }
    }

    static func fetch(_ symbol: String, range: ChartRange) async throws -> Quote {
        guard isValid(symbol) else { throw AppError(message: "Invalid symbol") }
        let path = symbol.addingPercentEncoding(withAllowedCharacters: .alphanumerics.union(CharacterSet(charactersIn: ".-"))) ?? symbol
        let url = HTTP.url("https://query1.finance.yahoo.com/v8/finance/chart/\(path)",
                           ["range": range.rawValue, "interval": range.interval, "includePrePost": "false"])
        let json = try await HTTP.json(url)
        guard let result = (json.dict("chart")?["result"] as? [[String: Any]])?.first,
              let meta = result.dict("meta"), let price = meta.double("regularMarketPrice")
        else { throw AppError(message: "No data for \(symbol)") }

        let prev = meta.double("previousClose") ?? meta.double("chartPreviousClose")
        let pct = meta.double("regularMarketChangePercent") ?? prev.map { ($0 == 0) ? 0 : (price - $0) / $0 * 100 } ?? 0
        let change = meta.double("regularMarketChange") ?? prev.map { price - $0 } ?? 0

        let times = (result["timestamp"] as? [Any])?.map { ($0 as? NSNumber)?.doubleValue } ?? []
        let closes = ((result.dict("indicators")?["quote"] as? [[String: Any]])?.first)?.doubles("close") ?? []
        var points: [(Date, Double)] = []
        for i in times.indices {
            if let t = times[i], let c = closes[safe: i] { points.append((Date(timeIntervalSince1970: t), c)) }
        }
        return Quote(
            symbol: symbol,
            name: meta["shortName"] as? String ?? meta["longName"] as? String ?? symbol,
            price: price, change: change, changePercent: pct,
            currency: meta["currency"] as? String ?? "",
            previousClose: range == .day ? (meta.double("chartPreviousClose") ?? prev) : (meta.double("chartPreviousClose")),
            points: points, updated: Date()
        )
    }
}
