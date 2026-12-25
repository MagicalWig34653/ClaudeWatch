import XCTest
@testable import ClaudeWatchCore

final class HookInstallerTests: XCTestCase {
    private var home: URL!
    private var script: URL!
    private let fileManager = FileManager.default

    override func setUpWithError() throws {
        home = fileManager.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try fileManager.createDirectory(at: home, withIntermediateDirectories: true)
        script = home.appendingPathComponent("bundled.sh")
        try Data("#!/bin/sh\nexit 0\n".utf8).write(to: script)
    }

    override func tearDownWithError() throws {
        try? fileManager.removeItem(at: home)
    }

    private var settingsURL: URL { home.appendingPathComponent(".claude/settings.json") }
    private var scriptURL: URL { home.appendingPathComponent(".claude/hooks/claude-watch-hook.sh") }

    private func installer(port: Int = 17831) -> HookInstaller {
        HookInstaller(home: home, bundledScript: script, port: port, defaultPort: 17831)
    }

    private func settings() throws -> [String: Any] {
        try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: settingsURL)) as? [String: Any])
    }

    private func commands(_ event: String) throws -> [String] {
        let hooks = try XCTUnwrap(settings()["hooks"] as? [String: Any])
        let groups = hooks[event] as? [[String: Any]] ?? []
        return groups.flatMap { ($0["hooks"] as? [[String: Any]] ?? []).compactMap { $0["command"] as? String } }
    }

    private func writeSettings(_ text: String) throws {
        try fileManager.createDirectory(at: settingsURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: settingsURL)
    }

    func testInstallOnFreshMachineCreatesExecutableScriptAndAllHooks() throws {
        XCTAssertEqual(installer().state(), .notInstalled)
        try installer().install()
        XCTAssertTrue(fileManager.isExecutableFile(atPath: scriptURL.path))
        for event in HookInstaller.events {
            XCTAssertEqual(try commands(event.name), ["~/.claude/hooks/claude-watch-hook.sh"], event.name)
        }
        XCTAssertEqual(installer().state(), .installed)
    }

    func testInstallKeepsForeignSettingsAndHooksAndIsIdempotent() throws {
        try writeSettings(#"{"model":"opus","hooks":{"Stop":[{"hooks":[{"type":"command","command":"say done"}]}]}}"#)
        try installer().install()
        try installer().install()
        XCTAssertEqual(try settings()["model"] as? String, "opus")
        XCTAssertEqual(try commands("Stop"), ["say done", "~/.claude/hooks/claude-watch-hook.sh"])
        let backup = settingsURL.appendingPathExtension("claudewatch-backup")
        XCTAssertTrue(try String(contentsOf: backup, encoding: .utf8).contains("say done"))
    }

    func testInvalidSettingsAreLeftUntouched() throws {
        try writeSettings("{ not json")
        XCTAssertThrowsError(try installer().install())
        XCTAssertEqual(try String(contentsOf: settingsURL, encoding: .utf8), "{ not json")
    }

    func testChangedPortIsOutdatedAndReinstallReplacesCommand() throws {
        try installer().install()
        XCTAssertEqual(installer(port: 18000).state(), .outdated)
        try installer(port: 18000).install()
        XCTAssertEqual(try commands("Stop"), ["CLAUDE_WATCH_PORT=18000 ~/.claude/hooks/claude-watch-hook.sh"])
    }

    func testSymlinkedSettingsStaySymlinkedAndKeepPermissions() throws {
        let target = home.appendingPathComponent("dotfiles.json")
        try Data("{}".utf8).write(to: target)
        try fileManager.setAttributes([.posixPermissions: 0o600], ofItemAtPath: target.path)
        try fileManager.createDirectory(at: settingsURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try fileManager.createSymbolicLink(at: settingsURL, withDestinationURL: target)
        try installer().install()
        XCTAssertNoThrow(try fileManager.destinationOfSymbolicLink(atPath: settingsURL.path))
        XCTAssertTrue(try String(contentsOf: target, encoding: .utf8).contains("claude-watch-hook"))
        let mode = try fileManager.attributesOfItem(atPath: target.path)[.posixPermissions] as? NSNumber
        XCTAssertEqual(mode?.intValue, 0o600)
    }

    func testUninstallRemovesOwnHooksAndScriptButKeepsForeignSettings() throws {
        try writeSettings(#"{"model":"opus","hooks":{"Stop":[{"hooks":[{"type":"command","command":"say done"}]}]}}"#)
        try installer().install()
        try installer().uninstall()
        XCTAssertEqual(try settings()["model"] as? String, "opus")
        XCTAssertEqual(try commands("Stop"), ["say done"])
        let hooks = try XCTUnwrap(settings()["hooks"] as? [String: Any])
        XCTAssertEqual(Array(hooks.keys), ["Stop"])
        XCTAssertFalse(fileManager.fileExists(atPath: scriptURL.path))
        XCTAssertEqual(installer().state(), .notInstalled)
    }

    func testUninstallLeavesInvalidSettingsAndScriptUntouched() throws {
        try installer().install()
        try writeSettings("{ not json")
        XCTAssertThrowsError(try installer().uninstall())
        XCTAssertEqual(try String(contentsOf: settingsURL, encoding: .utf8), "{ not json")
        XCTAssertTrue(fileManager.fileExists(atPath: scriptURL.path))
    }

    func testBackupKeepsTheStateFromBeforeClaudeWatch() throws {
        try writeSettings(#"{"model":"opus"}"#)
        try installer().install()
        try installer(port: 18000).install()
        let backup = settingsURL.appendingPathExtension("claudewatch-backup")
        XCTAssertFalse(try String(contentsOf: backup, encoding: .utf8).contains("claude-watch-hook"))
    }
}
