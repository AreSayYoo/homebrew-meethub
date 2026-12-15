#if os(macOS)
import SwiftUI
import EventKit
import AppKit
import WebKit
import Combine
import MeetHubCore

struct AgendaEvent: Identifiable {
    let id: String
    let title: String
    let start: Date
    let end: Date
    let allDay: Bool
    let calendar: String
    let link: MeetingLink?
}
struct SavedRoom: Identifiable, Codable {
    var id = UUID()
    var name: String
    var link: MeetingLink
}
struct BrowserRoom: Identifiable, Hashable, Codable {
    var id = UUID()
    let link: MeetingLink
}

@MainActor final class Hub: ObservableObject {
    private let store = EKEventStore()
    private let reminders = ReminderScheduler()
    private var subscriptions = Set<AnyCancellable>()
    @Published var events: [AgendaEvent] = []
    @Published var gridEvents: [AgendaEvent] = []
    @Published var reminderStatus = "Reminders off"
    @Published var reminderMinutes = UserDefaults.standard.integer(forKey: "reminderMinutes") { didSet { UserDefaults.standard.set(reminderMinutes, forKey: "reminderMinutes"); refresh() } }
    @Published var showReminderTitles = UserDefaults.standard.bool(forKey: "showReminderTitles") { didSet { UserDefaults.standard.set(showReminderTitles, forKey: "showReminderTitles"); refresh() } }
    @Published var upcoming: [AgendaEvent] = []
    @Published var rooms: [SavedRoom] = []
    @Published var day = Calendar.current.startOfDay(for: Date()) { didSet { refresh() } }
    @Published var now = Date()
    @Published var status = EKEventStore.authorizationStatus(for: .event)
    @Published var error: String?
    private var storage: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("MeetHub", isDirectory: true).appendingPathComponent("rooms.json")
    }
    init() {
        if let data = try? Data(contentsOf: storage) {
            do { rooms = try JSONDecoder().decode([SavedRoom].self, from: data) }
            catch { self.error = "Saved rooms could not be read: \(error.localizedDescription)" }
        }
        NotificationCenter.default.publisher(for: .EKEventStoreChanged, object: store)
            .receive(on: RunLoop.main).sink { [weak self] _ in self?.refresh() }.store(in: &subscriptions)
        Timer.publish(every: 15, on: .main, in: .common).autoconnect()
            .sink { [weak self] date in self?.now = date; self?.refresh() }.store(in: &subscriptions)
        refresh()
    }
    func authorize() async {
        do { _ = try await store.requestFullAccessToEvents(); refresh() }
        catch { self.error = error.localizedDescription }
    }
    func refresh() {
        status = EKEventStore.authorizationStatus(for: .event)
        guard status == .fullAccess else { events = []; gridEvents = []; upcoming = []; syncReminders(); return }
        let cal = Calendar.current
        let start = cal.startOfDay(for: day)
        let end = cal.date(byAdding: .day, value: 1, to: start)!
        let grid = CalendarPlanning.monthGrid(containing: day, calendar: cal)
        let week = CalendarPlanning.week(containing: day, calendar: cal)
        let visibleDates = grid + week
        if let first = visibleDates.min(), let last = visibleDates.max(),
           let gridEnd = cal.date(byAdding: .day, value: 1, to: last) {
            gridEvents = fetch(first, gridEnd)
        } else { gridEvents = fetch(start, end) }
        events = gridEvents.filter { CalendarPlanning.overlaps(day: start, start: $0.start, end: $0.end, calendar: cal) }
        let today = cal.startOfDay(for: Date())
        upcoming = fetch(today, cal.date(byAdding: .day, value: 7, to: today)!)
            .filter { !$0.allDay && $0.link != nil && $0.end > now }
        syncReminders()
    }
    private func syncReminders() {
        reminders.update(events: upcoming, minutes: reminderMinutes, showTitles: showReminderTitles, now: now) { [weak self] status in
            self?.reminderStatus = status
        }
    }
    func enableReminders() async {
        do {
            if try await reminders.authorize() {
                if reminderMinutes == 0 { reminderMinutes = 5 } else { refresh() }
            } else { reminderStatus = "Notifications denied. Enable them in System Settings." }
        } catch { reminderStatus = error.localizedDescription }
    }
    var todayEvents: [AgendaEvent] {
        let cal = Calendar.current
        let start = cal.startOfDay(for: now)
        guard status == .fullAccess, let end = cal.date(byAdding: .day, value: 1, to: start) else { return [] }
        if cal.isDate(day, inSameDayAs: start) { return events }
        return fetch(start, end)
    }
    private func fetch(_ start: Date, _ end: Date) -> [AgendaEvent] {
        store.events(matching: store.predicateForEvents(withStart: start, end: end, calendars: nil))
            .filter { $0.status != .canceled }
            .map { e in
                AgendaEvent(id: "\(e.eventIdentifier ?? e.calendarItemIdentifier)-\(e.startDate.timeIntervalSince1970)",
                            title: e.title ?? "Untitled event", start: e.startDate, end: e.endDate,
                            allDay: e.isAllDay, calendar: e.calendar.title,
                            link: MeetingLink.calendarLink(explicit: e.url, location: e.location, notes: e.notes))
            }.sorted { $0.start < $1.start }
    }
    var next: AgendaEvent? { upcoming.first }
    func countdown(_ event: AgendaEvent) -> String {
        if event.start <= now { return "In progress" }
        let minutes = max(1, Int(ceil(event.start.timeIntervalSince(now) / 60)))
        if minutes < 60 { return "In \(minutes)m" }
        if minutes < 1440 { return "In \(minutes / 60)h \(minutes % 60)m" }
        return event.start.formatted(date: .abbreviated, time: .shortened)
    }
    func save(name: String, link: MeetingLink) {
        rooms.append(SavedRoom(name: name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? link.provider.rawValue : name, link: link))
        persist()
    }
    func remove(_ id: UUID) { rooms.removeAll { $0.id == id }; persist() }
    private func persist() {
        do {
            try FileManager.default.createDirectory(at: storage.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(rooms).write(to: storage, options: .atomic)
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: storage.path)
        } catch { self.error = error.localizedDescription }
    }
    func launch(_ link: MeetingLink) {
        if !NSWorkspace.shared.open(link.url) { error = "Unable to open the meeting link." }
    }
    func launch(_ link: MeetingLink, browser: String) {
        guard let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: browser) else {
            error = "That browser is not installed. Use the default Join button instead."
            return
        }
        NSWorkspace.shared.open([link.url], withApplicationAt: app, configuration: NSWorkspace.OpenConfiguration()) { _, failure in
            if failure != nil { Task { @MainActor in self.error = "Unable to open the selected browser." } }
        }
    }
}

@main @MainActor struct MeetHubApp: App {
    @StateObject private var hub = Hub()
    var body: some Scene {
        WindowGroup("MeetHub", id: "dashboard") {
            Dashboard().environmentObject(hub).frame(minWidth: 780, minHeight: 520)
        }.defaultSize(width: 1000, height: 680)
        MenuBarExtra {
            MenuPanel().environmentObject(hub)
        } label: {
            Label(hub.next.map { hub.countdown($0) } ?? "MeetHub", systemImage: "video.circle")
        }.menuBarExtraStyle(.window)
        WindowGroup("Meeting Browser (Experimental)", for: BrowserRoom.self) { $room in
            if let room { BrowserView(room: room).environmentObject(hub) }
            else { Text("Open a meeting from the dashboard.").padding() }
        }.defaultSize(width: 1100, height: 760)
    }
}

enum Section: String, CaseIterable, Identifiable {
    case overview = "Overview", calendar = "Calendar", saved = "Saved rooms", settings = "Settings"
    var id: Self { self }
    var icon: String {
        switch self { case .overview: return "rectangle.grid.1x2"; case .calendar: return "calendar"; case .saved: return "bookmark"; case .settings: return "gearshape" }
    }
}
struct Dashboard: View {
    @EnvironmentObject private var hub: Hub
    @State private var section: Section = .overview
    @State private var input = ""
    @State private var roomName = ""
    var body: some View {
        NavigationSplitView {
            VStack(alignment: .leading, spacing: 16) {
                Label("MeetHub", systemImage: "video.circle.fill").font(.title2.bold()).foregroundStyle(.indigo).padding(.horizontal, 12)
                ForEach(Section.allCases) { s in
                    Button { section = s } label: {
                        Label(s.rawValue, systemImage: s.icon).frame(maxWidth: .infinity, alignment: .leading).padding(9)
                            .background(section == s ? Color.indigo.opacity(0.15) : .clear, in: RoundedRectangle(cornerRadius: 8))
                    }.buttonStyle(.plain)
                }
                Spacer()
                Text("LOCAL WORKSPACE").font(.caption2.weight(.semibold)).foregroundStyle(.secondary).padding(.horizontal, 12)
            }.padding(12).navigationSplitViewColumnWidth(min: 160, ideal: 190)
        } detail: {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(section.rawValue).font(.largeTitle.bold())
                            Text(Date.now.formatted(date: .complete, time: .omitted)).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button { hub.refresh() } label: { Label("Refresh", systemImage: "arrow.clockwise") }
                    }
                    if let error = hub.error {
                        HStack { Text(error).foregroundStyle(.red); Spacer(); Button("Dismiss") { hub.error = nil } }
                    }
                    switch section {
                    case .overview:
                        if hub.status != .fullAccess { permission }
                        if let event = hub.next { nextCard(event) }
                        quickJoin
                        agenda(title: "Today's agenda", items: hub.todayEvents, dateControl: false)
                    case .calendar:
                        if hub.status != .fullAccess { permission }
                        CalendarWorkspace()
                    case .saved:
                        quickJoin
                        Text("Saved meeting rooms").font(.title2.bold())
                        if hub.rooms.isEmpty { Text("No rooms saved yet. Add a link above.").foregroundStyle(.secondary) }
                        ForEach(hub.rooms) { room in
                            HStack {
                                Image(systemName: room.link.provider.symbol).foregroundStyle(.indigo)
                                VStack(alignment: .leading) { Text(room.name).font(.headline); Text(room.link.provider.rawValue).font(.caption).foregroundStyle(.secondary) }
                                Spacer()
                                JoinButtons(link: room.link)
                                Button(role: .destructive) { hub.remove(room.id) } label: { Image(systemName: "trash") }.help("Delete saved room")
                            }.padding(12).background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 12))
                        }
                    case .settings:
                        permission
                        Text("Meeting reminders").font(.title2.bold())
                        VStack(alignment: .leading, spacing: 10) {
                            Picker("Remind me before meetings", selection: $hub.reminderMinutes) {
                                Text("Off").tag(0)
                                ForEach([1, 5, 10, 15, 30], id: \.self) { value in Text("\(value) minutes").tag(value) }
                            }
                            Toggle("Include meeting titles in notifications", isOn: $hub.showReminderTitles)
                            Button("Allow notifications") { Task { await hub.enableReminders() } }
                            Text(hub.reminderStatus).font(.caption).foregroundStyle(.secondary)
                            Text("Reminders are scheduled for up to 32 linked meetings within the next seven days. Keep MeetHub running to pick up changes. Titles are hidden by default.").font(.caption).foregroundStyle(.secondary)
                        }.padding(16).frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 14))
                        Text("Privacy").font(.title2.bold())
                        Text("Calendar events are read from macOS and never uploaded or modified. Saved links are stored locally and may contain meeting passcodes. The experimental browser uses a temporary browsing session.").foregroundStyle(.secondary)
                        Button("Open Calendar settings") { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars")!) }
                        Text("For work calendars, only connect accounts your employer permits on this Mac.").font(.caption).foregroundStyle(.secondary)
                    }
                }.padding(28)
            }.background(Color(nsColor: .windowBackgroundColor))
        }
    }
    private var permission: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(hub.status == .fullAccess ? "Calendar connected" : "Connect your calendars", systemImage: "calendar.badge.clock").font(.headline)
            Text("MeetHub reads calendars configured in macOS, including iCloud, Google or Exchange accounts that sync with Apple Calendar. It does not edit events.").foregroundStyle(.secondary)
            if hub.status != .fullAccess {
                Button("Allow calendar access") { Task { await hub.authorize() } }.buttonStyle(.borderedProminent)
                if hub.status == .denied || hub.status == .restricted { Text("Check System Settings > Privacy & Security > Calendars.").font(.caption) }
            }
        }.frame(maxWidth: .infinity, alignment: .leading).padding(16).background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 14))
    }
    private func nextCard(_ event: AgendaEvent) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("UP NEXT  /  \(hub.countdown(event).uppercased())").font(.caption.bold()).foregroundStyle(.white.opacity(0.8))
            Text(event.title).font(.title.bold())
            Text("\(event.start.formatted(date: .abbreviated, time: .shortened))  ·  \(event.link?.provider.rawValue ?? event.calendar)").foregroundStyle(.white.opacity(0.8))
            if let link = event.link { JoinButtons(link: link).tint(.white).foregroundStyle(.white) }
        }.frame(maxWidth: .infinity, alignment: .leading).padding(24)
            .background(LinearGradient(colors: [.indigo, .purple.opacity(0.8)], startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 18)).foregroundStyle(.white)
    }
    private var quickJoin: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Quick join").font(.title2.bold())
            HStack {
                TextField("Paste an HTTPS meeting link", text: $input).textFieldStyle(.roundedBorder)
                Button("Paste") { input = NSPasteboard.general.string(forType: .string) ?? "" }
            }
            let link = MeetingLink(text: input)
            if let link { Label(link.provider.rawValue + " · " + (link.url.host ?? ""), systemImage: link.provider.symbol).font(.caption).foregroundStyle(.secondary) }
            HStack {
                if let link { JoinButtons(link: link) } else { Button("Join") {}.disabled(true) }
                Spacer()
                TextField("Room name (optional)", text: $roomName).textFieldStyle(.roundedBorder).frame(maxWidth: 190)
                Button("Save room") { if let link { hub.save(name: roomName, link: link); roomName = ""; input = "" } }.disabled(link == nil)
            }
        }.padding(16).background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 14))
    }
    private func agenda(title: String, items: [AgendaEvent], dateControl: Bool) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(title).font(.title2.bold()); Spacer()
                if dateControl {
                    Button { hub.day = Calendar.current.date(byAdding: .day, value: -1, to: hub.day)! } label: { Image(systemName: "chevron.left") }
                    DatePicker("Date", selection: $hub.day, displayedComponents: .date).labelsHidden()
                    Button { hub.day = Calendar.current.date(byAdding: .day, value: 1, to: hub.day)! } label: { Image(systemName: "chevron.right") }
                    Button("Today") { hub.day = Calendar.current.startOfDay(for: Date()) }
                }
            }
            if items.isEmpty { Text(hub.status == .fullAccess ? "No events on this day." : "Connect Calendar to see your events.").foregroundStyle(.secondary).padding(.vertical, 12) }
            ForEach(items) { e in
                HStack(spacing: 12) {
                    RoundedRectangle(cornerRadius: 3).fill(e.link == nil ? Color.gray : Color.indigo).frame(width: 4, height: 40)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(e.allDay ? "All day" : e.start.formatted(date: .omitted, time: .shortened)).font(.subheadline.monospacedDigit())
                        if !e.allDay { Text(e.end.formatted(date: .omitted, time: .shortened)).font(.caption).foregroundStyle(.secondary) }
                    }.frame(width: 80, alignment: .leading)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(e.title).font(.headline)
                        Text([e.calendar, e.link?.provider.rawValue].compactMap { $0 }.joined(separator: " · ")).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if let link = e.link { JoinButtons(link: link) }
                }.padding(12).background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 12))
            }
        }
    }
}
struct JoinButtons: View {
    @EnvironmentObject private var hub: Hub
    @Environment(\.openWindow) private var openWindow
    let link: MeetingLink
    var body: some View {
        HStack(spacing: 6) {
            Button { hub.launch(link) } label: { Label(link.provider == .other ? "Open link" : "Join", systemImage: "arrow.up.right.square") }.buttonStyle(.bordered)
            Menu {
                Button("Open in Chrome") { hub.launch(link, browser: "com.google.Chrome") }
                Button("Open in Safari") { hub.launch(link, browser: "com.apple.Safari") }
                Button("Open in Edge") { hub.launch(link, browser: "com.microsoft.edgemac") }
                Divider()
                Button("Try in-app browser (experimental)") { openWindow(value: BrowserRoom(link: link)); NSApp.activate(ignoringOtherApps: true) }
            } label: { Image(systemName: "macwindow") }.help("Choose how to join")
            Button { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(link.url.absoluteString, forType: .string) } label: { Image(systemName: "doc.on.doc") }.help("Copy meeting link")
        }.controlSize(.small)
    }
}
struct MenuPanel: View {
    @EnvironmentObject private var hub: Hub
    @Environment(\.openWindow) private var openWindow
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("MeetHub").font(.title2.bold())
            if let next = hub.next, let link = next.link {
                Text(hub.countdown(next)).font(.caption.bold()).foregroundStyle(.indigo)
                Text(next.title).font(.headline)
                JoinButtons(link: link)
            } else { Text("No upcoming meeting links").foregroundStyle(.secondary) }
            Divider()
            Button("Open dashboard") { openWindow(id: "dashboard"); NSApp.activate(ignoringOtherApps: true) }
            Button("Refresh calendar") { hub.refresh() }
            Button("Quit MeetHub") { NSApp.terminate(nil) }
        }.padding(16).frame(width: 290)
    }
}
struct BrowserView: View {
    @EnvironmentObject private var hub: Hub
    let room: BrowserRoom
    @State private var loadError: String?
    @State private var reloadID = UUID()
    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Label("Experimental browser", systemImage: "exclamationmark.triangle").foregroundStyle(.secondary)
                Spacer()
                Text(room.link.url.host ?? "").font(.caption).foregroundStyle(.secondary)
                Button("Reload") { loadError = nil; reloadID = UUID() }
                Menu("Open externally") {
                    Button("Default browser or app") { hub.launch(room.link) }
                    Button("Chrome") { hub.launch(room.link, browser: "com.google.Chrome") }
                    Button("Safari") { hub.launch(room.link, browser: "com.apple.Safari") }
                    Button("Edge") { hub.launch(room.link, browser: "com.microsoft.edgemac") }
                }
            }.padding(12)
            Divider()
            Text("Some providers block embedded sign-in or calls. For a reliable meeting, open in a supported browser or native app.")
                .font(.caption).foregroundStyle(.secondary).padding(8)
            if let loadError {
                Text(loadError).font(.caption).foregroundStyle(.red).padding(8)
            }
            MeetingWebView(url: room.link.url, onError: { loadError = $0 }).id(reloadID)
        }.frame(minWidth: 650, minHeight: 400)
    }
}
struct MeetingWebView: NSViewRepresentable {
    let url: URL
    let onError: (String) -> Void
    func makeCoordinator() -> Coordinator { Coordinator(onError: onError) }
    func makeNSView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        let view = WKWebView(frame: .zero, configuration: config)
        view.uiDelegate = context.coordinator
        view.navigationDelegate = context.coordinator
        view.load(URLRequest(url: url))
        return view
    }
    func updateNSView(_ view: WKWebView, context: Context) {}
    final class Coordinator: NSObject, WKUIDelegate, WKNavigationDelegate {
        let onError: (String) -> Void
        init(onError: @escaping (String) -> Void) { self.onError = onError }
        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { report(error) }
        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { report(error) }
        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { onError("Browser process stopped. Reload or open externally.") }
        private func report(_ error: Error) {
            let code = (error as NSError).code
            if code != NSURLErrorCancelled { onError("Page could not load (error \(code)). Try opening externally.") }
        }
        func webView(_ webView: WKWebView, requestMediaCapturePermissionFor origin: WKSecurityOrigin, initiatedByFrame frame: WKFrameInfo, type: WKMediaCaptureType, decisionHandler: @escaping (WKPermissionDecision) -> Void) {
            decisionHandler(.prompt)
        }
        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            let scheme = navigationAction.request.url?.scheme?.lowercased()
            let allowed = scheme == "https" || scheme == "about"
            if !allowed { onError("This page tried to open an external application or unsupported link. Use Open externally.") }
            decisionHandler(allowed ? .allow : .cancel)
        }
        func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
            if navigationAction.targetFrame == nil, navigationAction.request.url?.scheme == "https" { webView.load(navigationAction.request) }
            return nil
        }
    }
}
#else
@main struct UnsupportedPlatform {
    static func main() { print("MeetHub requires macOS 14 or newer.") }
}
#endif
