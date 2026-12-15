import XCTest
@testable import MeetHubCore
final class MeetingLinkTests: XCTestCase {
    func testProviders() {
        let examples: [(String, Provider)] = [
            ("https://us02web.zoom.us/j/123?pwd=abc", .zoom),
            ("https://teams.microsoft.com/l/meetup-join/abc", .teams),
            ("https://meet.google.com/abc-defg-hij", .meet),
            ("https://example.webex.com/meet/alex", .webex),
            ("https://gotomeet.me/alex", .goto),
            ("https://example.com/call", .other)
        ]
        for (url, provider) in examples { XCTAssertEqual(MeetingLink(text: url)?.provider, provider) }
    }
    func testExtractionAndPreference() {
        let links = MeetingLink.extract(from: "Join (https://meet.google.com/abc-defg-hij). https://meet.google.com/abc-defg-hij")
        XCTAssertEqual(links.count, 1)
        XCTAssertEqual(MeetingLink.calendarLink(explicit: URL(string: "https://example.com"), location: nil, notes: "https://zoom.us/j/42")?.provider, .zoom)
        XCTAssertNil(MeetingLink.calendarLink(explicit: nil, location: nil, notes: "https://example.com"))
    }
    func testUnsafeAndLookalike() {
        XCTAssertNil(MeetingLink(text: "file:///tmp/a"))
        XCTAssertNil(MeetingLink(text: "http://example.com"))
        XCTAssertNil(MeetingLink(text: "https://user:pass@example.com"))
        XCTAssertEqual(MeetingLink(text: "https://zoom.us.evil.example/j/1")?.provider, .other)
    }
}
