import AppIntents
import Foundation

/// The widget «Напоминания» (audit 3, item 7): what the app publishes for it in the shared folder, and which lines it
/// shows at a moment. The widget has no journal: the app writes the reminders not done — the time of each, and the
/// next times of a repeating one, so the widget moves on by itself while the app is closed.
struct RemindersWidgetSnapshot: Codable, Equatable {
    struct Reminder: Codable, Equatable, Identifiable, Hashable {
        /// The journal record: a plain reminder or a series.
        let event: UUID
        let title: String
        let date: Date
        var allDay = false
        var repeats = false

        var id: String { "\(event.uuidString)|\(Int(date.timeIntervalSince1970.rounded()))" }

        /// Past at the end of the day for an all-day one, at its time for the others.
        func endsAt(calendar: Calendar = .current) -> Date {
            guard allDay else { return date }
            return calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: date)) ?? date
        }

        func hasPassed(at now: Date, calendar: Calendar = .current) -> Bool { endsAt(calendar: calendar) <= now }
    }

    struct Row: Equatable, Identifiable {
        let reminder: Reminder
        let overdue: Bool
        var id: String { reminder.id }
    }

    static let kind = "RyadomReminders"
    private static let fileName = "reminders-widget.json"
    /// Small and medium.
    static let smallRows = 2
    static let mediumRows = 4

    /// Not done, in time order; a series with its next times too.
    let reminders: [Reminder]
    /// «Отмечать выполнение» on this phone: the circle in the widget and the overdue ones on top.
    let tracksDone: Bool
    let appearance: BudgetWidgetSnapshot.Appearance

    /// The lines at `now`, before `limit` cuts them: with «Отмечать выполнение» the overdue ones first, oldest first;
    /// then the ones still ahead, all-day first in their day; a series once, at its nearest time still ahead.
    /// `done` hides what was marked in the widget and is not yet in the journal.
    func rows(at now: Date, done: Set<String> = [], calendar: Calendar = .current) -> [Row] {
        let open = reminders.filter { !done.contains($0.id) }
        let overdue = tracksDone ? open.filter { $0.hasPassed(at: now, calendar: calendar) }.sorted { $0.date < $1.date } : []
        var seen = Set<UUID>()
        let ahead = open.filter { !$0.hasPassed(at: now, calendar: calendar) }
            .sorted { Self.order($0, $1, calendar: calendar) }
            .filter { !$0.repeats || seen.insert($0.event).inserted }
        return overdue.map { Row(reminder: $0, overdue: true) } + ahead.map { Row(reminder: $0, overdue: false) }
    }

    /// The day, then all-day before timed, then the time.
    private static func order(_ lhs: Reminder, _ rhs: Reminder, calendar: Calendar) -> Bool {
        let left = calendar.startOfDay(for: lhs.date), right = calendar.startOfDay(for: rhs.date)
        if left != right { return left < right }
        if lhs.allDay != rhs.allDay { return lhs.allDay }
        return lhs.date < rhs.date
    }

    /// The moments the lines change after `now`: each reminder passing and the next two midnights (for «сегодня»).
    func changes(after now: Date, limit: Int = 40, calendar: Calendar = .current) -> [Date] {
        let midnights = (1...2).compactMap { calendar.date(byAdding: .day, value: $0, to: calendar.startOfDay(for: now)) }
        let passing = reminders.map { $0.endsAt(calendar: calendar) }.filter { $0 > now }
        return Array(Set(passing + midnights).sorted().prefix(limit))
    }

    static func read(from directory: URL) -> Self? {
        guard let data = try? Data(contentsOf: directory.appendingPathComponent(fileName)) else { return nil }
        return try? JSONDecoder().decode(Self.self, from: data)
    }

    static func publish(_ snapshot: Self?, to directory: URL) throws -> Bool {
        let file = directory.appendingPathComponent(fileName)
        guard let snapshot else {
            guard FileManager.default.fileExists(atPath: file.path) else { return false }
            try FileManager.default.removeItem(at: file)
            return true
        }
        guard snapshot != read(from: directory) else { return false }
        try QuickJournal.write(JSONEncoder().encode(snapshot), to: file)
        return true
    }

    /// Marked in the widget, waiting for the app: hidden at once.
    static func pendingDone() -> Set<String> {
        Set(QuickJournal.commands().compactMap { _, command in
            guard case .completeReminder(let event, let occurrence) = command.edit else { return nil }
            return Reminder(event: event, title: "", date: occurrence).id
        })
    }
}

/// The links of the widget: the tab, a reminder's card, the form of a new one.
enum RemindersWidgetLink {
    private static let scheme = "ryadom"
    static let tab = URL(string: "\(scheme)://reminders")!
    static let new = URL(string: "\(scheme)://reminders/new")!

    /// A line: the record and the time, so a time a series has since left in «Прошедшие» opens that one.
    static func card(_ id: UUID, at occurrence: Date) -> URL {
        URL(string: "\(scheme)://reminders/\(id.uuidString)?at=\(Int(occurrence.timeIntervalSince1970.rounded()))")!
    }

    enum Target: Equatable { case tab, new, card(UUID, Date?) }

    static func target(of url: URL) -> Target? {
        guard url.scheme == scheme, url.host == "reminders" else { return nil }
        let path = url.pathComponents.filter { $0 != "/" }
        guard let last = path.last else { return .tab }
        if last == "new" { return .new }
        guard let id = UUID(uuidString: last) else { return nil }
        let at = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "at" }?.value
            .flatMap(Double.init).map(Date.init(timeIntervalSince1970:))
        return .card(id, at)
    }
}

/// The circle of the widget: «Выполнено» for this time of the reminder. The app writes it to the family journal —
/// who marked it, the next time of a series — when it next runs.
struct CompleteReminderIntent: AppIntent {
    static let title: LocalizedStringResource = "Отметить напоминание"
    static var isDiscoverable: Bool { false }

    @Parameter(title: "Напоминание") var eventID: String
    @Parameter(title: "Время") var occurrence: Date

    init() {}
    init(eventID: UUID, occurrence: Date) {
        self.eventID = eventID.uuidString
        self.occurrence = occurrence
    }

    func perform() async throws -> some IntentResult {
        guard let id = UUID(uuidString: eventID) else { throw QuickJournal.Failure.unavailable }
        try QuickJournal.enqueue(.completeReminder(event: id, occurrence: occurrence))
        return .result()
    }
}

/// A line or «+» of the widget pressed: the app opens there. A small widget takes no links, only buttons.
@MainActor
final class RemindersWidgetOpenRequest {
    static let shared = RemindersWidgetOpenRequest()
    private init() {}
    var pending: URL?

    static let notification = Notification.Name("ryadom.open-reminders-widget")

    func request(_ url: URL) {
        pending = url
        NotificationCenter.default.post(name: Self.notification, object: nil)
    }
}

struct OpenFromRemindersWidgetIntent: AppIntent {
    static let title: LocalizedStringResource = "Открыть напоминание"
    static var isDiscoverable: Bool { false }
    static var openAppWhenRun: Bool { true }

    @Parameter(title: "Ссылка") var link: String

    init() {}
    init(_ url: URL) { link = url.absoluteString }

    @MainActor
    func perform() async throws -> some IntentResult {
        if let url = URL(string: link) { RemindersWidgetOpenRequest.shared.request(url) }
        return .result()
    }
}

/// The time of a line: «16:30», «Весь день», «завтра, 16:30», «пн 15, 16:30»; overdue «Не выполнено · вчера, 16:30».
enum RemindersWidgetText {
    static func when(_ reminder: RemindersWidgetSnapshot.Reminder, overdue: Bool, now: Date,
                     calendar: Calendar = .current) -> String {
        let time = reminder.allDay ? String(localized: "Весь день")
            : reminder.date.formatted(.dateTime.hour().minute())
        if overdue {
            let day = day(reminder.date, now: now, calendar: calendar, past: true)
            return reminder.allDay ? String(localized: "Не выполнено · \(day)") : String(localized: "Не выполнено · \(day), \(time)")
        }
        if calendar.isDate(reminder.date, inSameDayAs: now) { return time }
        let day = day(reminder.date, now: now, calendar: calendar, past: false)
        return reminder.allDay ? "\(day) · \(time)" : "\(day), \(time)"
    }

    private static func day(_ date: Date, now: Date, calendar: Calendar, past: Bool) -> String {
        if calendar.isDate(date, inSameDayAs: now) { return String(localized: "сегодня") }
        if past, let yesterday = calendar.date(byAdding: .day, value: -1, to: now), calendar.isDate(date, inSameDayAs: yesterday) {
            return String(localized: "вчера")
        }
        if !past, let tomorrow = calendar.date(byAdding: .day, value: 1, to: now), calendar.isDate(date, inSameDayAs: tomorrow) {
            return String(localized: "завтра")
        }
        return date.formatted(.dateTime.weekday(.abbreviated).day())
    }
}
