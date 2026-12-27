import Foundation
import UsageCore

/// Checks GitHub Releases for a newer version of Burnrate only when the user asks.
public enum UpdateCheck {
    public static let repository = "kutluhangil/Burnrate"
    public static let latestURL = URL(string: "https://api.github.com/repos/\(repository)/releases/latest")!
    public static let releasesPage = URL(string: "https://github.com/\(repository)/releases/latest")!

    public struct Asset: Equatable, Sendable {
        public let name: String
        public let url: URL

        public init(name: String, url: URL) {
            self.name = name
            self.url = url
        }
    }

    public struct Release: Equatable, Sendable {
        public let version: String
        public let page: URL
        public let assets: [Asset]

        public init(version: String, page: URL, assets: [Asset]) {
            self.version = version
            self.page = page
            self.assets = assets
        }
    }

    public enum Outcome: Equatable, Sendable {
        case upToDate
        case available(Release)
        case failed
    }

    private static let allowedHosts: Set<String> = [
        "github.com",
        "objects.githubusercontent.com",
        "release-assets.githubusercontent.com",
    ]

    private static func isAllowedURL(_ url: URL) -> Bool {
        guard url.scheme == "https", let host = url.host?.lowercased() else { return false }
        return allowedHosts.contains(host)
    }

    /// Parses the JSON returned by the GitHub latest-release endpoint.
    public static func parse(_ data: Data) -> Release? {
        guard let raw = try? JSONDecoder().decode(GitHubRelease.self, from: data),
              isAllowedURL(raw.htmlURL) else {
            return nil
        }
        let assets = (raw.assets ?? []).compactMap { asset -> Asset? in
            guard isAllowedURL(asset.downloadURL) else { return nil }
            return Asset(name: asset.name, url: asset.downloadURL)
        }
        return Release(version: normalize(raw.tagName), page: raw.htmlURL, assets: assets)
    }

    /// Strips a leading "v" or "V" from a release tag.
    public static func normalize(_ tag: String) -> String {
        if tag.hasPrefix("v") || tag.hasPrefix("V") {
            return String(tag.dropFirst())
        }
        return tag
    }

    /// Compares dotted numeric version parts (`0.10.0` is newer than `0.9.1`).
    public static func isNewer(_ candidate: String, than current: String) -> Bool {
        let lhs = numericParts(candidate)
        let rhs = numericParts(current)
        let count = max(lhs.count, rhs.count)
        for i in 0..<count {
            let a = i < lhs.count ? lhs[i] : 0
            let b = i < rhs.count ? rhs[i] : 0
            if a != b { return a > b }
        }
        return false
    }

    /// Returns the first asset matching one of the suffixes in order, else the release page.
    public static func download(_ release: Release, suffixes: [String] = [".dmg"]) -> URL {
        for suffix in suffixes {
            let needle = suffix.lowercased()
            if let asset = release.assets.first(where: { $0.name.lowercased().hasSuffix(needle) }) {
                return asset.url
            }
        }
        return release.page
    }

    /// Fetches the latest release from GitHub and compares it with `currentVersion`.
    public static func check(currentVersion: String, endpoint: URL = latestURL, session: URLSession = .shared) async -> Outcome {
        var request = URLRequest(url: endpoint, timeoutInterval: 15)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("Burnrate/\(currentVersion)", forHTTPHeaderField: "User-Agent")
        guard let (data, response) = try? await session.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let release = parse(data) else {
            return .failed
        }
        return isNewer(release.version, than: currentVersion) ? .available(release) : .upToDate
    }

    private static func numericParts(_ text: String) -> [Int] {
        normalize(text).split(separator: ".").map { part in
            let digits = part.prefix(while: \.isNumber)
            return Int(digits) ?? 0
        }
    }
}

private struct GitHubRelease: Decodable {
    let tagName: String
    let htmlURL: URL
    let assets: [GitHubAsset]?

    enum CodingKeys: String, CodingKey {
        case tagName = "tag_name"
        case htmlURL = "html_url"
        case assets
    }
}

private struct GitHubAsset: Decodable {
    let name: String
    let downloadURL: URL

    enum CodingKeys: String, CodingKey {
        case name
        case downloadURL = "browser_download_url"
    }
}
