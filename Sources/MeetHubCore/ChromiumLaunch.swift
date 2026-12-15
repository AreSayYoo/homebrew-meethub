import Foundation

public enum ChromiumLaunch {
    public static func arguments(url: URL, profile: URL, hostBundle: URL) -> [String]? {
        guard MeetingLink(url: url) != nil, profile.isFileURL, profile.path.hasPrefix("/"),
              hostBundle.isFileURL, hostBundle.path.hasPrefix("/"), hostBundle.pathExtension == "app" else { return nil }
        let frameworks = hostBundle.appendingPathComponent("Contents/Frameworks", isDirectory: true)
        let framework = frameworks.appendingPathComponent("Chromium Embedded Framework.framework", isDirectory: true)
        let helper = frameworks.appendingPathComponent("cefsimple Helper.app/Contents/MacOS/cefsimple Helper")
        let log = profile.appendingPathComponent("chromium-startup.log")
        // CEF otherwise assumes that the outermost .app owns the framework and helpers.
        // Keep arguments separate and preserve the sandbox.
        return [
            "--url=" + url.absoluteString,
            "--meethub-profile=" + profile.path,
            "--main-bundle-path=" + hostBundle.path,
            "--framework-dir-path=" + framework.path,
            "--browser-subprocess-path=" + helper.path,
            "--log-file=" + log.path,
            "--log-severity=error"
        ]
    }
}
