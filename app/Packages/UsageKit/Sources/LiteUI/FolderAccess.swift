import AppKit
import Observation

/// The folders, and Claude Code's limits file, that the user opened to the sandboxed app. The choice is kept as a read-only
/// security-scoped bookmark, so it is asked once; the core runs inside the same sandbox and reads
/// through the access held here.
@MainActor @Observable
public final class FolderAccess {
    public enum Problem: Equatable {
        case wrongFolder, unreadable
    }

    /// Open folders by `ToolFolder.id`.
    public private(set) var open: [String: URL] = [:]
    public private(set) var problems: [String: Problem] = [:]
    @ObservationIgnored private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        for folder in ToolFolder.all { restore(folder) }
    }

    /// The providers the core may read.
    public var providers: [String] { ToolFolder.all.filter { open[$0.id] != nil }.flatMap(\.providers) }

    /// Names the open folders to the core.
    public var environment: [String: String] {
        Dictionary(uniqueKeysWithValues: ToolFolder.all.compactMap { f in open[f.id].map { (f.variable, $0.path) } })
    }

    /// Asks with the system's open panel, already inside the usual folder: one click on Allow.
    public func choose(_ folder: ToolFolder) {
        let panel = NSOpenPanel()
        let filter = FileFilter(name: folder.path)
        panel.canChooseFiles = folder.isFile
        panel.canChooseDirectories = !folder.isFile
        if folder.isFile { panel.delegate = filter }
        panel.allowsMultipleSelection = false
        panel.showsHiddenFiles = true
        panel.directoryURL = Self.home.appending(path: folder.path, directoryHint: folder.isFile ? .notDirectory : .isDirectory)
        panel.prompt = L("Allow")
        panel.message = folder.isFile
            ? L("Choose \(folder.path) in your home folder. Burnrate Lite takes only the limit percentages and their reset times from it.")
            : L("Choose the \(folder.path) folder in your home folder. Burnrate Lite only reads it.")
        let answer = withExtendedLifetime(filter) { panel.runModal() } // the panel holds its delegate weakly
        guard answer == .OK, let url = panel.url else { return }
        allow(url, for: folder)
    }

    /// Keeps `url` for a tool, if it looks like that tool's folder.
    func allow(_ url: URL, for folder: ToolFolder) {
        guard folder.matches(url) else {
            problems[folder.id] = .wrongFolder
            return
        }
        guard let bookmark = try? url.bookmarkData(options: [.withSecurityScope, .securityScopeAllowOnlyReadAccess]) else {
            problems[folder.id] = .unreadable
            return
        }
        forget(folder)
        defaults.set(bookmark, forKey: Self.key(folder))
        restore(folder)
    }

    public func forget(_ folder: ToolFolder) {
        open.removeValue(forKey: folder.id)?.stopAccessingSecurityScopedResource()
        problems[folder.id] = nil
        defaults.removeObject(forKey: Self.key(folder))
    }

    private func restore(_ folder: ToolFolder) {
        guard let bookmark = defaults.data(forKey: Self.key(folder)) else { return }
        var stale = false
        guard let url = try? URL(resolvingBookmarkData: bookmark, options: .withSecurityScope, bookmarkDataIsStale: &stale),
              url.startAccessingSecurityScopedResource() else {
            problems[folder.id] = .unreadable
            return
        }
        if stale, let fresh = try? url.bookmarkData(options: [.withSecurityScope, .securityScopeAllowOnlyReadAccess]) {
            defaults.set(fresh, forKey: Self.key(folder))
        }
        problems[folder.id] = nil
        open[folder.id] = url
    }

    private static func key(_ folder: ToolFolder) -> String { "folder.\(folder.id)" }

    /// The user's own home folder; inside the sandbox `NSHomeDirectory()` is the app's container.
    private static var home: URL {
        guard let entry = getpwuid(getuid()), let dir = entry.pointee.pw_dir else { return .homeDirectory }
        return URL(filePath: String(cString: dir), directoryHint: .isDirectory)
    }
}

/// Leaves one file name to choose in the open panel, among all the others in the home folder.
private final class FileFilter: NSObject, NSOpenSavePanelDelegate {
    private let name: String

    init(name: String) { self.name = name }

    func panel(_: Any, shouldEnable url: URL) -> Bool { url.hasDirectoryPath || url.lastPathComponent == name }
}
