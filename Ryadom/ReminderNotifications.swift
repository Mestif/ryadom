import UIKit
import UserNotifications
import Observation

struct JournalReminder {
    static let fingerprintKey = "ryadom.reminder"
    /// The time of a repeating reminder the notification is about: its «Выполнено» marks that time, even after the
    /// series has moved on.
    static let occurrenceKey = "ryadom.occurrence"
    static let recurringPrefix = "ryadom.recurring."

    let id: String
    let date: Date
    let title: String
    let body: String
    /// A family reminder: «Выполнено» and «Отложить» in the notification, stacked by event, time-sensitive.
    var event: UUID? = nil
    var occurrence: Date? = nil

    /// What a scheduled notification must match to stay: a family reminder's mark «E» brings older ones without the
    /// buttons up to date.
    var fingerprint: String {
        "\(date.timeIntervalSince1970)|\(AmountPrivacy.outside(title))|\(AmountPrivacy.outside(body))\(event == nil ? "" : "|E")"
    }

    func schedule(using center: UNUserNotificationCenter) async throws -> Bool {
        let delay = date.timeIntervalSinceNow
        guard delay > 1 else { return false }
        let content = UNMutableNotificationContent()
        content.title = AmountPrivacy.outside(title)
        content.body = AmountPrivacy.outside(body)
        content.sound = .default
        content.userInfo = [Self.fingerprintKey: fingerprint]
        if let occurrence { content.userInfo[Self.occurrenceKey] = occurrence.timeIntervalSince1970 }
        if let event {
            content.categoryIdentifier = ReminderActions.category
            // The first notification and its repeats stack as one in Notification Center.
            content.threadIdentifier = event.uuidString
            // Breaks through a Focus only with the Time Sensitive entitlement; without it iOS treats it as active.
            content.interruptionLevel = .timeSensitive
        }
        let request = UNNotificationRequest(identifier: id, content: content,
                                            trigger: UNTimeIntervalNotificationTrigger(timeInterval: delay, repeats: false))
        try await center.add(request)
        return true
    }
}

/// «Отмечать выполнение», chosen on each phone in «Настройки → Уведомления», off by default: a reminder is there to
/// look and remember, and simply passes. On: one not marked «Выполнено» stays in «Просрочено» and first on «Сегодня».
enum ReminderTracking {
    static let enabledKey = "ryadom.reminderTracking"
}

/// «Повторять, пока не выполнено»: chosen on each phone in «Настройки → Уведомления». Off unless chosen there
/// (owner, 14.12): one notification per reminder; a phone that never touched the switch has no key and gets none.
enum ReminderRepeat {
    static let enabledKey = "ryadom.reminderRepeat"
    static let minutesKey = "ryadom.reminderRepeatMinutes"
    static let choices = [5, 15, 30, 60]
    /// At most this many repeats after the first notification.
    static let limit = 12
    static let snoozeMinutes = 15
    private static let snoozesKey = "ryadom.reminderSnoozes"

    struct Settings: Equatable {
        var enabled = false
        var minutes = 15
    }

    static func settings(_ defaults: UserDefaults = .standard) -> Settings {
        let minutes = defaults.integer(forKey: minutesKey)
        return Settings(enabled: defaults.object(forKey: enabledKey) as? Bool ?? false,
                        minutes: choices.contains(minutes) ? minutes : 15)
    }

    /// «Отложить на 15 мин» on this phone, by event.
    static func snoozes(_ defaults: UserDefaults = .standard) -> [UUID: Date] {
        let saved = defaults.dictionary(forKey: snoozesKey) as? [String: Double] ?? [:]
        return Dictionary(uniqueKeysWithValues: saved.compactMap { key, value in
            UUID(uuidString: key).map { ($0, Date(timeIntervalSinceReferenceDate: value)) }
        })
    }

    static func snooze(_ id: UUID, until date: Date, defaults: UserDefaults = .standard) {
        var saved = defaults.dictionary(forKey: snoozesKey) as? [String: Double] ?? [:]
        saved[id.uuidString] = date.timeIntervalSinceReferenceDate
        defaults.set(saved, forKey: snoozesKey)
    }

    /// Drops snoozes of finished or deleted events and those already past.
    static func forgetSnoozes(except active: Set<UUID>, now: Date, defaults: UserDefaults = .standard) {
        let kept = snoozes(defaults).filter { active.contains($0.key) && $0.value > now }
        defaults.set(Dictionary(uniqueKeysWithValues: kept.map { ($0.key.uuidString, $0.value.timeIntervalSinceReferenceDate) }),
                     forKey: snoozesKey)
    }

    /// The notification request ids of one event: the reminder itself, «<id>#1»… for repeats, «<id>#snooze».
    static func eventID(ofRequest identifier: String) -> UUID? {
        UUID(uuidString: String(identifier.split(separator: "#", maxSplits: 1).first ?? ""))
    }

    /// Every notification of a reminder that is not done: the chosen one, then a repeat every `minutes` until it is
    /// marked done — at most `limit` repeats, and not past the end of the reminder's day (one hour at least for a
    /// reminder late in the evening). «Отложить» moves the next one to the snooze time and the repeats after it.
    /// Only times still ahead of `now` are returned.
    static func plan(for event: FamilyEvent, now: Date, settings: Settings, snoozedUntil: Date?,
                     calendar: Calendar = .current) -> [JournalReminder] {
        guard let first = event.notification else { return [] }
        let base = first
        var plan: [JournalReminder] = []
        let snooze = snoozedUntil.flatMap { $0 > now && $0 > base.date ? $0 : nil }
        if base.date > now { plan.append(base) }
        if let snooze {
            plan.append(JournalReminder(id: "\(base.id)#snooze", date: snooze, title: base.title, body: base.body, event: event.id))
        }
        guard settings.enabled else { return plan.filter { $0.date.timeIntervalSince(now) > 1 } }
        let step = TimeInterval(settings.minutes * 60)
        let dayEnd = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: base.date)) ?? base.date
        let end = min(base.date.addingTimeInterval(step * Double(limit)), max(dayEnd, base.date.addingTimeInterval(3_600)))
        let start = snooze ?? base.date
        var index = 1
        var time = start.addingTimeInterval(step)
        while time <= end, index <= limit {
            plan.append(JournalReminder(id: "\(base.id)#\(index)", date: time, title: base.title, body: base.body, event: event.id))
            index += 1
            time = time.addingTimeInterval(step)
        }
        return plan.filter { $0.date.timeIntervalSince(now) > 1 }
    }
}

/// The buttons of a reminder notification.
enum ReminderActions {
    static let category = "ryadom.event"
    static let done = "ryadom.event.done"
    static let snooze = "ryadom.event.snooze"

    static func register(on center: UNUserNotificationCenter = .current()) {
        let done = UNNotificationAction(identifier: done, title: String(localized: "Выполнено"),
                                        options: [], icon: UNNotificationActionIcon(systemImageName: "checkmark"))
        let snooze = UNNotificationAction(identifier: snooze, title: String(localized: "Отложить на 15 мин"),
                                          options: [], icon: UNNotificationActionIcon(systemImageName: "clock"))
        center.setNotificationCategories([UNNotificationCategory(identifier: category, actions: [done, snooze],
                                                                 intentIdentifiers: [], options: [])])
    }
}

@MainActor @Observable
final class ReminderOpenRequest {
    static let shared = ReminderOpenRequest()
    var eventID: UUID?
}

final class ReminderNotificationDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        ReminderActions.register()
        return true
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        #if DEBUG
        TouchLog.append(["kind": "push", "t": Date().timeIntervalSince1970])
        #endif
        return [.banner, .list, .sound]
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        guard let requested = ReminderRepeat.eventID(ofRequest: response.notification.request.identifier) else { return }
        // A repeating one: the time the notification was about, which may have moved to «Прошедшие» by now.
        let occurrence = (response.notification.request.content.userInfo[JournalReminder.occurrenceKey] as? Double)
            .map(Date.init(timeIntervalSince1970:))
        let id = await MainActor.run {
            let store = FamilyStore.shared
            if occurrence != nil { store.rollEventSeries() }
            return store.eventID(requested, at: occurrence)
        }
        switch response.actionIdentifier {
        case UNNotificationDefaultActionIdentifier:
            // The reminder's card, as from «Сегодня»; it is edited in «Напоминания».
            await MainActor.run { ReminderOpenRequest.shared.eventID = id }
        case ReminderActions.done:
            await Self.completeInBackground(id)
        case ReminderActions.snooze:
            await MainActor.run {
                ReminderRepeat.snooze(id, until: .now.addingTimeInterval(TimeInterval(ReminderRepeat.snoozeMinutes * 60)))
            }
            await FamilyStore.shared.removeDeliveredNotifications(of: id)
            await FamilyStore.shared.reconcileReminders()
        default:
            break
        }
    }

    /// «Выполнено» from the notification, without opening the app: the journal is saved on the phone at once and
    /// sent to the family folder while iOS lets the app run (about 20 seconds here). If the folder is slow, the
    /// next exchange sends it.
    @MainActor private static func completeInBackground(_ id: UUID) async {
        let application = UIApplication.shared
        var task = UIBackgroundTaskIdentifier.invalid
        task = application.beginBackgroundTask(withName: "ryadom.reminder.done") {
            application.endBackgroundTask(task)
            task = .invalid
        }
        defer { if task != .invalid { application.endBackgroundTask(task) } }
        let store = FamilyStore.shared
        store.completeEvent(id)
        _ = store.flush()
        await store.reconcileReminders()
        let sync = FamilySyncCoordinator.shared
        guard sync.connection != nil else { return }
        let exchange = Task { await sync.synchronize(store) }
        let deadline = Task {
            try? await Task.sleep(for: .seconds(20))
            exchange.cancel()
        }
        _ = await exchange.value
        deadline.cancel()
        _ = store.flush()
    }
}
