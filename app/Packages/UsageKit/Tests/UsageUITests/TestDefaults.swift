import Foundation

extension UserDefaults {
    /// A fresh suite name that is a path in the temporary folder, so cfprefsd writes its plist there
    /// and never into ~/Library/Preferences, even when it flushes after the test has finished.
    static func testSuiteName(_ prefix: String) -> String {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("burnrate-tests", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder.appendingPathComponent("\(prefix)-\(UUID().uuidString)").path
    }

    func removeTestSuite(_ name: String) {
        Self.removeTestSuite(name)
    }

    static func removeTestSuite(_ name: String) {
        UserDefaults.standard.removePersistentDomain(forName: name)
        try? FileManager.default.removeItem(atPath: name + ".plist")
    }
}
