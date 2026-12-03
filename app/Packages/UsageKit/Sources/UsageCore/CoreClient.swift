import Foundation

/// Runs `usageai-core watch` as a child process and delivers its events on the main actor.
/// The child gets a pipe on standard input and exits when it closes, so it never outlives the
/// app. If it stops unexpectedly it is restarted with a growing delay (2 s … 60 s).
@MainActor
public final class CoreClient {
    public typealias Handler = @MainActor (CoreEvent) -> Void

    private let executable: URL
    private let handler: Handler
    private var process: Process?
    private var stdinPipe: Pipe?
    private var buffer = Data()
    private var arguments: [String] = []
    private var restartDelay: TimeInterval = 2
    private var stopping = false

    public init(executable: URL, handler: @escaping Handler) {
        self.executable = executable
        self.handler = handler
    }

    /// Starts (or restarts) the core with the given extra flags, e.g. ["--offline"].
    public func start(flags: [String]) {
        arguments = ["watch", "--exit-on-eof"] + flags
        stop()
        stopping = false
        launch()
    }

    public func stop() {
        stopping = true
        try? stdinPipe?.fileHandleForWriting.close()
        process?.terminate()
        process = nil
        stdinPipe = nil
        buffer.removeAll()
    }

    private func launch() {
        let p = Process()
        p.executableURL = executable
        p.arguments = arguments
        let out = Pipe()
        let input = Pipe()
        p.standardOutput = out
        p.standardInput = input
        p.standardError = FileHandle.nullDevice
        out.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let chunk = handle.availableData
            Task { @MainActor in self?.consume(chunk) }
        }
        p.terminationHandler = { [weak self] proc in
            out.fileHandleForReading.readabilityHandler = nil
            Task { @MainActor in self?.terminated(proc) }
        }
        do {
            try p.run()
            process = p
            stdinPipe = input
        } catch {
            handler(.problem(CoreProblem(source: "core", message: error.localizedDescription)))
            scheduleRestart()
        }
    }

    private func consume(_ chunk: Data) {
        guard !chunk.isEmpty else { return }
        buffer.append(chunk)
        while let nl = buffer.firstIndex(of: 0x0A) {
            let line = buffer[buffer.startIndex..<nl]
            buffer.removeSubrange(buffer.startIndex...nl)
            if let event = CoreEvent.decode(Data(line)) {
                restartDelay = 2
                handler(event)
            }
        }
    }

    private func terminated(_ proc: Process) {
        guard proc === process, !stopping else { return }
        process = nil
        handler(.problem(CoreProblem(source: "core", message: "usageai-core exited (\(proc.terminationStatus))")))
        scheduleRestart()
    }

    private func scheduleRestart() {
        let delay = restartDelay
        restartDelay = min(restartDelay * 2, 60)
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            guard let self, !self.stopping, self.process == nil else { return }
            self.launch()
        }
    }
}
