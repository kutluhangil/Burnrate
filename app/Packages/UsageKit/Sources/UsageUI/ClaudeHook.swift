import Foundation
import Observation
import SwiftUI
import UsageCore
import UsageTools

/// Whether Claude Code's status line feeds Burnrate its limits, and the Allow / Undo that changes
/// it. Nothing is written to Claude's settings until the user clicks Allow.
@MainActor @Observable
public final class ClaudeHook {
    /// The bundled core; nil until the app found it (tests leave it nil).
    public var core: URL? { didSet { refresh() } }
    public private(set) var status: StatusLineStatus?
    public private(set) var busy = false
    public private(set) var error: String?

    public init(status: StatusLineStatus? = nil) {
        self.status = status
    }

    public func refresh() { run(.status) }
    public func allow() { run(.install) }
    public func undo() { run(.uninstall) }

    private func run(_ action: StatusLineHook.Action) {
        guard let core, !busy else { return }
        busy = true
        Task {
            let result = await StatusLineHook.run(core: core, action)
            busy = false
            switch result {
            case .success(let s):
                status = s
                error = nil
            case .failure(let f):
                error = f.message
            }
        }
    }
}

/// The Allow button, or "Allowed · Undo" once the hook is in.
struct ClaudeHookControl: View {
    let hook: ClaudeHook
    var tint: Color = Dot.ink

    var body: some View {
        if hook.status?.installed == true {
            HStack(spacing: 8) {
                Text(L("Allowed")).foregroundStyle(tint.opacity(0.6))
                Button(L("Undo")) { hook.undo() }
                    .buttonStyle(.plain)
                    .underline()
                    .foregroundStyle(tint)
            }
            .font(Dot.small)
            .disabled(hook.busy)
        } else {
            Button(L("Allow")) { hook.allow() }
                .buttonStyle(AllowButton())
                .disabled(hook.busy || hook.core == nil && hook.status == nil)
        }
    }

    /// The line under the row's title.
    static func detail(_ hook: ClaudeHook) -> String {
        if let error = hook.error { return error }
        guard let s = hook.status, s.installed else {
            return hook.status?.otherCommand == true
                ? L("Claude Code sends its limits to the status line. Your current status line keeps running behind Burnrate.")
                : L("Claude Code sends its limits to the status line. Allow adds Burnrate there; Undo puts it back.")
        }
        guard let at = s.readingAt else { return L("Allowed. Limits arrive with Claude's next reply.") }
        return L("Last reading \(at.formatted(.relative(presentation: .named))).")
    }
}

private struct AllowButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .medium))
            .padding(.horizontal, 12)
            .frame(height: 24)
            .foregroundStyle(Dot.glass)
            .background(Capsule().fill(Color.white.opacity(0.92)))
            .contentShape(Capsule())
            .opacity(configuration.isPressed ? 0.75 : 1)
    }
}
