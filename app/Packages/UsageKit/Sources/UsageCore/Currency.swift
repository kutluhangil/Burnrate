import Foundation

/// The currency costs are shown in. Costs are computed in US dollars; `rate` is units of `code`
/// per dollar.
public struct CurrencyDisplay: Sendable, Equatable {
    public static let codes = ["USD", "EUR", "TRY"]
    public static let usd = CurrencyDisplay(code: "USD", rate: 1)

    public let code: String
    public let rate: Double

    public init(code: String, rate: Double) {
        self.code = code
        self.rate = rate
    }

    public var symbol: String { Self.symbol(of: code) }

    public static func symbol(of code: String) -> String {
        switch code {
        case "EUR": "€"
        case "TRY": "₺"
        default: "$"
        }
    }

    /// The currency of a region, where it is one of `codes`; dollars elsewhere.
    public static func usual(in region: Locale.Region?) -> String {
        guard let code = region.flatMap({ Locale(components: .init(languageCode: .english, languageRegion: $0)).currency?.identifier }),
              codes.contains(code) else { return "USD" }
        return code
    }

    /// The display for `code`: a typed-in rate wins, then the downloaded one. Without either the
    /// costs stay in dollars rather than guess.
    public static func resolve(code: String, manual: Double?, fx: Snapshot.ExchangeRates?) -> CurrencyDisplay {
        guard code != "USD" else { return .usd }
        if let manual, manual > 0 { return CurrencyDisplay(code: code, rate: manual) }
        if let rate = fx?.rates[code], rate > 0 { return CurrencyDisplay(code: code, rate: rate) }
        return .usd
    }
}
