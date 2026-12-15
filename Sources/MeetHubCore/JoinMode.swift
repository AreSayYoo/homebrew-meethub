import Foundation

public enum JoinMode: String, Codable, CaseIterable {
    case automatic, system, chromeWindow, edgeWindow, chrome, edge, safari, embeddedChromium
    public var label: String {
        switch self {
        case .automatic: return "Automatic (recommended)"
        case .embeddedChromium: return "Inside MeetHub (experimental)"
        case .system: return "Default browser or app"
        case .chromeWindow: return "Dedicated Chrome window"
        case .edgeWindow: return "Dedicated Edge window"
        case .chrome: return "Chrome"
        case .edge: return "Edge"
        case .safari: return "Safari"
        }
    }
    public var bundleIdentifier: String? {
        switch self {
        case .chrome, .chromeWindow: return "com.google.Chrome"
        case .edge, .edgeWindow: return "com.microsoft.edgemac"
        case .safari: return "com.apple.Safari"
        default: return nil
        }
    }
    public var isDedicated: Bool { self == .chromeWindow || self == .edgeWindow }
    public func resolved(for provider: Provider, available: Set<String>) -> JoinMode {
        if self == .automatic {
            if provider == .meet || provider == .teams {
                if available.contains("com.google.Chrome") { return .chromeWindow }
                if available.contains("com.microsoft.edgemac") { return .edgeWindow }
            }
            return .system
        }
        // Explicit browser selections must never resolve to the system default.
        return self
    }
    public var normalBrowser: JoinMode {
        switch self {
        case .chromeWindow: return .chrome
        case .edgeWindow: return .edge
        default: return self
        }
    }
    public func arguments(for url: URL) -> [String]? {
        guard isDedicated, MeetingLink(url: url) != nil else { return nil }
        return ["--app=" + url.absoluteString]
    }
}

public struct MeetingRecord: Codable, Identifiable {
    public var id = UUID()
    public var title: String
    public var provider: Provider
    public var mode: JoinMode
    public var launchedAt: Date
    public var notes: String
    public init(title: String, provider: Provider, mode: JoinMode, launchedAt: Date = Date(), notes: String = "") {
        self.title = title
        self.provider = provider
        self.mode = mode
        self.launchedAt = launchedAt
        self.notes = notes
    }
}
