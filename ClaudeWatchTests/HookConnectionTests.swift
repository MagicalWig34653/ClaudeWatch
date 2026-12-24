import XCTest
@testable import ClaudeWatch
import ClaudeWatchCore

/// End to end as on a new machine: connect with the script shipped inside the app,
/// then run the command from settings.json the way Claude Code does.
@MainActor
final class HookConnectionTests: XCTestCase {
    func testConnectedHookDeliversAnEventToTheListener() async throws {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: home) }

        let listener = ClaudeEventListener()
        let port = Int.random(in: 40_000...49_000)
        listener.start(port: UInt16(port))
        defer { listener.stop() }
        for _ in 0..<50 where !listener.isRunning { try await Task.sleep(nanoseconds: 50_000_000) }

        let installer = try XCTUnwrap(HookConnection(home: home).installer(port: port), "hook script is missing in the app")
        try installer.install()
        XCTAssertEqual(installer.state(), .installed)

        let settings = try XCTUnwrap(JSONSerialization.jsonObject(
            with: Data(contentsOf: home.appendingPathComponent(".claude/settings.json"))) as? [String: Any])
        let hooks = try XCTUnwrap(settings["hooks"] as? [String: Any])
        let stop = try XCTUnwrap((hooks["Stop"] as? [[String: Any]])?.first?["hooks"] as? [[String: Any]])
        let command = try XCTUnwrap(stop.first?["command"] as? String)

        let received = expectation(description: "event delivered")
        listener.onPayload = { payload in
            XCTAssertEqual(payload.sessionID, "fresh-install")
            received.fulfill()
        }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", command]
        process.environment = ["HOME": home.path, "PATH": "/usr/bin:/bin"]
        let input = Pipe()
        process.standardInput = input
        try process.run()
        input.fileHandleForWriting.write(Data(#"{"hook_event_name":"Stop","session_id":"fresh-install","cwd":"/tmp/demo"}"#.utf8))
        try input.fileHandleForWriting.close()
        await fulfillment(of: [received], timeout: 5)
    }

    func testSwitchesAreOnlyOperableWhenTheChannelCanDeliver() {
        let fresh = ChannelAvailability(authorization: .notDetermined, nativeEnabled: true,
                                        pushoverEnabled: true, hasPushoverCredentials: false)
        XCTAssertFalse(fresh.native)
        XCTAssertFalse(fresh.pushover)
        let ready = ChannelAvailability(authorization: .authorized, nativeEnabled: true,
                                        pushoverEnabled: true, hasPushoverCredentials: true)
        XCTAssertTrue(ready.native)
        XCTAssertTrue(ready.pushover)
    }
}
