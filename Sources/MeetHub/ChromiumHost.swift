#if os(macOS)
import AppKit
import Foundation
import MeetHubCore

@MainActor enum ChromiumHost {
    static var bundleURL: URL? {
        let url = Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/cefsimple.app", isDirectory: true)
        guard let bundle = Bundle(url: url), bundle.bundleIdentifier == "local.meethub.chromium",
              let executable = bundle.executableURL,
              FileManager.default.isExecutableFile(atPath: executable.path) else { return nil }
        return url
    }
    static func launch(_ link: MeetingLink, onError: @escaping (String?) -> Void) {
        guard let bundleURL else { onError("Chromium is not included in this build."); return }
        if let active = NSRunningApplication.runningApplications(withBundleIdentifier: "local.meethub.chromium").first,
           !active.isTerminated {
            active.activate(options: [.activateAllWindows])
            onError("Chromium is already open. Close the existing meeting window before starting another.")
            return
        }
        let profile = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("MeetHub", isDirectory: true)
            .appendingPathComponent("ChromiumProfile", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: profile, withIntermediateDirectories: true,
                                                     attributes: [.posixPermissions: 0o700])
            try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: profile.path)
        } catch {
            onError("Could not create the private Chromium profile.")
            return
        }
        guard let arguments = ChromiumLaunch.arguments(url: link.url, profile: profile, hostBundle: bundleURL) else {
            onError("Invalid Chromium launch configuration.")
            return
        }
        let framework = bundleURL.appendingPathComponent("Contents/Frameworks/Chromium Embedded Framework.framework")
        let helper = bundleURL.appendingPathComponent("Contents/Frameworks/cefsimple Helper.app/Contents/MacOS/cefsimple Helper")
        guard FileManager.default.fileExists(atPath: framework.path),
              FileManager.default.isExecutableFile(atPath: helper.path) else {
            onError("Chromium framework or helper is missing from the installed app.")
            return
        }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.arguments = arguments
        configuration.activates = true
        NSWorkspace.shared.openApplication(at: bundleURL, configuration: configuration) { running, failure in
            Task { @MainActor in
                if failure != nil || running == nil {
                    onError("Chromium could not start. Use a supported browser from the Join menu.")
                } else {
                    onError(nil)
                }
            }
        }
    }
}
#endif
