import Foundation

public enum ChromiumLaunch {
    public static func arguments(url: URL, profile: URL) -> [String]? {
        guard MeetingLink(url: url) != nil, profile.isFileURL, profile.path.hasPrefix("/") else { return nil }
        // Pass literal arguments, never a shell command. Do not disable Chromium security.
        return ["--url=" + url.absoluteString, "--meethub-profile=" + profile.path]
    }
}
