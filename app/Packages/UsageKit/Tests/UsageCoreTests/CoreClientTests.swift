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

    private func appears(_ file: URL) async -> Bool {
        for _ in 0..<100 {
            if FileManager.default.fileExists(atPath: file.path) { return true }
            try? await Task.sleep(for: .milliseconds(50))
        }
        return false
    }
}
