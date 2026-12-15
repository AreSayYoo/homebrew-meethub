import Foundation
import XCTest
@testable import MeetHubCore

final class ChromiumLaunchTests: XCTestCase {
    private let host = URL(fileURLWithPath: "/Applications/MeetHub.app/Contents/Helpers/cefsimple.app")
    private let profile = URL(fileURLWithPath: "/Users/test/Library/Application Support/MeetHub/ChromiumProfile")
    func testLaunchArgumentsPreserveURLAndPrivateProfile() {
        let url = URL(string: "https://meet.google.com/abc-defg-hij?x=a%3Bb")!
        let args = ChromiumLaunch.arguments(url: url, profile: profile, hostBundle: host)
        XCTAssertEqual(args, [
            "--url=" + url.absoluteString,
            "--meethub-profile=" + profile.path,
            "--main-bundle-path=" + host.path,
            "--framework-dir-path=" + host.path + "/Contents/Frameworks/Chromium Embedded Framework.framework",
            "--browser-subprocess-path=" + host.path + "/Contents/Frameworks/cefsimple Helper.app/Contents/MacOS/cefsimple Helper",
            "--log-file=" + profile.path + "/chromium-startup.log",
            "--log-severity=error"
        ])
        XCTAssertFalse(args?.contains("--no-sandbox") ?? true)
    }
    func testRejectsNonHTTPSAndNonFilePaths() {
        XCTAssertNil(ChromiumLaunch.arguments(url: URL(string: "file:///tmp/meeting")!, profile: profile, hostBundle: host))
        let url = URL(string: "https://example.com")!
        XCTAssertNil(ChromiumLaunch.arguments(url: url, profile: URL(string: "https://example.com")!, hostBundle: host))
        XCTAssertNil(ChromiumLaunch.arguments(url: url, profile: profile, hostBundle: URL(fileURLWithPath: "/tmp/not-a-bundle")))
    }
}
