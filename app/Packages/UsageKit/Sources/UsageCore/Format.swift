import Foundation

/// Compact number formats shared by the panel and the menu bar.
public enum Format {
    /// "$1,523", "$12.40", "€0.08", "₺633". `usd` is converted with the display's rate; whole
    /// units from 1,000 up.
    public static func money(_ usd: Double, in display: CurrencyDisplay = .usd, locale: Locale = .current) -> String {
        let v = usd * display.rate
        let f = NumberFormatter()
        f.locale = locale
        f.numberStyle = .currency
        f.currencyCode = display.code
        f.currencySymbol = display.symbol
        let digits = abs(v) >= 1000 ? 0 : 2
        f.minimumFractionDigits = digits
        f.maximumFractionDigits = digits
        return f.string(from: NSNumber(value: v)) ?? display.symbol + String(format: "%.2f", v)
    }

    /// "950", "12.3K", "245M", "3.9B" (decimal separator follows the locale).
    public static func tokens(_ n: Int64, locale: Locale = .current) -> String {
        let v = Double(n)
        let (scaled, suffix): (Double, String) = switch n {
        case 1_000_000_000...: (v / 1e9, "B")
        case 1_000_000...: (v / 1e6, "M")
        case 1_000...: (v / 1e3, "K")
        default: (v, "")
        }
        if suffix.isEmpty { return String(n) }
        let digits = scaled >= 100 ? 0 : 1
        let text = scaled.formatted(.number.precision(.fractionLength(0...digits)).locale(locale))
        return text + suffix
    }

    /// "61h 20m", "12m", "0m" with the given unit letters.
    public static func duration(_ seconds: Int64, hour: String = "h", minute: String = "m") -> String {
        let h = seconds / 3600
        let m = (seconds % 3600) / 60
        return h == 0 ? "\(m)\(minute)" : "\(h)\(hour) \(m)\(minute)"
    }

    /// "6.9×"
    public static func multiple(_ v: Double, locale: Locale = .current) -> String {
        v.formatted(.number.precision(.fractionLength(v >= 10 ? 0 : 1)).locale(locale)) + "×"
    }
}
