import Foundation
import Testing
@testable import UsageCore

@MainActor
struct CoreClientTests {
    /// A core that is asked to stop while it writes a snapshot larger than the pipe still gets to
    /// its exit: the client keeps emptying the pipe until the child is gone.
    @Test func stoppedCoreIsNotLeftBlockedOnItsPipe() async throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: "burnrate-core-client-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let started = dir.appending(path: "started"), finished = dir.appending(path: "finished")
        let script = dir.appending(path: "core.sh")
        try """
        #!/bin/sh
        trap '' TERM
        touch "$STARTED"
        cat >/dev/null
        head -c 400000 /dev/zero
        touch "$FINISHED"
        """.write(to: script, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: script.path)

        let client = CoreClient(executable: script) { _ in }
        client.environment = ["STARTED": started.path, "FINISHED": finished.path]
        client.start(flags: [])
        #expect(await appears(started))
        client.stop()
        #expect(await appears(finished))
    }

    /// A core that writes one good event and dies is not started again every two seconds.
    @Test func aCoreThatKeepsDyingIsStartedLessAndLess() async throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: "burnrate-core-client-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let script = dir.appending(path: "core.sh"), starts = dir.appending(path: "starts")
        try """
        #!/bin/sh
        echo x >> "$STARTS"
        echo '{"type":"error","source":"claude","message":"m"}'
        """.write(to: script, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: script.path)

        var problems: [String] = []
        let client = CoreClient(executable: script) { if case .problem(let p) = $0 { problems.append(p.source) } }
        client.environment = ["STARTS": starts.path]
        client.start(flags: [])
        try await Task.sleep(for: .seconds(5)) // starts at 0 and 2 s; the third would come at 6 s
        client.stop()
        #expect(try String(contentsOf: starts, encoding: .utf8).count == 4)
        #expect(problems == ["claude", "core", "claude", "core"])
    }

    private func appears(_ file: URL) async -> Bool {
        for _ in 0..<100 {
            if FileManager.default.fileExists(atPath: file.path) { return true }
            try? await Task.sleep(for: .milliseconds(50))
        }
        return false
    }
}
