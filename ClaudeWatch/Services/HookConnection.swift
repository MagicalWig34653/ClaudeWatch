import Foundation
import ClaudeWatchCore

/// App-side view of `HookInstaller`: the connection between Claude Code and ClaudeWatch.
struct HookConnection {
    var home: URL = FileManager.default.homeDirectoryForCurrentUser
    var bundledScript: URL? = Bundle.main.url(forResource: "claude-watch-hook", withExtension: "sh")

    /// The sandboxed App Store build cannot reach `~/.claude`.
    static var isSandboxed: Bool { ProcessInfo.processInfo.environment["APP_SANDBOX_CONTAINER_ID"] != nil }

    func installer(port: Int) -> HookInstaller? {
        bundledScript.map {
            HookInstaller(home: home, bundledScript: $0, port: port, defaultPort: Preferences.defaultListenerPort)
        }
    }
}
