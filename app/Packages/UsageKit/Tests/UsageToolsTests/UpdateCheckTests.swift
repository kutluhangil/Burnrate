import Foundation
import Testing
import UsageCore
@testable import UsageTools

@Suite("UpdateCheck")
struct UpdateCheckTests {
    @Test func parsesReleaseAndSelectsDMG() throws {
        let base = "https://github.com/kutluhangil/Burnrate/releases/download/v0.3.0"
        let json = """
        {
          "tag_name": "v0.3.0",
          "html_url": "https://github.com/kutluhangil/Burnrate/releases/tag/v0.3.0",
          "assets": [
            {"name": "burnrate_0.3.0_amd64.deb", "browser_download_url": "\(base)/burnrate_0.3.0_amd64.deb"},
            {"name": "Burnrate-0.3.0.dmg", "browser_download_url": "\(base)/Burnrate-0.3.0.dmg"}
          ]
        }
        """
        let release = try #require(UpdateCheck.parse(Data(json.utf8)))
        #expect(release.version == "0.3.0")
        #expect(UpdateCheck.download(release).lastPathComponent == "Burnrate-0.3.0.dmg")
        #expect(UpdateCheck.download(release, suffixes: [".exe"]) == release.page)
    }

    @Test func comparesVersionsNumerically() {
        #expect(UpdateCheck.isNewer("v0.2.1", than: "0.2.0"))
        #expect(UpdateCheck.isNewer("0.10.0", than: "0.9.9"))
        #expect(UpdateCheck.isNewer("1.0", than: "0.9.9"))
        #expect(!UpdateCheck.isNewer("0.2.0", than: "0.2.0"))
        #expect(!UpdateCheck.isNewer("0.1.9", than: "0.2.0"))
    }

    @Test func rejectsInvalidOrInsecureRelease() {
        #expect(UpdateCheck.parse(Data("not json".utf8)) == nil)
        let httpOnly = """
        {"tag_name": "v0.3.0", "html_url": "http://example.com/release", "assets": []}
        """
        #expect(UpdateCheck.parse(Data(httpOnly.utf8)) == nil)
        let evilHost = """
        {"tag_name": "v0.3.0", "html_url": "https://evil.example/release", "assets": []}
        """
        #expect(UpdateCheck.parse(Data(evilHost.utf8)) == nil)
        let mixedAsset = """
        {
          "tag_name": "v0.3.0",
          "html_url": "https://github.com/kutluhangil/Burnrate/releases/tag/v0.3.0",
          "assets": [
            {"name": "Burnrate-0.3.0.dmg", "browser_download_url": "https://evil.example/app.dmg"}
          ]
        }
        """
        let parsed = UpdateCheck.parse(Data(mixedAsset.utf8))
        #expect(parsed?.assets.isEmpty == true)
    }
}
