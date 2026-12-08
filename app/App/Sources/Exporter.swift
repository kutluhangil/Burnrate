import AppKit
import UniformTypeIdentifiers
import UsageCore

/// Saves the usage history: CSV from the latest snapshot (one row per day and tool), JSON as the
/// core prints it.
@MainActor
enum Exporter {
    static func save(format: String, snapshot: Snapshot?, core: URL?, disabled: Set<String> = []) {
        let panel = NSSavePanel()
        let stamp = Date.now.formatted(.iso8601.year().month().day())
        panel.nameFieldStringValue = "burnrate-\(stamp).\(format)"
        panel.allowedContentTypes = [format == "csv" ? .commaSeparatedText : .json]
        NSApp.activate()
        guard panel.runModal() == .OK, let url = panel.url else { return }
        if format == "csv" {
            guard let snapshot else {
                showError(String(localized: "No data to export yet."))
                return
            }
            do {
                try Data(csv(snapshot).utf8).write(to: url, options: .atomic)
            } catch {
                NSAlert(error: error).runModal()
            }
            return
        }
        guard let core else {
            showError(String(localized: "Could not export JSON."))
            return
        }
        let disabledList = disabled.sorted()
        Task.detached {
            do {
                guard let data = json(core: core, disabled: disabledList), !data.isEmpty else {
                    await MainActor.run { showError(String(localized: "Could not export JSON.")) }
                    return
                }
                try data.write(to: url, options: .atomic)
            } catch {
                await MainActor.run { _ = NSAlert(error: error).runModal() }
            }
        }
    }

    /// date,tool,cost_usd,tokens,active_minutes
    static func csv(_ s: Snapshot) -> String {
        var lines = ["date,tool,cost_usd,tokens,active_minutes"]
        for day in s.daily {
            for (id, e) in day.providers.sorted(by: { $0.key < $1.key }) {
                lines.append("\(day.date),\(id),\(String(format: "%.4f", e.cost)),\(e.tokens),\(e.activeS / 60)")
            }
        }
        return lines.joined(separator: "\n") + "\n"
    }

    private static func showError(_ message: String) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = message
        alert.runModal()
    }

    nonisolated private static func json(core: URL, disabled: [String]) -> Data? {
        let p = Process()
        p.executableURL = core
        var args = ["json", "--offline"]
        if !disabled.isEmpty {
            args += ["--disable", disabled.joined(separator: ",")]
        }
        p.arguments = args
        let out = Pipe()
        p.standardOutput = out
        p.standardError = FileHandle.nullDevice
        do { try p.run() } catch { return nil }
        let data = out.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return p.terminationStatus == 0 ? data : nil
    }
}
