import Foundation
import Testing
@testable import Ryadom

/// Audit 3, item 5: «Повторять» (the next time of a rule, a series moving on in the journal) and «Весь день».
@MainActor
struct EventRecurrenceTests {
    private let calendar = Calendar.current

    private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 10, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    private func makeStore() -> (FamilyStore, URL) {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let store = FamilyStore(defaults: UserDefaults(suiteName: folder.lastPathComponent)!,
                                storage: JournalStorage(url: folder.appendingPathComponent("j.json"), delay: 0))
        return (store, folder)
    }

    @Test func weekWithSeveralDays() {
        // Monday, Wednesday and Friday at 10:00; 6 January 2027 is a Wednesday.
        let rule = EventRecurrence(frequency: .weekly, weekdays: [2, 4, 6], start: date(2027, 1, 6))
        #expect(rule.next(after: date(2027, 1, 6)) == date(2027, 1, 8))
        #expect(rule.next(after: date(2027, 1, 8)) == date(2027, 1, 11), "Friday, then Monday")
        #expect(rule.next(after: date(2027, 1, 11, 9)) == date(2027, 1, 11), "Later the same day")
        // No days chosen: the day of the first time.
        let plain = EventRecurrence(frequency: .weekly, weekdays: nil, start: date(2027, 1, 6))
        #expect(plain.next(after: date(2027, 1, 6)) == date(2027, 1, 13))
        #expect(plain.label() == String(localized: "каждую среду"))
    }

    @Test func thirtyFirstFallsOnTheLastDayOfAShorterMonth() {
        let rule = EventRecurrence(frequency: .monthly, start: date(2027, 1, 31))
        #expect(rule.next(after: date(2027, 1, 31)) == date(2027, 2, 28))
        #expect(rule.next(after: date(2027, 2, 28)) == date(2027, 3, 31), "Back to the 31st")
        #expect(rule.next(after: date(2027, 3, 31)) == date(2027, 4, 30))
        #expect(EventRecurrence(frequency: .monthly, start: date(2028, 1, 30)).next(after: date(2028, 1, 30)) == date(2028, 2, 29))
    }

    @Test func twentyNinthOfFebruary() {
        let rule = EventRecurrence(frequency: .yearly, start: date(2028, 2, 29))
        #expect(rule.next(after: date(2028, 2, 29)) == date(2029, 2, 28), "The 28th without a 29th")
        #expect(rule.next(after: date(2031, 3, 1)) == date(2032, 2, 29), "The 29th again in a leap year")
    }

    @Test func overTheNewYear() {
        #expect(EventRecurrence(frequency: .daily, start: date(2027, 12, 31, 23, 30)).next(after: date(2027, 12, 31, 23, 30))
                == date(2028, 1, 1, 23, 30))
        // Thursday 30 December 2027, every Monday and Thursday: Monday 3 January.
        #expect(EventRecurrence(frequency: .weekly, weekdays: [2, 5], start: date(2027, 12, 30)).next(after: date(2027, 12, 30))
                == date(2028, 1, 3))
        #expect(EventRecurrence(frequency: .monthly, start: date(2027, 12, 15)).next(after: date(2027, 12, 15)) == date(2028, 1, 15))
        #expect(EventRecurrence(frequency: .yearly, start: date(2027, 12, 31)).next(after: date(2027, 12, 31)) == date(2028, 12, 31))
    }

    @Test func allDayPassesAtTheEndOfItsDayAndNotifiesInTheMorning() {
        let day = date(2027, 3, 12, 0)
        var event = FamilyEvent(title: "День рождения мамы", date: day, person: "Вся семья", reminderMinutes: 0)
        event.allDay = true
        #expect(!event.hasPassed(at: date(2027, 3, 12, 8)), "Not in the morning")
        #expect(!event.hasPassed(at: date(2027, 3, 12, 23, 59)))
        #expect(event.hasPassed(at: date(2027, 3, 13, 0)), "After the end of the day")
        #expect(event.reminderDate == date(2027, 3, 12, AllDayReminder.minutes() / 60, AllDayReminder.minutes() % 60))
        event.reminderMinutes = 1440
        #expect(event.reminderDate == date(2027, 3, 11, AllDayReminder.minutes() / 60, AllDayReminder.minutes() % 60), "The day before")

        let (store, folder) = makeStore()
        defer { try? FileManager.default.removeItem(at: folder) }
        let timed = FamilyEvent(title: "Забрать посылку", date: date(2027, 3, 12, 7), person: "Вся семья")
        store.update { $0.events = [timed, event] }
        let morning = date(2027, 3, 12, 8)
        #expect(store.overdueEvents(before: morning).map(\.title) == ["Забрать посылку"], "The all-day one is not past yet")
        #expect(store.soonEvents(after: morning).first?.title == "День рождения мамы")
        #expect(store.events.first?.title == "День рождения мамы", "First in its day")
    }

    /// A weekly series whose time has passed moves on; the time that went stays in «Прошедшие» under an ID both
    /// phones compute alike, and «Выполнено» moves it on at once.
    @Test func aSeriesMovesOnAndLeavesItsTimeInThePast() {
        let (store, folder) = makeStore()
        defer { try? FileManager.default.removeItem(at: folder) }
        let start = date(2027, 1, 6)
        var pool = FamilyEvent(title: "Бассейн", date: start, person: "Вся семья", reminderMinutes: 60)
        pool.recurrence = EventRecurrence(frequency: .weekly, start: start)
        store.update { $0.events = [pool] }

        #expect(!store.rollEventSeries(now: date(2027, 1, 6, 9)), "Still ahead")
        #expect(store.rollEventSeries(now: date(2027, 1, 7)))
        let series = store.events.first { $0.id == pool.id }!
        #expect(series.date == date(2027, 1, 13))
        #expect(series.reminderMinutes == 60, "The notification goes with it")
        let past = store.events.first { $0.seriesID == pool.id }!
        #expect(past.id == FamilyEvent.occurrenceID(series: pool.id, at: start))
        #expect(past.date == start && past.recurrence == nil)
        #expect(store.pastEvents(before: date(2027, 1, 7), tracksDone: false).map(\.id) == [past.id])
        #expect(!store.rollEventSeries(now: date(2027, 1, 7)), "Nothing more to move")

        // «Выполнено» on the next time: done in «Прошедшие», the series a week on.
        store.completeEvent(pool.id)
        #expect(store.events.first { $0.id == pool.id }?.date == date(2027, 1, 20))
        let done = store.events.first { $0.id == FamilyEvent.occurrenceID(series: pool.id, at: date(2027, 1, 13)) }
        #expect(done?.completedAt != nil)
        #expect(store.events.first { $0.id == pool.id }?.completedAt == nil)
        // A notification about the 13th finds that time, not the series.
        #expect(store.eventID(pool.id, at: date(2027, 1, 13)) == done?.id)
        #expect(store.eventID(pool.id, at: date(2027, 1, 20)) == pool.id)
    }

    /// Months without opening the app: a catch-up keeps the last `seriesCatchUp` times, not hundreds.
    @Test func catchUpIsBounded() {
        let (store, folder) = makeStore()
        defer { try? FileManager.default.removeItem(at: folder) }
        var daily = FamilyEvent(title: "Таблетки", date: date(2027, 1, 1, 8), person: "Я")
        daily.recurrence = EventRecurrence(frequency: .daily, start: daily.date)
        store.update { $0.events = [daily] }
        store.rollEventSeries(now: date(2027, 7, 1, 9))
        #expect(store.events.first { $0.id == daily.id }?.date == date(2027, 7, 2, 8))
        #expect(store.events.filter { $0.seriesID == daily.id }.count == FamilyStore.seriesCatchUp)
    }

    @Test func deletingOnlyThisOrTheWholeSeriesComesBackWithUndo() {
        let (store, folder) = makeStore()
        defer { try? FileManager.default.removeItem(at: folder) }
        var kindergarten = FamilyEvent(title: "Садик", date: .now.addingTimeInterval(86_400), person: "Вся семья")
        kindergarten.recurrence = EventRecurrence(frequency: .monthly, start: kindergarten.date)
        var past = kindergarten
        past.id = FamilyEvent.occurrenceID(series: kindergarten.id, at: .now.addingTimeInterval(-86_400 * 30))
        past.recurrence = nil
        past.seriesID = kindergarten.id
        past.date = .now.addingTimeInterval(-86_400 * 30)
        store.update { $0.events = [kindergarten, past] }

        let skipped = store.skipOccurrence(kindergarten.id)
        let next = kindergarten.recurrence!.next(after: kindergarten.date)
        #expect(store.events.first { $0.id == kindergarten.id }?.date == next, "Only this: the next time")
        #expect(store.restore(skipped!))
        #expect(store.events.first { $0.id == kindergarten.id }?.date == kindergarten.date, "Back")

        let deleted = store.deleteSeries(kindergarten.id)
        #expect(store.events.isEmpty, "The series and its past times")
        #expect(store.restore(deleted!))
        #expect(Set(store.events.map(\.id)) == [kindergarten.id, past.id])
    }

    @Test func nextTimesAreNotifiedWithoutOpeningTheApp() {
        let now = date(2027, 1, 5)
        var pool = FamilyEvent(title: "Бассейн", date: date(2027, 1, 6, 18), person: "Вся семья", reminderMinutes: 60)
        pool.recurrence = EventRecurrence(frequency: .weekly, start: pool.date)
        let next = pool.nextOccurrenceNotifications(after: now)
        // Three weeks ahead of now: the 27th is past them.
        #expect(next.map(\.date) == [date(2027, 1, 13, 17), date(2027, 1, 20, 17)])
        var daily = pool
        daily.recurrence = EventRecurrence(frequency: .daily, start: pool.date)
        #expect(daily.nextOccurrenceNotifications(after: now).count == 6, "At most six")
        #expect(next.allSatisfy { ReminderRepeat.eventID(ofRequest: $0.id) == pool.id && $0.event == pool.id })
        #expect(next.first?.occurrence == date(2027, 1, 13, 18))
    }
}
