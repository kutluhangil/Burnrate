import Foundation
import Testing
@testable import UsageUI

final class LegacyDefaultsTests {
    private var suites: [String] = []

    deinit { suites.forEach(UserDefaults.removeTestSuite) }

    func fresh() -> UserDefaults {
        let name = UserDefaults.testSuiteName("burnrate-test")
        suites.append(name)
        let d = UserDefaults(suiteName: name)!
        d.removeTestSuite(name)
        return d
    }

    @Test func copiesOldSettingsOnceWithoutOverwriting() {
        let target = fresh()
        let legacy = UserDefaults.testSuiteName("legacy-test")
        defer { target.removeTestSuite(legacy) }
        target.set("time", forKey: "menuText")
        target.setPersistentDomain(["currency": "TRY", "menuText": "todayCost",
                                    "NSStatusItem Preferred Position UsageAIBarStatusItem": 320.0],
                                   forName: legacy)

        LegacyDefaults.migrate(from: legacy, into: target)

        #expect(target.string(forKey: "currency") == "TRY")
        #expect(target.string(forKey: "menuText") == "time")
        #expect(target.double(forKey: "NSStatusItem Preferred Position BurnrateStatusItem") == 320)

        target.removeObject(forKey: "currency")
        LegacyDefaults.migrate(from: legacy, into: target)
        #expect(target.string(forKey: "currency") == nil)
    }

    @Test func noOldDomainOnlyMarksDone() {
        let target = fresh()
        LegacyDefaults.migrate(from: "missing-\(UUID().uuidString)", into: target)
        #expect(target.bool(forKey: LegacyDefaults.doneKey))
    }
}
