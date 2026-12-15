import Foundation
import XCTest
@testable import MeetHubCore

final class ChromiumLaunchTests: XCTestCase {
    func testLaunchArgumentsPreserveURLAndPrivateProfile() {
        let url = URL(string: "https://meet.google.com/abc-defg-hij?x=a%3Bb")!
        let profile = URL(fileURLWithPath: "/Users/test/Library/Application Support/MeetHub/ChromiumProfile")
        XCTAssertEqual(ChromiumLaunch.arguments(url: url, profile: profile),
                       ["--url=" + url.absoluteString, "--meethub-profile=" + profile.path])
    }
    func testRejectsNonHTTPSAndNonFileProfile() {
        let profile = URL(fileURLWithPath: "/tmp/profile")
        XCTAssertNil(ChromiumLaunch.arguments(url: URL(string: "file:///tmp/meeting")!, profile: profile))
        XCTAssertNil(ChromiumLaunch.arguments(url: URL(string: "https://example.com")!, profile: URL(string: "https://example.com")!))
    }
}
