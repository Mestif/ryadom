import Foundation
import Testing
@testable import Ryadom

/// Owner fixes: a notification time already gone is said in the form and moved to the reminder itself, never an alert
/// after saving; «Сегодня» lists every reminder of today and tomorrow.
@MainActor
struct ReminderPlanTests {
    private let now = Date(timeIntervalSince1970: 1_796_500_000)

    @Test func dayBeforeAlreadyGoneMovesToTheReminder() {
        // Tomorrow at this hour minus one: «за день» was an hour ago.
        let event = FamilyEvent(title: "Звонок", date: now.addingTimeInterval(23 * 3_600), person: "Вся семья", reminderMinutes: 1_440)
        #expect(event.notificationPlan(now: now) == .atTheReminder(event.date))
        let saved = event.withNotificationStillAhead(now: now)
        #expect(saved.reminderMinutes == 0 && saved.notificationAt == nil)
        #expect(saved.reminderDate == event.date, "The notification is at the reminder itself")
        #expect(saved.notificationPlan(now: now) == .asChosen(event.date))
    }

    @Test func exactTimeGoneMovesToTheReminderToo() {
        let event = FamilyEvent(title: "Звонок", date: now.addingTimeInterval(3_600), person: "Вся семья",
                                notificationAt: now.addingTimeInterval(-60))
        #expect(event.withNotificationStillAhead(now: now).reminderDate == event.date)
    }

    @Test func timeStillAheadStaysAsChosen() {
        let event = FamilyEvent(title: "Звонок", date: now.addingTimeInterval(48 * 3_600), person: "Вся семья", reminderMinutes: 1_440)
        #expect(event.notificationPlan(now: now) == .asChosen(now.addingTimeInterval(24 * 3_600)))
        #expect(event.withNotificationStillAhead(now: now) == event)
    }

    @Test func reminderInThePastHasNoNotification() {
        let event = FamilyEvent(title: "Звонок", date: now.addingTimeInterval(-60), person: "Вся семья", reminderMinutes: 15)
        #expect(event.notificationPlan(now: now) == .passed)
        #expect(event.withNotificationStillAhead(now: now) == event, "Saved as chosen; nothing to schedule")
        let silent = FamilyEvent(title: "Звонок", date: now.addingTimeInterval(60), person: "Вся семья")
        #expect(silent.notificationPlan(now: now) == .none)
    }

    @Test func soonEventsAreTodayAndTomorrowOrTheNextOne() {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let suite = folder.lastPathComponent
        let store = FamilyStore(defaults: UserDefaults(suiteName: suite)!,
                                storage: JournalStorage(url: folder.appendingPathComponent("j.json"), delay: 0))
        let calendar = Calendar(identifier: .gregorian)
        let morning = calendar.startOfDay(for: now)
        let tomorrow = morning.addingTimeInterval(36 * 3_600)
        store.update { data in
            data.events = [
                FamilyEvent(title: "Прошло", date: now.addingTimeInterval(-60), person: "Вся семья"),
                FamilyEvent(title: "Сегодня", date: now.addingTimeInterval(60), person: "Вся семья"),
                FamilyEvent(title: "Завтра 1", date: tomorrow, person: "Вся семья"),
                FamilyEvent(title: "Завтра 2", date: tomorrow, person: "Вся семья"),
                FamilyEvent(title: "Через неделю", date: morning.addingTimeInterval(7 * 86_400), person: "Вся семья"),
            ]
        }
        #expect(store.soonEvents(after: now, calendar: calendar).map(\.title) == ["Сегодня", "Завтра 1", "Завтра 2"],
                "By default a reminder simply passes")
        #expect(store.soonEvents(after: now, tracksDone: true, calendar: calendar).map(\.title)
                == ["Прошло", "Сегодня", "Завтра 1", "Завтра 2"], "«Отмечать выполнение»: the overdue one first")
        store.update { data in data.events.removeAll { $0.title != "Через неделю" } }
        #expect(store.soonEvents(after: now, calendar: calendar).map(\.title) == ["Через неделю"], "Nothing soon: the next one")
    }

    /// Audit 3, item 1: with «Отмечать выполнение» a reminder whose time has passed stays until it is marked done or
    /// deleted, oldest first; by default it simply passes into «Прошедшие».
    @Test func overdueRemindersStayUntilDone() {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = FamilyStore(defaults: UserDefaults(suiteName: folder.lastPathComponent)!,
                                storage: JournalStorage(url: folder.appendingPathComponent("j.json"), delay: 0))
        let calendar = Calendar(identifier: .gregorian)
        let month = FamilyEvent(title: "Месяц назад", date: now.addingTimeInterval(-30 * 86_400), person: "Вся семья")
        let minute = FamilyEvent(title: "Минуту назад", date: now.addingTimeInterval(-60), person: "Вся семья")
        var done = FamilyEvent(title: "Сделано", date: now.addingTimeInterval(-3_600), person: "Вся семья")
        done.completedAt = now.addingTimeInterval(-1_800)
        let ahead = FamilyEvent(title: "Впереди", date: now.addingTimeInterval(3_600), person: "Вся семья")
        store.update { $0.events = [minute, ahead, done, month] }
        #expect(store.overdueEvents(before: now).map(\.title) == ["Месяц назад", "Минуту назад"])
        #expect(store.soonEvents(after: now, tracksDone: true, calendar: calendar).map(\.title)
                == ["Месяц назад", "Минуту назад", "Впереди"])
        #expect(store.soonEvents(after: now, calendar: calendar).map(\.title) == ["Впереди"])
        // «Прошедшие», newest first: all past ones by default, only the done ones beside «Просрочено».
        #expect(store.pastEvents(before: now, tracksDone: false).map(\.title) == ["Минуту назад", "Сделано", "Месяц назад"])
        #expect(store.pastEvents(before: now, tracksDone: true).map(\.title) == ["Сделано"])
        store.completeEvent(minute.id)
        #expect(store.overdueEvents(before: now).map(\.title) == ["Месяц назад"], "«Выполнено» takes it out")
        store.deleteEvent(month.id)
        #expect(store.overdueEvents(before: now).isEmpty, "Deleted: gone too")
    }

    /// «Отложить» in «Напоминания»: an hour or a day later — from its own time while ahead, from now once passed — not
    /// done any more, the notification moved with it or set at the new time; the circle tapped again reopens it.
    @Test func postponeMovesTheReminderAndItsNotification() {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = FamilyStore(defaults: UserDefaults(suiteName: folder.lastPathComponent)!,
                                storage: JournalStorage(url: folder.appendingPathComponent("j.json"), delay: 0))
        let calendar = Calendar(identifier: .gregorian)
        let ahead = FamilyEvent(title: "Впереди", date: now.addingTimeInterval(7_200), person: "Вся семья", reminderMinutes: 30)
        var chosen = FamilyEvent(title: "Своё время", date: now.addingTimeInterval(86_400), person: "Вся семья")
        chosen.notificationAt = now.addingTimeInterval(86_400 - 600)
        let passed = FamilyEvent(title: "Вчера", date: now.addingTimeInterval(-86_400), person: "Вся семья")
        var done = FamilyEvent(title: "Сделано", date: now.addingTimeInterval(-3_600), person: "Вся семья")
        done.setCompletion(at: now.addingTimeInterval(-1_800))
        store.update { $0.events = [ahead, chosen, passed, done] }
        func event(_ id: UUID) -> FamilyEvent { store.events.first { $0.id == id }! }

        store.postponeEvent(ahead.id, .hour, now: now, calendar: calendar)
        #expect(event(ahead.id).date == ahead.date.addingTimeInterval(3_600), "From its own time")
        #expect(event(ahead.id).reminderMinutes == 30, "Still half an hour before")
        store.postponeEvent(chosen.id, .day, now: now, calendar: calendar)
        #expect(event(chosen.id).date == calendar.date(byAdding: .day, value: 1, to: chosen.date))
        #expect(event(chosen.id).reminderDate == event(chosen.id).date.addingTimeInterval(-600), "The chosen time moves too")
        store.postponeEvent(passed.id, .hour, now: now, calendar: calendar)
        let minute = Date(timeIntervalSinceReferenceDate: (now.timeIntervalSinceReferenceDate / 60).rounded(.down) * 60)
        #expect(event(passed.id).date == minute.addingTimeInterval(3_600), "Passed: an hour from now")
        #expect(event(passed.id).reminderDate == event(passed.id).date, "Put off: a notification at the new time")
        #expect(!store.overdueEvents(before: now).contains { $0.id == passed.id })
        store.postponeEvent(done.id, .day, now: now, calendar: calendar)
        #expect(event(done.id).completedAt == nil && event(done.id).completedByID == nil, "Not done any more")
        #expect(event(done.id).date > now)

        store.completeEvent(ahead.id)
        #expect(event(ahead.id).completedAt != nil)
        store.reopenEvent(ahead.id)
        #expect(event(ahead.id).completedAt == nil, "The circle again: not done")
    }
}
