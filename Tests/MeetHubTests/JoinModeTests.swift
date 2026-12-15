import Foundation
import XCTest
@testable import MeetHubCore

final class JoinModeTests: XCTestCase {
    func testAutomaticUsesChromiumForMeetAndTeams() {
        let chrome: Set<String> = ["com.google.Chrome"]
        let edge: Set<String> = ["com.microsoft.edgemac"]
        XCTAssertEqual(JoinMode.automatic.resolved(for: .meet, available: chrome), .chromeWindow)
        XCTAssertEqual(JoinMode.automatic.resolved(for: .teams, available: edge), .edgeWindow)
        XCTAssertEqual(JoinMode.automatic.resolved(for: .zoom, available: chrome), .system)
        XCTAssertEqual(JoinMode.automatic.resolved(for: .meet, available: []), .system)
    }
    func testPreferenceFallbackAndSafeArguments() {
        XCTAssertEqual(JoinMode.chromeWindow.resolved(for: .zoom, available: []), .chromeWindow)
        XCTAssertEqual(JoinMode.edge.resolved(for: .teams, available: []), .edge)
        XCTAssertEqual(JoinMode.chromeWindow.normalBrowser, .chrome)
        XCTAssertEqual(JoinMode.edgeWindow.normalBrowser, .edge)
        XCTAssertEqual(JoinMode.safari.resolved(for: .meet, available: ["com.apple.Safari"]), .safari)
        let url = URL(string: "https://meet.google.com/abc-defg-hij?test=a%3Bb")!
        XCTAssertEqual(JoinMode.chromeWindow.arguments(for: url), ["--app=" + url.absoluteString])
        XCTAssertNil(JoinMode.chromeWindow.arguments(for: URL(string: "file:///tmp/test")!))
        XCTAssertNil(JoinMode.system.arguments(for: url))
    }
    func testHistoryRoundTripDoesNotStoreMeetingURL() throws {
        let record = MeetingRecord(title: "Standup", provider: .meet, mode: .chromeWindow, notes: "Follow up")
        let data = try JSONEncoder().encode(record)
        XCTAssertEqual(try JSONDecoder().decode(MeetingRecord.self, from: data).notes, "Follow up")
        XCTAssertNil((try JSONSerialization.jsonObject(with: data) as? [String: Any])?["url"])
    }
}
