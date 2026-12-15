#if os(macOS)
import SwiftUI
import Foundation
import AppKit
import MeetHubCore

@MainActor final class MeetingLog: ObservableObject {
    @Published private(set) var records: [MeetingRecord] = []
    @Published private(set) var error: String?
    private var readable = true
    private let storage = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("MeetHub", isDirectory: true).appendingPathComponent("history.json")

    init() {
        guard FileManager.default.fileExists(atPath: storage.path) else { return }
        do { records = try JSONDecoder().decode([MeetingRecord].self, from: Data(contentsOf: storage)) }
        catch { readable = false; self.error = "History could not be read. The existing file has been preserved." }
    }
    @discardableResult
    func record(title: String, provider: Provider, mode: JoinMode) -> UUID? {
        guard readable else { return nil }
        let record = MeetingRecord(title: title, provider: provider, mode: mode)
        records.insert(record, at: 0)
        persist()
        return record.id
    }
    func saveNotes(id: UUID, notes: String) {
        guard let index = records.firstIndex(where: { $0.id == id }), readable else { return }
        records[index].notes = notes
        persist()
    }
    func remove(_ id: UUID) {
        guard readable else { return }
        records.removeAll { $0.id == id }
        persist()
    }
    func clear() {
        do {
            if FileManager.default.fileExists(atPath: storage.path) { try FileManager.default.removeItem(at: storage) }
            records = []
            readable = true
            error = nil
        } catch { self.error = "Could not delete history: \(error.localizedDescription)" }
    }
    private func persist() {
        do {
            try FileManager.default.createDirectory(at: storage.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(records).write(to: storage, options: .atomic)
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: storage.path)
            error = nil
        } catch { self.error = "Could not save history: \(error.localizedDescription)" }
    }
}

struct JoinPreferencesView: View {
    @EnvironmentObject private var hub: Hub
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Meeting launch preferences").font(.title2.bold())
            Label(hub.chromiumAvailable ? "Integrated Chromium available (experimental)" : "Integrated Chromium unavailable", systemImage: "globe")
            Text("Choose Join inside MeetHub from the join menu, or set it as a provider preference. One meeting at a time in the dashboard. Provider sign-in and screen sharing may be restricted. External browsers remain the default for this preview.").font(.caption).foregroundStyle(.secondary)
            Text("Automatic uses a dedicated Chrome or Edge window for Google Meet and Teams if installed, and your default app for other providers. Explicit browser selections never fall back to your default browser. Dedicated windows use your existing browser profile and normal browser security.").font(.caption).foregroundStyle(.secondary)
            HStack {
                Label(hub.browserAvailable(.chrome) ? "Chrome detected" : "Chrome not detected", systemImage: hub.browserAvailable(.chrome) ? "checkmark.circle" : "exclamationmark.circle")
                Label(hub.browserAvailable(.edge) ? "Edge detected" : "Edge not detected", systemImage: hub.browserAvailable(.edge) ? "checkmark.circle" : "exclamationmark.circle")
            }.font(.caption).foregroundStyle(.secondary)
            ForEach(Provider.allCases, id: \.self) { provider in
                Picker(provider.rawValue, selection: Binding(get: { hub.preference(for: provider) }, set: { hub.setPreference($0, for: provider) })) {
                    ForEach(JoinMode.allCases, id: \.self) { Text($0.label).tag($0) }
                }
            }
            Toggle("Save meeting launch history and enable notes", isOn: $hub.historyEnabled)
            Text("Off by default. History stores titles, timestamps, launch modes and notes locally, not URLs. Turning it off stops new entries; delete existing records in History. Launches do not prove attendance or meeting duration.").font(.caption).foregroundStyle(.secondary)
            Text("Shortcut: Command–Shift–M joins your next meeting when MeetHub is active.").font(.caption).foregroundStyle(.secondary)
        }.padding(16).frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 14))
    }
}

struct MeetingHistoryView: View {
    @ObservedObject var log: MeetingLog
    @State private var search = ""
    @State private var editing: MeetingRecord?
    @State private var confirmingClear = false
    private var filtered: [MeetingRecord] {
        if search.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return log.records }
        return log.records.filter { [$0.title, $0.provider.rawValue, $0.notes].contains { $0.localizedCaseInsensitiveContains(search) } }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Recently launched").font(.title2.bold())
            Text("Enable history in Settings. Entries reflect launch requests, not whether a meeting was successfully joined.").font(.caption).foregroundStyle(.secondary)
            if let error = log.error { Text(error).foregroundStyle(.red) }
            HStack {
                TextField("Search titles, providers or notes", text: $search).textFieldStyle(.roundedBorder)
                Button("Clear history", role: .destructive) { confirmingClear = true }
            }
            if filtered.isEmpty { Text("No matching meeting history.").foregroundStyle(.secondary).padding(.vertical, 12) }
            ForEach(filtered) { record in
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: record.provider.symbol).foregroundStyle(.indigo)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(record.title).font(.headline)
                        Text("\(record.provider.rawValue) · \(record.launchedAt.formatted(date: .abbreviated, time: .shortened))").font(.caption).foregroundStyle(.secondary)
                        Text(record.mode.label).font(.caption).foregroundStyle(.secondary)
                        if !record.notes.isEmpty { Text(record.notes).lineLimit(2).font(.subheadline) }
                    }
                    Spacer()
                    Button(record.notes.isEmpty ? "Add notes" : "Edit notes") { editing = record }
                    Button(role: .destructive) { log.remove(record.id) } label: { Image(systemName: "trash") }
                        .help("Delete this entry")
                }.padding(12).background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 12))
            }
        }
        .sheet(item: $editing) { record in MeetingNoteEditor(log: log, record: record) }
        .confirmationDialog("Delete all meeting history and notes?", isPresented: $confirmingClear) {
            Button("Delete all history", role: .destructive) { log.clear() }
            Button("Cancel", role: .cancel) {}
        }
    }
}

struct MeetingNoteEditor: View {
    @ObservedObject var log: MeetingLog
    let record: MeetingRecord
    @State private var draft: String
    @Environment(\.dismiss) private var dismiss
    init(log: MeetingLog, record: MeetingRecord) {
        self.log = log
        self.record = record
        _draft = State(initialValue: record.notes)
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(record.title).font(.title2.bold())
            Text("Meeting notes and action items").foregroundStyle(.secondary)
            TextEditor(text: $draft).font(.body).frame(minHeight: 210).border(Color.secondary.opacity(0.3))
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save notes") { log.saveNotes(id: record.id, notes: draft); if log.error == nil { dismiss() } }
                    .keyboardShortcut(.defaultAction)
            }
            if let error = log.error { Text(error).font(.caption).foregroundStyle(.red) }
        }.padding(22).frame(width: 520)
    }
}
#endif
