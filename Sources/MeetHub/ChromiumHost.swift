#if os(macOS)
import AppKit
import SwiftUI
import Foundation
import Combine
import Darwin
import MeetHubCore

struct EmbeddedMeeting: Identifiable {
    let id = UUID()
    let link: MeetingLink
    let title: String
}

@MainActor enum EmbeddedCEF {
    typealias NoArg = @convention(c) () -> Int32
    typealias Start = @convention(c) (UnsafePointer<CChar>) -> Int32
    typealias Open = @convention(c) (UnsafeMutableRawPointer, UnsafePointer<CChar>) -> Int32
    private static var library: UnsafeMutableRawPointer?
    private static var startFn: Start?
    private static var readyFn: NoArg?
    private static var stateFn: NoArg?
    private static var openFn: Open?
    private static var closeFn: NoArg?
    private static var shutdownFn: NoArg?
    private(set) static var available = false
    static func prepare() {
        guard ProcessInfo.processInfo.environment["MEETHUB_DISABLE_EMBEDDED"] != "1" else { return }
        let path = Bundle.main.bundleURL.appendingPathComponent("Contents/Frameworks/libMeetHubCEF.dylib").path
        guard let handle = dlopen(path, RTLD_NOW | RTLD_LOCAL) else { return }
        library = handle
        func symbol<T>(_ name: String, as type: T.Type) -> T? {
            guard let address = dlsym(handle, name) else { return nil }
            return unsafeBitCast(address, to: type)
        }
        let prepare = symbol("mh_cef_prepare", as: NoArg.self)
        startFn = symbol("mh_cef_start", as: Start.self)
        readyFn = symbol("mh_cef_ready", as: NoArg.self)
        stateFn = symbol("mh_cef_state", as: NoArg.self)
        openFn = symbol("mh_cef_open", as: Open.self)
        closeFn = symbol("mh_cef_close", as: NoArg.self)
        shutdownFn = symbol("mh_cef_shutdown", as: NoArg.self)
        guard startFn != nil, readyFn != nil, stateFn != nil, openFn != nil, closeFn != nil, shutdownFn != nil else { return }
        available = prepare?() == 1
    }
    static var ready: Int32 { readyFn?() ?? -1 }
    static var state: Int32 { stateFn?() ?? -1 }
    static func initialize(profile: URL? = nil) -> Bool {
        guard available, let startFn else { return false }
        let path = profile ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("MeetHub/EmbeddedChromiumProfile", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: path, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: path.path)
        } catch { return false }
        return path.path.withCString { startFn($0) } == 1
    }
    static func open(_ url: String, in view: NSView) -> Bool {
        guard let openFn else { return false }
        return url.withCString { openFn(Unmanaged.passUnretained(view).toOpaque(), $0) } == 1
    }
    static func close() { _ = closeFn?() }
    static func smokeTest() -> Int32 {
        guard available else { print("CEF bridge unavailable"); return 1 }
        let profile = FileManager.default.temporaryDirectory.appendingPathComponent("meethub-smoke-\(UUID())", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: profile) }
        NSApp.setActivationPolicy(.regular)
        NSApp.finishLaunching()
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 640, height: 480),
                              styleMask: [.titled, .closable], backing: .buffered, defer: false)
        let surface = NSView(frame: NSRect(x: 0, y: 0, width: 640, height: 480))
        window.contentView = surface
        window.orderFront(nil)
        guard initialize(profile: profile) else { print("CEF initialization failed"); return 2 }
        func pump(until condition: () -> Bool, seconds: Double) -> Bool {
            let deadline = Date().addingTimeInterval(seconds)
            while Date() < deadline {
                if condition() { return true }
                RunLoop.current.run(until: Date().addingTimeInterval(0.025))
            }
            return condition()
        }
        guard pump(until: { ready == 1 }, seconds: 30) else { print("CEF context not ready"); return 3 }
        guard open("about:blank", in: surface) else { print("CEF child view creation failed"); return 4 }
        guard pump(until: { state == 3 }, seconds: 30), !surface.subviews.isEmpty else { print("CEF child view did not load"); return 5 }
        close()
        guard pump(until: { state == 0 }, seconds: 15) else { print("CEF browser did not close"); return 6 }
        guard shutdownFn?() == 1 else { print("CEF shutdown failed"); return 7 }
        print("CEF embedded child view: loaded, closed and shut down")
        return 0
    }
}
@MainActor final class BrowserSurface: NSView {
    var meeting: EmbeddedMeeting?
    var ending = false
    var attempted = false
    var failed = false
    override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); attempt() }
    override func layout() { super.layout(); attempt() }
    func attempt() {
        guard !attempted, !ending, let meeting, window != nil, bounds.width > 10, bounds.height > 10 else { return }
        if EmbeddedCEF.ready < 0 { failed = true; attempted = true; return }
        guard EmbeddedCEF.ready == 1 else { return }
        attempted = true
        failed = !EmbeddedCEF.open(meeting.link.url.absoluteString, in: self)
    }
}
struct EmbeddedBrowserView: NSViewRepresentable {
    let meeting: EmbeddedMeeting
    let visible: Bool
    let ending: Bool
    let pulse: Int
    @Binding var failure: Bool
    func makeNSView(context: Context) -> BrowserSurface {
        let surface = BrowserSurface()
        surface.meeting = meeting
        surface.autoresizingMask = [.width, .height]
        surface.wantsLayer = true
        surface.layer?.backgroundColor = NSColor.windowBackgroundColor.cgColor
        return surface
    }
    func updateNSView(_ surface: BrowserSurface, context: Context) {
        surface.isHidden = !visible
        surface.ending = ending
        if visible { surface.attempt() }
        if surface.failed && !failure { DispatchQueue.main.async { failure = true } }
    }
    static func dismantleNSView(_ surface: BrowserSurface, coordinator: ()) {
        surface.ending = true
        EmbeddedCEF.close()
    }
}
struct EmbeddedMeetingPane: View {
    @EnvironmentObject private var hub: Hub
    let meeting: EmbeddedMeeting
    let visible: Bool
    @State private var pulse = 0
    @State private var state: Int32 = 0
    @State private var failure = false
    @State private var initialized = false
    @State private var logged = false
    @State private var showNotes = true
    @State private var confirmEnd = false
    @State private var saveMessage = ""
    private let timer = Timer.publish(every: 0.2, on: .main, in: .common).autoconnect()
    private var status: String {
        if hub.embeddedEnding { return "Closing browser…" }
        if failure || state < 0 { return "Browser failed to start or load. Try an external browser." }
        if state == 3 { return "Browser loaded · attendance is not tracked" }
        return "Starting integrated Chromium…"
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text(meeting.title).font(.title2.bold()).lineLimit(1)
                    Text("\(meeting.link.provider.rawValue) · \(status)").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Button(showNotes ? "Hide notes" : "Show notes") { showNotes.toggle() }
                Menu("Open externally") {
                    Button("Default browser or app") { hub.launch(meeting.link, title: meeting.title, mode: .system) }
                    Button("Chrome") { hub.launch(meeting.link, title: meeting.title, mode: .chrome) }
                    Button("Edge") { hub.launch(meeting.link, title: meeting.title, mode: .edge) }
                    Button("Safari") { hub.launch(meeting.link, title: meeting.title, mode: .safari) }
                }
                Button("End meeting", role: .destructive) { confirmEnd = true }.disabled(hub.embeddedEnding)
            }
            if let error = hub.error {
                HStack { Text(error).font(.caption).foregroundStyle(.red); Spacer(); Button("Dismiss") { hub.error = nil } }
            }
            Text("Experimental browser. Use the meeting page’s controls. Provider sign-in and screen sharing may not work.").font(.caption).foregroundStyle(.secondary)
            ZStack {
                EmbeddedBrowserView(meeting: meeting, visible: visible && !failure && state >= 0, ending: hub.embeddedEnding, pulse: pulse, failure: $failure)
                if failure || state < 0 {
                    VStack(spacing: 8) {
                        Image(systemName: "exclamationmark.triangle").font(.largeTitle)
                        Text("Embedded browser unavailable").font(.headline)
                        Text("Use an external browser or end the meeting and try again.").font(.caption)
                    }.padding().frame(maxWidth: .infinity, maxHeight: .infinity).background(Color(nsColor: .windowBackgroundColor))
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
                .frame(minHeight: 220).border(Color.secondary.opacity(0.25))
            if showNotes {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Meeting notes & action items").font(.headline)
                        Spacer()
                        Text(saveMessage).font(.caption).foregroundStyle(.secondary)
                        Button("Save to history") {
                            hub.saveEmbeddedNotes()
                            saveMessage = hub.meetingLog.error ?? "Saved locally"
                        }
                    }
                    TextEditor(text: $hub.embeddedNotes).frame(minHeight: 70, maxHeight: 110)
                        .border(Color.secondary.opacity(0.2))
                    Text("Notes are kept in memory until saved. Saving explicitly creates a local history entry if needed.").font(.caption2).foregroundStyle(.secondary)
                }
            }
        }.padding(16).background(Color(nsColor: .windowBackgroundColor))
        .onAppear {
            if !initialized { initialized = true; failure = !EmbeddedCEF.initialize() }
        }
        .onReceive(timer) { _ in
            pulse &+= 1
            state = EmbeddedCEF.state
            if state == 3 && !logged { logged = true; hub.embeddedOpened() }
            if hub.embeddedEnding && (state == 0 || state == -1) { hub.embeddedClosed() }
        }
        .confirmationDialog("End this embedded meeting?", isPresented: $confirmEnd) {
            Button("End meeting", role: .destructive) { hub.endEmbedded() }
            Button("Cancel", role: .cancel) {}
        } message: { Text("This closes the call. Save any notes first.") }
    }
}
#endif
