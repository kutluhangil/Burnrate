import Foundation
import Testing
@testable import UsageUI

struct LegacyDefaultsTests {
    func fresh() -> UserDefaults {
        let name = "burnrate-test-\(UUID().uuidString)"
        let d = UserDefaults(suiteName: name)!
        d.removePersistentDomain(forName: name)
        return d
    }

    @Test func copiesOldSettingsOnceWithoutOverwriting() {
        let target = fresh()
        let legacy = "legacy-test-\(UUID().uuidString)"
        defer { target.removePersistentDomain(forName: legacy) }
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
