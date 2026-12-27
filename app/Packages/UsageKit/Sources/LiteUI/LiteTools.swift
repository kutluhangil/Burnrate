import SwiftUI

/// The tools Burnrate Lite can read. They are told apart by a name and a coloured dot; their logos
/// belong to their makers and are not in the app.
public enum LiteTools {
    /// Provider ids in display order.
    public static let providers = ["claude", "codex", "antigravity", "gemini", "copilot"]

    static func name(_ provider: String) -> String {
        switch provider {
        case "claude": "Claude Code"
        case "codex": "Codex"
        case "antigravity": "Antigravity"
        case "gemini": "Gemini CLI"
        case "copilot": "Copilot CLI"
        default: provider
        }
    }

    /// The name where space is short.
    static func shortName(_ provider: String) -> String {
        switch provider {
        case "claude": "Claude"
        case "gemini": "Gemini"
        case "copilot": "Copilot"
        default: name(provider)
        }
    }

    static func color(_ provider: String) -> Color {
        switch provider {
        case "claude": Ink.ember
        case "codex": Ink.rain
        case "antigravity": Ink.mint
        case "gemini": Ink.rose
        default: Ink.cloud
        }
    }
}

/// A folder the user opens to the app: where one or two of the tools keep their logs.
public struct ToolFolder: Identifiable, Sendable, Equatable {
    public let id: String
    public let name: String
    /// The usual folder in the home folder.
    public let path: String
    /// The variable that names the folder to the core.
    let variable: String
    let providers: [String]
    /// One of these inside says it is the right folder.
    let landmarks: [String]

    public static let all = [
        ToolFolder(id: "claude", name: "Claude Code", path: ".claude", variable: "CLAUDE_CONFIG_DIR",
                   providers: ["claude"], landmarks: ["projects"]),
        ToolFolder(id: "codex", name: "Codex", path: ".codex", variable: "CODEX_HOME",
                   providers: ["codex"], landmarks: ["sessions", "archived_sessions"]),
        ToolFolder(id: "gemini", name: "Antigravity, Gemini CLI", path: ".gemini", variable: "BURNRATE_GEMINI_DIR",
                   providers: ["antigravity", "gemini"], landmarks: ["tmp", "antigravity", "antigravity-cli", "antigravity-ide"]),
        ToolFolder(id: "copilot", name: "Copilot CLI", path: ".copilot", variable: "COPILOT_HOME",
                   providers: ["copilot"], landmarks: ["session-state"]),
    ]
}
