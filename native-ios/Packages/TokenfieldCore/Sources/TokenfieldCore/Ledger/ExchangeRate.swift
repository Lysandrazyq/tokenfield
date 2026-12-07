import Foundation

public struct USDExchangeRateQuote: Codable, Equatable, Sendable {
    public let date: String
    public let rate: Double
    public static let source = "ECB · Frankfurter"

    public static func decode(_ data: Data, now: Date) throws -> Self {
        struct Response: Decodable { let date: String; let base: String; let quote: String; let rate: Double }
        let response = try JSONDecoder().decode(Response.self, from: data)
        let value = Self(date: response.date, rate: response.rate)
        guard response.base == "USD", response.quote == "CNY", value.isValid(at: now) else {
            throw CocoaError(.coderReadCorrupt)
        }
        return value
    }

    public func isValid(at now: Date) -> Bool {
        guard rate.isFinite, rate > 0 else { return false }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyy-MM-dd"
        formatter.isLenient = false
        guard let day = formatter.date(from: date), formatter.string(from: day) == date else { return false }
        return day <= now && now.timeIntervalSince(day) <= 14 * 86400
    }
}

/// Multi-currency reference quote providing both USD→CNY and JPY→CNY rates from ECB / Frankfurter.
public struct MultiCurrencyExchangeRateQuote: Codable, Equatable, Sendable {
    public let date: String
    public let usdToCNY: Double
    public let jpyToCNY: Double
    public static let source = "ECB · Frankfurter"

    public init(date: String, usdToCNY: Double, jpyToCNY: Double) {
        self.date = date
        self.usdToCNY = usdToCNY
        self.jpyToCNY = jpyToCNY
    }

    /// Decodes Frankfurter `/v1/latest?base=USD&symbols=CNY,JPY` response.
    public static func decode(_ data: Data, now: Date) throws -> Self {
        struct LatestResponse: Decodable {
            let date: String
            let base: String
            let rates: [String: Double]
        }
        let response = try JSONDecoder().decode(LatestResponse.self, from: data)
        guard response.base == "USD",
              let cny = response.rates["CNY"],
              let jpy = response.rates["JPY"],
              cny.isFinite, cny > 0, jpy.isFinite, jpy > 0 else {
            throw CocoaError(.coderReadCorrupt)
        }
        let value = Self(date: response.date, usdToCNY: cny, jpyToCNY: cny / jpy)
        guard value.isValid(at: now) else { throw CocoaError(.coderReadCorrupt) }
        return value
    }

    public func isValid(at now: Date) -> Bool {
        guard usdToCNY.isFinite, usdToCNY > 0, jpyToCNY.isFinite, jpyToCNY > 0 else { return false }
        return USDExchangeRateQuote(date: date, rate: usdToCNY).isValid(at: now)
    }

    public var usdQuote: USDExchangeRateQuote {
        USDExchangeRateQuote(date: date, rate: usdToCNY)
    }
}
