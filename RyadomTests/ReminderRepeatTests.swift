import Foundation
import Testing
@testable import Ryadom

/// «Повторять, пока не выполнено»: the notification of a reminder repeats until it is marked done, within the day.
struct ReminderRepeatTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Minsk")!
        return calendar
    }

    private func at(_ hour: Int, _ minute: Int = 0, day: Int = 7) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
    }

    private func event(at date: Date, minutesBefore: Int = 0) -> FamilyEvent {
        FamilyEvent(title: "Позвонить в школу", date: date, person: "Вся семья", reminderMinutes: minutesBefore)
    }

    @Test func repeatsEveryIntervalAfterTheFirstOne() {
        let reminder = event(at: at(10))
        let plan = ReminderRepeat.plan(for: reminder, now: at(9), settings: .init(enabled: true, minutes: 15),
                                       snoozedUntil: nil, calendar: calendar)
        #expect(plan.first?.id == reminder.id.uuidString)
        #expect(plan.first?.date == at(10))
        #expect(plan.count == 1 + ReminderRepeat.limit)
        #expect(plan.dropFirst().first?.id == "\(reminder.id.uuidString)#1")
        #expect(plan.map(\.date) == (0...ReminderRepeat.limit).map { at(10).addingTimeInterval(Double($0) * 900) })
        #expect(plan.allSatisfy { $0.event == reminder.id && $0.title == "Позвонить в школу" })
        #expect(plan.allSatisfy { ReminderRepeat.eventID(ofRequest: $0.id) == reminder.id })
    }

    /// The form schedules the first notification itself: it carries the buttons too, and one scheduled before them
    /// (same time and text, no buttons) no longer matches and is replaced.
    @Test func theFormsNotificationHasTheButtons() {
        let reminder = event(at: at(10))
        let first = reminder.notification
        #expect(first?.event == reminder.id)
        let old = JournalReminder(id: reminder.id.uuidString, date: at(10), title: reminder.title, body: first?.body ?? "")
        #expect(old.fingerprint != first?.fingerprint)
    }

    @Test func stopsAtTheEndOfTheDayButGivesAnHourLateInTheEvening() {
        let evening = ReminderRepeat.plan(for: event(at: at(22)), now: at(21), settings: .init(enabled: true, minutes: 30),
                                          snoozedUntil: nil, calendar: calendar)
        #expect(evening.last?.date == at(0, day: 8), "Until midnight: 22:30, 23:00, 23:30, 0:00")
        #expect(evening.count == 5)
        let late = ReminderRepeat.plan(for: event(at: at(23, 50)), now: at(23), settings: .init(enabled: true, minutes: 15),
                                       snoozedUntil: nil, calendar: calendar)
        #expect(late.last?.date == at(0, 50, day: 8), "An hour at least: 0:05, 0:20, 0:35, 0:50")
        #expect(late.count == 5)
    }

    @Test func onlyTimesStillAheadAfterTheFirstHasFired() {
        let plan = ReminderRepeat.plan(for: event(at: at(10)), now: at(10, 20), settings: .init(enabled: true, minutes: 15),
                                       snoozedUntil: nil, calendar: calendar)
        #expect(plan.first?.date == at(10, 30), "The first one and 10:15 are gone, the next is 10:30")
        #expect(!plan.contains { !$0.id.contains("#") })
        #expect(plan.allSatisfy { $0.date > at(10, 20) })
    }

    @Test func offMeansOneNotification() {
        let plan = ReminderRepeat.plan(for: event(at: at(10)), now: at(9), settings: .init(enabled: false, minutes: 15),
                                       snoozedUntil: nil, calendar: calendar)
        #expect(plan.map(\.date) == [at(10)])
    }

    /// A phone that never touched «Повторять, пока не выполнено» (no key): exactly one notification, no «<id>#1»….
    @Test func withoutTheKeyThePlanIsOneNotification() {
        let defaults = UserDefaults(suiteName: "reminder-repeat-\(UUID())")!
        let reminder = event(at: at(10))
        let plan = ReminderRepeat.plan(for: reminder, now: at(9), settings: ReminderRepeat.settings(defaults),
                                       snoozedUntil: nil, calendar: calendar)
        #expect(plan.map(\.id) == [reminder.id.uuidString])
        #expect(plan.map(\.date) == [at(10)])
        // After it came: nothing more is planned for it.
        #expect(ReminderRepeat.plan(for: reminder, now: at(10, 1), settings: ReminderRepeat.settings(defaults),
                                    snoozedUntil: nil, calendar: calendar).isEmpty)
    }

    /// «Отложить на 15 мин» without repeats: one notification 15 minutes later, no chain after it.
    @Test func snoozeWithoutRepeatsIsOneNotification() {
        let defaults = UserDefaults(suiteName: "reminder-repeat-\(UUID())")!
        let reminder = event(at: at(10))
        let plan = ReminderRepeat.plan(for: reminder, now: at(10, 1), settings: ReminderRepeat.settings(defaults),
                                       snoozedUntil: at(10, 16), calendar: calendar)
        #expect(plan.map(\.id) == ["\(reminder.id.uuidString)#snooze"])
        #expect(plan.map(\.date) == [at(10, 16)])
    }

    @Test func doneOrWithoutANotificationHasNothing() {
        var done = event(at: at(10))
        done.completedAt = at(9, 30)
        #expect(ReminderRepeat.plan(for: done, now: at(9), settings: .init(), snoozedUntil: nil, calendar: calendar).isEmpty)
        var silent = event(at: at(10))
        silent.reminderMinutes = nil
        #expect(ReminderRepeat.plan(for: silent, now: at(9), settings: .init(), snoozedUntil: nil, calendar: calendar).isEmpty)
    }

    @Test func snoozeMovesTheNextOneAndTheRepeatsAfterIt() {
        let reminder = event(at: at(10))
        let plan = ReminderRepeat.plan(for: reminder, now: at(10, 2), settings: .init(enabled: true, minutes: 15),
                                       snoozedUntil: at(10, 17), calendar: calendar)
        #expect(plan.first?.id == "\(reminder.id.uuidString)#snooze")
        #expect(plan.first?.date == at(10, 17))
        #expect(plan.dropFirst().first?.date == at(10, 32))
        // A snooze already past or before the reminder itself changes nothing.
        let old = ReminderRepeat.plan(for: reminder, now: at(9), settings: .init(enabled: true, minutes: 15),
                                      snoozedUntil: at(8), calendar: calendar)
        #expect(old.first?.date == at(10))
        #expect(!old.contains { $0.id.hasSuffix("#snooze") })
    }

    @Test func requestIDsLeadBackToTheEvent() {
        let id = UUID()
        #expect(ReminderRepeat.eventID(ofRequest: id.uuidString) == id)
        #expect(ReminderRepeat.eventID(ofRequest: "\(id.uuidString)#3") == id)
        #expect(ReminderRepeat.eventID(ofRequest: "\(id.uuidString)#snooze") == id)
        #expect(ReminderRepeat.eventID(ofRequest: "ryadom.recurring.x") == nil)
    }

    @Test func settingsDefaultToOneNotification() {
        let defaults = UserDefaults(suiteName: "reminder-repeat-\(UUID())")!
        #expect(ReminderRepeat.settings(defaults) == .init(enabled: false, minutes: 15))
        #expect(ReminderRepeat.Settings() == .init(enabled: false, minutes: 15))
        defaults.set(true, forKey: ReminderRepeat.enabledKey)
        defaults.set(30, forKey: ReminderRepeat.minutesKey)
        #expect(ReminderRepeat.settings(defaults) == .init(enabled: true, minutes: 30), "Turned on by hand: kept")
        defaults.set(false, forKey: ReminderRepeat.enabledKey)
        #expect(ReminderRepeat.settings(defaults) == .init(enabled: false, minutes: 30))
        defaults.set(7, forKey: ReminderRepeat.minutesKey)
        #expect(ReminderRepeat.settings(defaults).minutes == 15, "Only 5, 15, 30 or 60")
    }

    @Test func snoozesAreKeptOnlyForOpenRemindersAhead() {
        let defaults = UserDefaults(suiteName: "reminder-snooze-\(UUID())")!
        let open = UUID(), done = UUID()
        ReminderRepeat.snooze(open, until: at(10, 15), defaults: defaults)
        ReminderRepeat.snooze(done, until: at(10, 15), defaults: defaults)
        ReminderRepeat.forgetSnoozes(except: [open], now: at(10), defaults: defaults)
        #expect(ReminderRepeat.snoozes(defaults) == [open: at(10, 15)])
        ReminderRepeat.forgetSnoozes(except: [open], now: at(10, 20), defaults: defaults)
        #expect(ReminderRepeat.snoozes(defaults).isEmpty)
    }
}
