import SwiftUI
import UsageCore

/// Currency, exchange rate, spending limits and subscription fees. Amounts are stored in USD and
/// edited in the chosen currency.
struct MoneyTab: View {
    @Bindable var prefs: Preferences
    let fx: Snapshot.ExchangeRates?
    let shown: Bool

    private var display: CurrencyDisplay { prefs.display(fx: fx) }
    private let plans: [(id: String, name: String)] = [("claude", "Claude"), ("codex", "ChatGPT"), ("antigravity", "Google AI")]

    var body: some View {
        SettingsCard(icon: "dollarsign.arrow.circlepath", title: L("Currency"), footer: Self.currencyNote) {
            SettingsRow(label: L("Show costs in")) {
                PillPicker(selection: $prefs.currency, options: CurrencyDisplay.codes.map { ($0, $0) })
            }
            if prefs.currency != "USD" {
                SettingsRow(label: L("Download rates daily")) {
                    Toggle(L("Download rates daily"), isOn: $prefs.fetchRates).toggleStyle(.switch).controlSize(.small)
                }
                SettingsRow(label: L("Rate"), detail: rateStatus, last: true) {
                    TextField(L("Rate"), value: manualRate, format: .number.precision(.fractionLength(0...4)),
                              prompt: Text(verbatim: downloadedRate.map { String(format: "%.4f", $0) } ?? "—"))
                        .multilineTextAlignment(.trailing)
                        .frame(width: 90)
                }
            }
        }
        .reveal(1, shown: shown)
        .animation(.smooth(duration: 0.25), value: prefs.currency)

        SettingsCard(icon: "gauge.with.dots.needle.67percent", title: L("Budget"), footer: Self.budgetNote) {
            SettingsRow(label: L("Daily limit")) { amountField(usd: $prefs.dailyBudget) }
            SettingsRow(label: L("Monthly limit"), last: true) { amountField(usd: $prefs.monthlyBudget) }
        }
        .reveal(2, shown: shown)

        SettingsCard(icon: "creditcard.fill", title: L("Plans"),
                     footer: L("Monthly fees you pay. The panel compares them with the API value of your usage.")) {
            ForEach(plans, id: \.id) { plan in
                SettingsRow(label: plan.name, last: plan.id == plans.last?.id) {
                    amountField(usd: Binding(get: { prefs.subscriptions[plan.id] ?? 0 },
                                             set: { prefs.subscriptions[plan.id] = $0 > 0 ? $0 : nil }))
                }
            }
        }
        .reveal(3, shown: shown)
    }

    private static let currencyNote =
        L("Rates are the European Central Bank's, via frankfurter.dev, fetched once a day. Costs are still worked out in US dollars.")
    private static let budgetNote =
        L("A notification when you get close to a limit and when you reach it, once a day or month. Leave empty for none.")

    private var downloadedRate: Double? { fx?.rates[prefs.currency] }

    private var manualRate: Binding<Double?> {
        Binding(get: { prefs.manualRates[prefs.currency] },
                set: { prefs.manualRates[prefs.currency] = ($0 ?? 0) > 0 ? $0 : nil })
    }

    private var rateStatus: String {
        if let manual = prefs.manualRates[prefs.currency], manual > 0 { return L("Typed in by hand") }
        if let rate = downloadedRate, let date = fx?.date {
            return L("1 USD = \(rate.formatted(.number.precision(.fractionLength(2)))) \(prefs.currency) · \(date)")
        }
        return L("No rate yet: costs stay in USD")
    }

    /// A field showing a USD amount in the chosen currency.
    private func amountField(usd: Binding<Double>) -> some View {
        let rate = display.rate
        let shown = Binding<Double?>(get: { usd.wrappedValue > 0 ? usd.wrappedValue * rate : nil },
                                     set: { usd.wrappedValue = max(0, ($0 ?? 0) / rate) })
        return TextField(display.code, value: shown, format: .currency(code: display.code).precision(.fractionLength(0...2)),
                         prompt: Text(verbatim: "—"))
            .multilineTextAlignment(.trailing)
            .frame(width: 110)
    }
}
