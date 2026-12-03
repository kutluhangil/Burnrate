import AppKit
import UniformTypeIdentifiers
import UsageCore

/// Saves the usage history: CSV from the latest snapshot (one row per day and tool), JSON as the
/// core prints it.
@MainActor
enum Exporter {
    static func save(format: String, snapshot: Snapshot?, core: URL?) {
        let panel = NSSavePanel()
        let stamp = Date.now.formatted(.iso8601.year().month().day())
        panel.nameFieldStringValue = "usageai-\(stamp).\(format)"
        panel.allowedContentTypes = [format == "csv" ? .commaSeparatedText : .json]
        NSApp.activate()
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let data: Data? = format == "csv" ? snapshot.map { Data(csv($0).utf8) } : core.flatMap(json)
        do {
            try data?.write(to: url, options: .atomic)
        } catch {
            NSAlert(error: error).runModal()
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

    private static func json(core: URL) -> Data? {
        let p = Process()
        p.executableURL = core
        p.arguments = ["json", "--offline"]
        let out = Pipe()
        p.standardOutput = out
        p.standardError = FileHandle.nullDevice
        do { try p.run() } catch { return nil }
        let data = out.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return p.terminationStatus == 0 ? data : nil
    }
}
