#if os(macOS)
import Foundation
import UserNotifications
import MeetHubCore

final class ReminderDelegate: NSObject, UNUserNotificationCenterDelegate {
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .list, .sound])
    }
}

@MainActor final class ReminderScheduler {
    private let center = UNUserNotificationCenter.current()
    private let delegate = ReminderDelegate()
    private let prefix = "meethub.reminder."
    private var task: Task<Void, Never>?
    init() { center.delegate = delegate }

    func authorize() async throws -> Bool {
        try await center.requestAuthorization(options: [.alert, .sound])
    }

    func update(events: [AgendaEvent], minutes: Int, showTitles: Bool, now: Date,
                onStatus: @escaping (String) -> Void) {
        task?.cancel()
        task = Task {
            let settings = await center.notificationSettings()
            guard !Task.isCancelled else { return }
            let pending = await center.pendingNotificationRequests()
            guard !Task.isCancelled else { return }
            let owned = pending.filter { $0.identifier.hasPrefix(prefix) }
            guard minutes > 0, settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else {
                center.removePendingNotificationRequests(withIdentifiers: owned.map(\.identifier))
                onStatus(minutes == 0 ? "Reminders off" : "Notifications not authorized. Enable them in System Settings.")
                return
            }
            var desired: [String: UNNotificationRequest] = [:]
            var utc = Calendar(identifier: .gregorian)
            utc.timeZone = TimeZone(secondsFromGMT: 0)!
            for event in events where !event.allDay && event.link != nil {
                guard let fire = CalendarPlanning.reminderDate(start: event.start, now: now, minutes: minutes) else { continue }
                let id = prefix + event.id
                let content = UNMutableNotificationContent()
                content.title = "Upcoming meeting"
                content.body = showTitles ? "\(event.title) starts in \(minutes) minutes." : "A meeting starts in \(minutes) minutes. Open MeetHub to join."
                content.sound = .default
                content.userInfo = ["fire": fire.timeIntervalSince1970]
                var components = utc.dateComponents([.year, .month, .day, .hour, .minute, .second], from: fire)
                components.timeZone = utc.timeZone
                desired[id] = UNNotificationRequest(identifier: id, content: content,
                    trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: false))
                if desired.count >= 32 { break }
            }
            guard !Task.isCancelled else { return }
            let stale = owned.filter { desired[$0.identifier] == nil }.map(\.identifier)
            center.removePendingNotificationRequests(withIdentifiers: stale)
            let old = Dictionary(owned.map { ($0.identifier, $0) }, uniquingKeysWith: { first, _ in first })
            do {
                for (id, request) in desired {
                    guard !Task.isCancelled else { return }
                    if let existing = old[id],
                       existing.content.body == request.content.body,
                       existing.content.userInfo["fire"] as? Double == request.content.userInfo["fire"] as? Double { continue }
                    try await center.add(request)
                }
                guard !Task.isCancelled else { return }
                onStatus("\(desired.count) upcoming reminders scheduled")
            } catch {
                guard !Task.isCancelled else { return }
                onStatus("Unable to schedule reminders: \(error.localizedDescription)")
            }
        }
    }
}
#endif
