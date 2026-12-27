import Foundation
import UsageCore

/// The Claude Code status line hook, as `burnrate-core statusline status|install|uninstall`
/// reports it (docs/API.md).
public struct StatusLineStatus: Decodable, Sendable, Equatable {
    public let installed: Bool
    public let settings: String
    /// The user's own status line runs behind the hook.
    public let chained: Bool
    /// Another status line is set; allowing the hook keeps it running behind.
    public let otherCommand: Bool
    /// The last time the hook learned a new reading.
    public let readingAt: Date?

    public init(installed: Bool, settings: String = "", chained: Bool = false, otherCommand: Bool = false,
                readingAt: Date? = nil) {
        self.installed = installed
        self.settings = settings
        self.chained = chained
        self.otherCommand = otherCommand
        self.readingAt = readingAt
    }
}

public enum StatusLineHook {
    public enum Action: String, Sendable { case status, install, uninstall }

    public struct Failure: Error, LocalizedError {
        public let message: String
        public var errorDescription: String? { message }
    }

    /// Runs the core once with `statusline <action>` and decodes what it prints.
    public static func run(core: URL, _ action: Action) async -> Result<StatusLineStatus, Failure> {
        await Task.detached {
            let p = Process()
            p.executableURL = core
            p.arguments = ["statusline", action.rawValue]
            let out = Pipe()
            let err = Pipe()
            p.standardOutput = out
            p.standardError = err
            p.standardInput = FileHandle.nullDevice
            do {
                try p.run()
            } catch {
                return .failure(Failure(message: error.localizedDescription))
            }
            let data = out.fileHandleForReading.readDataToEndOfFile()
            let errData = err.fileHandleForReading.readDataToEndOfFile()
            p.waitUntilExit()
            guard p.terminationStatus == 0 else {
                let text = (String(bytes: errData, encoding: .utf8) ?? "")
                    .replacingOccurrences(of: "burnrate-core: ", with: "")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                return .failure(Failure(message: text.isEmpty ? "burnrate-core exited (\(p.terminationStatus))" : text))
            }
            do {
                return .success(try Snapshot.decoder().decode(StatusLineStatus.self, from: data))
            } catch {
                return .failure(Failure(message: error.localizedDescription))
            }
        }.value
    }
}
