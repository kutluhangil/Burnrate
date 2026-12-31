import Foundation

/// Runs the core's `watch` as a child process and delivers its events on the main actor.
/// The child gets a pipe on standard input and exits when it closes, so it never outlives the
/// app. If it stops unexpectedly it is restarted with a growing delay (2 s … 60 s), which starts over
/// after a run of a minute.
@MainActor
public final class CoreClient {
    public typealias Handler = @MainActor (CoreEvent) -> Void

    private let executable: URL
    private let handler: Handler
    private var process: Process?
    private var stdinPipe: Pipe?
    private var outPipe: Pipe?
    private var buffer = Data()
    private var arguments: [String] = []
    /// Added to the app's own environment for the core, e.g. the folders a sandboxed app may read.
    public var environment: [String: String] = [:]
    private var restartDelay: TimeInterval = 2
    private var launchedAt = ContinuousClock.now
    private var restartTask: Task<Void, Never>?
    private var stopping = false

    public init(executable: URL, handler: @escaping Handler) {
        self.executable = executable
        self.handler = handler
    }

    /// Starts (or restarts) the core with the given extra flags, e.g. ["--offline"].
    /// `oneShot` flags are appended only to the immediate launch, never on crash restarts.
    public func start(flags: [String], oneShot: [String] = []) {
        arguments = ["watch", "--exit-on-eof"] + flags
        stop()
        restartDelay = 2
        stopping = false
        launch(extra: oneShot)
    }

    public func stop() {
        stopping = true
        restartTask?.cancel()
        restartTask = nil
        // The reader stays until the child closes the pipe: a core that is writing a snapshot larger
        // than the pipe could otherwise never finish it and exit. `consume` drops what still comes.
        outPipe = nil
        try? stdinPipe?.fileHandleForWriting.close()
        process?.terminate()
        process = nil
        stdinPipe = nil
        buffer.removeAll(keepingCapacity: false)
    }

    private func launch(extra: [String] = []) {
        buffer.removeAll(keepingCapacity: false)
        let p = Process()
        p.executableURL = executable
        p.arguments = arguments + extra
        if !environment.isEmpty {
            p.environment = ProcessInfo.processInfo.environment.merging(environment) { _, new in new }
        }
        let out = Pipe()
        let input = Pipe()
        p.standardOutput = out
        p.standardInput = input
        p.standardError = FileHandle.nullDevice
        out.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let chunk = handle.availableData
            if chunk.isEmpty {
                handle.readabilityHandler = nil
            }
            // Through the main queue, which keeps the order of the chunks.
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.consume(chunk, from: p) } }
        }
        p.terminationHandler = { [weak self] proc in
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.terminated(proc) } }
        }
        do {
            try p.run()
            process = p
            launchedAt = .now
            stdinPipe = input
            outPipe = out
        } catch {
            out.fileHandleForReading.readabilityHandler = nil
            process = nil
            stdinPipe = nil
            outPipe = nil
            handler(.problem(CoreProblem(source: "core", message: error.localizedDescription)))
            scheduleRestart()
        }
    }

    private func consume(_ chunk: Data, from proc: Process) {
        guard proc === process, !chunk.isEmpty else { return }
        buffer.append(chunk)
        while let nl = buffer.firstIndex(of: 0x0A) {
            let line = buffer[buffer.startIndex..<nl]
            buffer.removeSubrange(buffer.startIndex...nl)
            if let event = CoreEvent.decode(Data(line)) {
                handler(event)
            }
        }
    }

    private func terminated(_ proc: Process) {
        guard proc === process, !stopping else { return }
        outPipe?.fileHandleForReading.readabilityHandler = nil
        outPipe = nil
        stdinPipe = nil
        process = nil
        buffer.removeAll(keepingCapacity: false)
        // A core that dies soon after each start must not be started every two seconds.
        if launchedAt.duration(to: .now) > .seconds(60) { restartDelay = 2 }
        handler(.problem(CoreProblem(source: "core", message: "\(executable.lastPathComponent) exited (\(proc.terminationStatus))")))
        scheduleRestart()
    }

    private func scheduleRestart() {
        restartTask?.cancel()
        let delay = restartDelay
        restartDelay = min(restartDelay * 2, 60)
        restartTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled, let self, !self.stopping, self.process == nil else { return }
            self.launch()
        }
    }
}
