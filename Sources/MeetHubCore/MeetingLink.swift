import Foundation

public enum Provider: String, Codable, CaseIterable {
    case zoom = "Zoom", teams = "Microsoft Teams", meet = "Google Meet", webex = "Webex"
    case goto = "GoTo Meeting", slack = "Slack", whereby = "Whereby", other = "Web link"
    public var symbol: String {
        switch self { case .teams: return "person.2.fill"; case .slack: return "number"; case .other: return "link"; default: return "video.fill" }
    }
}

public struct MeetingLink: Codable, Hashable {
    public let url: URL
    public var provider: Provider { Self.provider(for: url) }
    public init?(url: URL) {
        guard url.scheme?.lowercased() == "https", let host = url.host, !host.isEmpty, url.user == nil, url.password == nil else { return nil }
        self.url = url
    }
    public init?(text: String) {
        guard let url = URL(string: text.trimmingCharacters(in: .whitespacesAndNewlines)) else { return nil }
        self.init(url: url)
    }
    public static func provider(for url: URL) -> Provider {
        let h = (url.host ?? "").lowercased()
        func matches(_ domain: String) -> Bool { h == domain || h.hasSuffix("." + domain) }
        if matches("zoom.us") || matches("zoom.com") || matches("zoomgov.com") { return .zoom }
        if matches("teams.microsoft.com") || matches("teams.live.com") || matches("teams.cloud.microsoft") { return .teams }
        if h == "meet.google.com" { return .meet }
        if matches("webex.com") { return .webex }
        if matches("gotomeet.me") || matches("gotomeeting.com") || matches("goto.com") { return .goto }
        if matches("slack.com") { return .slack }
        if matches("whereby.com") { return .whereby }
        return .other
    }
    public var looksLikeMeeting: Bool {
        let p = url.path.lowercased()
        switch provider {
        case .zoom: return ["/j/", "/my/", "/wc/", "/join", "/s/"].contains { p.hasPrefix($0) }
        case .teams: return p.contains("meetup-join") || p.hasPrefix("/meet/") || p.hasPrefix("/l/meet/")
        case .meet: return p.count > 1 && p != "/landing"
        case .webex: return p.contains("meet") || p.contains("join") || p.contains(".php")
        case .goto: return p.count > 1
        case .slack: return p.contains("huddle") || p.contains("call")
        case .whereby: return p.count > 1
        case .other: return false
        }
    }
    public static func extract(from text: String) -> [MeetingLink] {
        let regex = try! NSRegularExpression(pattern: #"https://[^\s<>"']+"#, options: .caseInsensitive)
        let ns = text as NSString
        var seen = Set<URL>()
        return regex.matches(in: text, range: NSRange(location: 0, length: ns.length)).compactMap { match in
            let raw = ns.substring(with: match.range).trimmingCharacters(in: CharacterSet(charactersIn: ".,;!)]}"))
            guard let link = MeetingLink(text: raw), seen.insert(link.url).inserted else { return nil }
            return link
        }
    }
    public static func calendarLink(explicit: URL?, location: String?, notes: String?) -> MeetingLink? {
        let direct = explicit.flatMap { MeetingLink(url: $0) }
        let candidates = [direct].compactMap { $0 } + extract(from: location ?? "") + extract(from: notes ?? "")
        return candidates.first(where: { $0.looksLikeMeeting }) ?? direct
    }
}
