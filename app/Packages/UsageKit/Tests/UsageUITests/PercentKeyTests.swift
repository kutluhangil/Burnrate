import Foundation
import Testing
@testable import UsageUI

/// A percent sign without an interpolation beside it is not escaped in a string's key (scripts/l10n.py).
struct PercentKeyTests {
    @Test func aPlainPercentSignIsTranslated() throws {
        let turkish = try #require(Bundle.module.path(forResource: "tr", ofType: "lproj").flatMap(Bundle.init(path:)))
        let text = String(localized: "A notification at 80% and when a limit fills up.", bundle: turkish)
        #expect(text == "%80'de ve limit dolunca bildirim.")
    }
}
