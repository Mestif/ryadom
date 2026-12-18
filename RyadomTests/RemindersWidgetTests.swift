import Foundation
import Testing
@testable import Ryadom

/// Audit 3, item 7: the widget «Напоминания» — which lines it shows and in what order, and «Выполнено» from it.
@MainActor
struct RemindersWidgetTests {
    private let calendar = Calendar.current
    private typealias Reminder = RemindersWidgetSnapshot.Reminder

    private func date(_ day: Int, _ hour: Int = 10, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2027, month: 3, day: day, hour: hour, minute: minute))!
    }

    private func snapshot(_ reminders: [Reminder], tracksDone: Bool = false) -> RemindersWidgetSnapshot {
        RemindersWidgetSnapshot(reminders: reminders, tracksDone: tracksDone, appearance: .standard)
    }

    private func makeStore() -> (FamilyStore, URL) {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let store = FamilyStore(defaults: UserDefaults(suiteName: folder.lastPathComponent)!,
                                storage: JournalStorage(url: folder.appendingPathComponent("j.json"), delay: 0))
        return (store, folder)
    }

    @Test func allDayFirstInItsDayAndASeriesOnce() {
        let pool = UUID()
        let lines = snapshot([
            Reminder(event: UUID(), title: "Врач", date: date(12, 9)),
            Reminder(event: UUID(), title: "День рождения", date: date(12, 0), allDay: true),
            Reminder(event: pool, title: "Бассейн", date: date(13, 18), repeats: true),
            Reminder(event: pool, title: "Бассейн", date: date(20, 18), repeats: true),
            Reminder(event: UUID(), title: "Посылка", date: date(13, 0), allDay: true)
        ]).rows(at: date(12, 8))
        #expect(lines.map(\.reminder.title) == ["День рождения", "Врач", "Посылка", "Бассейн"])
        #expect(lines.allSatisfy { !$0.overdue })
        // The 13th has passed: the series at its next time.
        let later = snapshot([Reminder(event: pool, title: "Бассейн", date: date(13, 18), repeats: true),
                              Reminder(event: pool, title: "Бассейн", date: date(20, 18), repeats: true)]).rows(at: date(14))
        #expect(later.map(\.reminder.date) == [date(20, 18)])
    }

    @Test func pastOnesOnlyWithMarking() {
        let reminders = [Reminder(event: UUID(), title: "Вчера", date: date(11, 16, 30)),
                         Reminder(event: UUID(), title: "Позавчера", date: date(10, 9)),
                         Reminder(event: UUID(), title: "Завтра", date: date(13))]
        #expect(snapshot(reminders).rows(at: date(12)).map(\.reminder.title) == ["Завтра"], "By default the past ones go")
        let marked = snapshot(reminders, tracksDone: true).rows(at: date(12))
        #expect(marked.map(\.reminder.title) == ["Позавчера", "Вчера", "Завтра"], "Overdue on top, oldest first")
        #expect(marked.map(\.overdue) == [true, true, false])
        // Marked in the widget, not yet in the journal: hidden at once.
        #expect(snapshot(reminders, tracksDone: true).rows(at: date(12), done: [reminders[0].id]).map(\.reminder.title)
                == ["Позавчера", "Завтра"])
    }

    @Test func overMidnight() {
        let birthday = Reminder(event: UUID(), title: "День рождения", date: date(12, 0), allDay: true)
        let late = Reminder(event: UUID(), title: "Позвонить", date: date(12, 23, 30))
        let tomorrow = Reminder(event: UUID(), title: "Посылка", date: date(13, 0), allDay: true)
        let widget = snapshot([birthday, late, tomorrow])
        #expect(widget.rows(at: date(12, 23)).map(\.reminder.title) == ["День рождения", "Позвонить", "Посылка"])
        #expect(widget.rows(at: date(12, 23, 45)).map(\.reminder.title) == ["День рождения", "Посылка"], "All-day stays till midnight")
        #expect(widget.rows(at: date(13, 0)).map(\.reminder.title) == ["Посылка"])
        // The timeline has an entry at each of those moments and at the next midnights.
        let moments = widget.changes(after: date(12, 23))
        #expect(moments.contains(date(12, 23, 30)) && moments.contains(date(13, 0)) && moments.contains(date(14, 0)))
        #expect(RemindersWidgetText.when(tomorrow, overdue: false, now: date(12, 23)).hasPrefix(String(localized: "завтра")))
        #expect(RemindersWidgetText.when(tomorrow, overdue: false, now: date(13, 1)) == String(localized: "Весь день"))
        #expect(RemindersWidgetText.when(late, overdue: true, now: date(13, 9))
                == String(localized: "Не выполнено · \(String(localized: "вчера")), \(date(12, 23, 30).formatted(.dateTime.hour().minute()))"))
    }

    /// The app's snapshot: not done; a series with its next times; overdue ones only for «Отмечать выполнение».
    @Test func theAppPublishesWhatIsNotDone() {
        let (store, folder) = makeStore()
        defer { try? FileManager.default.removeItem(at: folder) }
        let now = date(12, 12)
        var pool = FamilyEvent(title: "Бассейн", date: date(17, 18), person: "Вся семья")
        pool.recurrence = EventRecurrence(frequency: .weekly, start: pool.date)
        var done = FamilyEvent(title: "Сделано", date: date(13), person: "Я")
        done.setCompletion(at: date(12, 9))
        let passed = FamilyEvent(title: "Утром", date: date(12, 8), person: "Я")
        store.update { $0.events = [pool, done, passed] }

        let plain = store.remindersWidgetSnapshot(now: now, tracksDone: false, appearance: .standard)
        #expect(!plain.reminders.contains { $0.title == "Сделано" || $0.title == "Утром" })
        #expect(plain.reminders.filter { $0.event == pool.id }.map(\.date).prefix(3) == [date(17, 18), date(24, 18), date(31, 18)])
        #expect(plain.rows(at: now).map(\.reminder.title) == ["Бассейн"])
        let marked = store.remindersWidgetSnapshot(now: now, tracksDone: true, appearance: .standard)
        #expect(marked.rows(at: now).map(\.reminder.title) == ["Утром", "Бассейн"])
    }

    /// «Выполнено» from the widget lands in the journal as from the app: done at the tap, by this phone's member;
    /// a series moves on.
    @Test func completingFromTheWidget() {
        let (store, folder) = makeStore()
        defer { try? FileManager.default.removeItem(at: folder) }
        let tap = Date.now.addingTimeInterval(-60)
        let plain = FamilyEvent(title: "Врач", date: .now.addingTimeInterval(3_600), person: "Вся семья")
        var pool = FamilyEvent(title: "Бассейн", date: .now.addingTimeInterval(7_200), person: "Вся семья")
        pool.recurrence = EventRecurrence(frequency: .weekly, start: pool.date)
        store.setMyName("Аня")
        store.update { $0.events = [plain, pool] }

        store.applyQuickJournalEdit(.init(edit: .completeReminder(event: plain.id, occurrence: plain.date), date: tap))
        let marked = store.events.first { $0.id == plain.id }
        #expect(marked?.completedAt == tap)
        #expect(marked?.completedByID != nil && marked?.completedByID == store.myMember?.id, "Who marked it")

        store.applyQuickJournalEdit(.init(edit: .completeReminder(event: pool.id, occurrence: pool.date), date: tap))
        #expect(store.events.first { $0.id == pool.id }?.date == pool.recurrence!.next(after: pool.date), "The next time")
        #expect(store.events.first { $0.id == FamilyEvent.occurrenceID(series: pool.id, at: pool.date) }?.completedAt == tap)
        // The same tap read twice changes nothing.
        let journal = store.events
        store.applyQuickJournalEdit(.init(edit: .completeReminder(event: pool.id, occurrence: pool.date), date: tap))
        #expect(store.events == journal)
    }

    /// The circle's intent puts its mark in the shared queue for the app; without the shared folder it fails aloud.
    @Test func theIntentQueuesTheMark() async throws {
        let id = UUID(), occurrence = date(12, 9)
        let intent = CompleteReminderIntent(eventID: id, occurrence: occurrence)
        guard QuickJournal.directory != nil else {
            await #expect(throws: QuickJournal.Failure.self) { _ = try await intent.perform() }
            return
        }
        let before = Set(QuickJournal.commands().map(\.0))
        _ = try await intent.perform()
        let added = QuickJournal.commands().filter { !before.contains($0.0) }
        defer { added.forEach { try? FileManager.default.removeItem(at: $0.0) } }
        #expect(added.count == 1)
        guard case .completeReminder(let event, let time) = added.first?.1.edit else {
            Issue.record("Not a reminder mark")
            return
        }
        #expect(event == id && time == occurrence)
        #expect(RemindersWidgetSnapshot.pendingDone().contains(Reminder(event: id, title: "", date: occurrence).id))
    }

    @Test func linksOpenTheTabTheFormAndACard() {
        let id = UUID()
        #expect(RemindersWidgetLink.target(of: RemindersWidgetLink.tab) == .tab)
        #expect(RemindersWidgetLink.target(of: RemindersWidgetLink.new) == .new)
        #expect(RemindersWidgetLink.target(of: RemindersWidgetLink.card(id, at: date(12, 9))) == .card(id, date(12, 9)))
        #expect(RemindersWidgetLink.target(of: URL(string: "ryadom://shopping/\(id.uuidString)")!) == nil)
    }
}
