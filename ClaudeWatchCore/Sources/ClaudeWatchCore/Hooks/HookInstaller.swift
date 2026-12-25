import Foundation

/// Connects Claude Code to ClaudeWatch: installs the bundled hook script and
/// adds its entries to `~/.claude/settings.json`. Runs only on explicit user action.
public struct HookInstaller {
    public enum State: Equatable, Sendable {
        case notInstalled
        /// Hooks of ClaudeWatch exist but script, events or port no longer match.
        case outdated
        case installed
    }

    public enum InstallError: LocalizedError, Equatable {
        case unreadableSettings(path: String)

        public var errorDescription: String? {
            switch self {
            case .unreadableSettings(let path):
                return "\(path) is not valid JSON, so ClaudeWatch left it unchanged. Fix the file, then connect again."
            }
        }
    }

    public static let scriptName = "claude-watch-hook.sh"

    public static let events: [(name: String, matcher: String?)] = [
        ("SessionStart", nil),
        ("UserPromptSubmit", nil),
        ("PreToolUse", "AskUserQuestion|ExitPlanMode"),
        ("PermissionRequest", "*"),
        ("PostToolUse", "*"),
        ("Notification", nil),
        ("Stop", nil),
        ("StopFailure", nil),
        ("SessionEnd", nil),
    ]

    private let home: URL
    private let bundledScript: URL
    private let command: String
    private var fileManager: FileManager { .default }

    public init(home: URL, bundledScript: URL, port: Int, defaultPort: Int) {
        self.home = home
        self.bundledScript = bundledScript
        let path = "~/.claude/hooks/\(Self.scriptName)"
        command = port == defaultPort ? path : "CLAUDE_WATCH_PORT=\(port) \(path)"
    }

    private var scriptURL: URL { home.appendingPathComponent(".claude/hooks/\(Self.scriptName)") }
    private var settingsURL: URL { home.appendingPathComponent(".claude/settings.json") }

    public func state() -> State {
        guard let settings = try? readSettings() else { return .notInstalled }
        let hooks = settings["hooks"] as? [String: Any] ?? [:]
        let installed = Self.events.map { event in
            (hooks[event.name] as? [[String: Any]] ?? [])
                .flatMap { $0["hooks"] as? [[String: Any]] ?? [] }
                .compactMap { $0["command"] as? String }
                .filter { $0.contains(Self.scriptName) }
        }
        if installed.allSatisfy(\.isEmpty) { return .notInstalled }
        let scriptMatches = fileManager.isExecutableFile(atPath: scriptURL.path)
            && fileManager.contentsEqual(atPath: scriptURL.path, andPath: bundledScript.path)
        return scriptMatches && installed.allSatisfy({ $0 == [command] }) ? .installed : .outdated
    }

    public func install() throws {
        // Read first: an unreadable settings file must leave everything untouched.
        var settings = try readSettings()
        var hooks = settings["hooks"] as? [String: Any] ?? [:]
        for event in Self.events {
            var groups = (hooks[event.name] as? [[String: Any]] ?? []).compactMap(removingOwnHooks)
            var group: [String: Any] = ["hooks": [["type": "command", "command": command, "timeout": 5] as [String: Any]]]
            group["matcher"] = event.matcher
            groups.append(group)
            hooks[event.name] = groups
        }
        settings["hooks"] = hooks

        try fileManager.createDirectory(at: scriptURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(contentsOf: bundledScript).write(to: scriptURL, options: .atomic)
        try fileManager.setAttributes([.posixPermissions: 0o755], ofItemAtPath: scriptURL.path)
        try write(settings)
    }

    /// Removes what `install` added. Everything else in the settings stays.
    public func uninstall() throws {
        var settings = try readSettings()
        if var hooks = settings["hooks"] as? [String: Any] {
            for event in Self.events {
                guard let groups = hooks[event.name] as? [[String: Any]] else { continue }
                let remaining = groups.compactMap(removingOwnHooks)
                hooks[event.name] = remaining.isEmpty ? nil : remaining
            }
            settings["hooks"] = hooks.isEmpty ? nil : hooks
            try write(settings)
        }
        if fileManager.fileExists(atPath: scriptURL.path) {
            try fileManager.removeItem(at: scriptURL)
        }
    }

    private func removingOwnHooks(_ group: [String: Any]) -> [String: Any]? {
        guard let entries = group["hooks"] as? [[String: Any]] else { return group }
        let foreign = entries.filter { !(($0["command"] as? String)?.contains(Self.scriptName) ?? false) }
        if foreign.count == entries.count { return group }
        if foreign.isEmpty { return nil }
        var result = group
        result["hooks"] = foreign
        return result
    }

    private func readSettings() throws -> [String: Any] {
        guard fileManager.fileExists(atPath: settingsURL.path) else { return [:] }
        let data = try Data(contentsOf: settingsURL)
        if String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return [:] }
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              object["hooks"] == nil || object["hooks"] is [String: Any] else {
            throw InstallError.unreadableSettings(path: settingsURL.path)
        }
        return object
    }

    private func write(_ settings: [String: Any]) throws {
        try fileManager.createDirectory(at: settingsURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        // Write through a symlink (dotfiles, cswap) instead of replacing it.
        let target = settingsURL.resolvingSymlinksInPath()
        var permissions: Any?
        if fileManager.fileExists(atPath: target.path) {
            permissions = try fileManager.attributesOfItem(atPath: target.path)[.posixPermissions]
            let backup = settingsURL.appendingPathExtension("claudewatch-backup")
            // Keep the first copy: it is the state from before ClaudeWatch.
            if !fileManager.fileExists(atPath: backup.path) {
                try fileManager.copyItem(at: target, to: backup)
            }
        }
        let data = try JSONSerialization.data(withJSONObject: settings, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
        try data.write(to: target, options: .atomic)
        if let permissions {
            try fileManager.setAttributes([.posixPermissions: permissions], ofItemAtPath: target.path)
        }
    }
}
