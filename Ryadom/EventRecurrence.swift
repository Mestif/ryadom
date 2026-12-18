import Foundation

/// «Повторять» of a reminder (audit 3, item 5): every day, every week on chosen days, every month on the same date
/// (the last day of a shorter month), every year. No end: it repeats until switched off or deleted.
///
/// The journal keeps one record per series — its nearest time (`FamilyEvent.date`) with this rule. When that time
/// has passed, or it is marked «Выполнено», the record moves on to the next time and the one that went stays as a
/// plain reminder in «Прошедшие» (`FamilyEvent.seriesID`). Its ID comes from the series and the time, so two phones
/// moving the same series on write the same record and the family journal keeps one.
struct EventRecurrence: Codable, Equatable, Hashable {
    enum Frequency: String, Codable, CaseIterable, Hashable {
        case daily, weekly, monthly, yearly
    }

    var frequency: Frequency
    /// «Каждую неделю»: `Calendar` weekdays, 1 Sunday … 7 Saturday. Empty: the weekday of `start`.
    var weekdays: [Int]?
    /// The first time: every later one keeps its time of day, its day of the month and its month.
    var start: Date

    /// The days of a weekly rule, never empty.
    func days(calendar: Calendar = .current) -> Set<Int> {
        let chosen = Set((weekdays ?? []).filter { (1...7).contains($0) })
        return chosen.isEmpty ? [calendar.component(.weekday, from: start)] : chosen
    }

    /// The first time of the rule strictly after `date`.
    func next(after date: Date, calendar: Calendar = .current) -> Date? {
        let time = calendar.dateComponents([.hour, .minute], from: start)
        func at(_ day: Date) -> Date? {
            calendar.date(bySettingHour: time.hour ?? 0, minute: time.minute ?? 0, second: 0, of: day)
        }
        let day = calendar.startOfDay(for: date)
        switch frequency {
        case .daily:
            for offset in 0...2 {
                if let candidate = calendar.date(byAdding: .day, value: offset, to: day).flatMap(at), candidate > date {
                    return candidate
                }
            }
        case .weekly:
            let days = days(calendar: calendar)
            for offset in 0...8 {
                guard let candidateDay = calendar.date(byAdding: .day, value: offset, to: day),
                      days.contains(calendar.component(.weekday, from: candidateDay)),
                      let candidate = at(candidateDay), candidate > date else { continue }
                return candidate
            }
        case .monthly:
            let wanted = calendar.component(.day, from: start)
            guard let month = calendar.dateInterval(of: .month, for: date)?.start else { return nil }
            for offset in 0...2 {
                guard let first = calendar.date(byAdding: .month, value: offset, to: month),
                      let length = calendar.range(of: .day, in: .month, for: first)?.count,
                      let candidateDay = calendar.date(byAdding: .day, value: min(wanted, length) - 1, to: first),
                      let candidate = at(candidateDay), candidate > date else { continue }
                return candidate
            }
        case .yearly:
            let wanted = calendar.dateComponents([.month, .day], from: start)
            let year = calendar.component(.year, from: date)
            for offset in 0...2 {
                // 29 February: the 28th in a year without it.
                guard let first = calendar.date(from: DateComponents(year: year + offset, month: wanted.month, day: 1)),
                      let length = calendar.range(of: .day, in: .month, for: first)?.count,
                      let candidateDay = calendar.date(byAdding: .day, value: min(wanted.day ?? 1, length) - 1, to: first),
                      let candidate = at(candidateDay), candidate > date else { continue }
                return candidate
            }
        }
        return nil
    }

    /// «каждый день», «каждую среду», «каждую неделю: пн, ср, пт», «каждый месяц, 31 числа», «каждый год, 12 марта».
    func label(calendar: Calendar = .current) -> String {
        switch frequency {
        case .daily:
            return String(localized: "каждый день")
        case .weekly:
            let days = days(calendar: calendar)
            if days.count == 1, let day = days.first { return Self.everyWeekday(day) }
            if days.count == 7 { return String(localized: "каждый день") }
            var formatter = calendar
            formatter.locale = appLocale
            let symbols = formatter.shortWeekdaySymbols
            // Monday first, as in the week strip.
            let ordered = days.sorted { ($0 + 5) % 7 < ($1 + 5) % 7 }.map { symbols[$0 - 1] }
            return String(localized: "каждую неделю: \(ordered.joined(separator: ", "))")
        case .monthly:
            return String(localized: "каждый месяц, \(calendar.component(.day, from: start)) числа")
        case .yearly:
            return String(localized: "каждый год, \(start.formatted(.dateTime.day().month(.wide).locale(appLocale)))")
        }
    }

    private static func everyWeekday(_ day: Int) -> String {
        switch day {
        case 1: String(localized: "каждое воскресенье")
        case 2: String(localized: "каждый понедельник")
        case 3: String(localized: "каждый вторник")
        case 4: String(localized: "каждую среду")
        case 5: String(localized: "каждый четверг")
        case 6: String(localized: "каждую пятницу")
        default: String(localized: "каждую субботу")
        }
    }
}

/// «Настройки → Уведомления → Повторяющиеся напоминания», on by default on each phone: off, the form has no
/// «Повторять»; series already made go on.
enum EventRecurrenceSetting {
    static let enabledKey = "ryadom.eventRecurrence"
}

/// «Напоминать о «весь день» в», 9:00 by default, on each phone: the time of the notification of an all-day reminder.
enum AllDayReminder {
    static let minutesKey = "ryadom.allDayReminderMinutes"
    static let defaultMinutes = 9 * 60

    static func minutes(_ defaults: UserDefaults = .standard) -> Int {
        guard defaults.object(forKey: minutesKey) != nil else { return defaultMinutes }
        return min(max(defaults.integer(forKey: minutesKey), 0), 23 * 60 + 59)
    }
}

extension FamilyEvent {
    var isAllDay: Bool { allDay == true }

    /// When it counts as past: an all-day one at the end of its day, not in the morning.
    func endsAt(calendar: Calendar = .current) -> Date {
        guard isAllDay else { return date }
        return calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: date)) ?? date
    }

    func hasPassed(at now: Date, calendar: Calendar = .current) -> Bool { endsAt(calendar: calendar) <= now }

    /// The ID of the record a time of a series leaves in «Прошедшие»: the same on every phone.
    static func occurrenceID(series: UUID, at date: Date) -> UUID {
        StatementParser.stableID("event-occurrence|\(series.uuidString)|\(Int(date.timeIntervalSince1970.rounded()))")
    }

    /// The time that went, as a plain reminder of the series.
    fileprivate var occurrence: FamilyEvent {
        var past = self
        past.id = Self.occurrenceID(series: id, at: date)
        past.recurrence = nil
        past.seriesID = id
        past.updatedAt = nil
        return past
    }

    /// The series at its next time: not done, the notification as far before it as before.
    fileprivate func moved(to next: Date) -> FamilyEvent {
        var moved = self
        if let notificationAt { moved.notificationAt = notificationAt.addingTimeInterval(next.timeIntervalSince(date)) }
        moved.date = next
        moved.setCompletion(at: nil)
        return moved
    }
}

extension FamilyEvent {
    /// The notifications of the next times of a series after this one, while it has not moved on to them: up to
    /// `limit` within `days`. IDs «<id>#t<time>», so a notification's buttons find the series.
    func nextOccurrenceNotifications(after now: Date, limit: Int = 6, days: Int = 21,
                                     calendar: Calendar = .current) -> [JournalReminder] {
        guard let recurrence, completedAt == nil else { return [] }
        let end = now.addingTimeInterval(TimeInterval(days) * 86_400)
        var plan: [JournalReminder] = []
        var current = self
        while plan.count < limit, let next = recurrence.next(after: current.date, calendar: calendar), next < end {
            current = current.moved(to: next)
            guard let notification = current.notification, notification.date > now else { continue }
            plan.append(JournalReminder(id: "\(id.uuidString)#t\(Int(next.timeIntervalSince1970))", date: notification.date,
                                        title: notification.title, body: notification.body, event: id, occurrence: next))
        }
        return plan
    }
}

extension FamilyStore {
    /// How many past times of one series a catch-up keeps after a long time without opening the app.
    static let seriesCatchUp = 31

    var hasEventSeries: Bool { data.events.contains { $0.recurrence != nil } }

    /// Moves every series whose time has passed, or which is marked «Выполнено», on to its next time; the time that
    /// went stays in «Прошедшие». Returns true when the journal changed.
    @discardableResult
    func rollEventSeries(now: Date = .now, calendar: Calendar = .current) -> Bool {
        guard !journalNeedsRecovery, hasEventSeries else { return false }
        var updated = data
        let deleted = updated.deletedRecords ?? [:]
        var changed = false
        for index in updated.events.indices {
            guard let rule = updated.events[index].recurrence else { continue }
            var current = updated.events[index]
            var past: [FamilyEvent] = []
            var steps = 0
            while current.completedAt != nil || current.hasPassed(at: now, calendar: calendar), steps < 2_000 {
                steps += 1
                past.append(current.occurrence)
                guard let next = rule.next(after: current.date, calendar: calendar) else { break }
                current = current.moved(to: next)
            }
            guard !past.isEmpty else { continue }
            changed = true
            updated.events[index] = current
            let known = Set(updated.events.map(\.id))
            for occurrence in past.suffix(Self.seriesCatchUp)
            where !known.contains(occurrence.id) && deleted[occurrence.journalKey] == nil {
                updated.events.append(occurrence)
            }
        }
        guard changed else { return false }
        update { $0 = updated }
        return true
    }

    /// «Удалить» on a repeating one, «Только это»: this time goes, the series moves on to its next one.
    /// «Отменить» brings this time back.
    @discardableResult
    func skipOccurrence(_ id: UUID, calendar: Calendar = .current) -> Deletion? {
        guard let index = data.events.firstIndex(where: { $0.id == id }), let rule = data.events[index].recurrence,
              let next = rule.next(after: data.events[index].date, calendar: calendar) else { return nil }
        let before = data.events[index]
        update { $0.events[index] = before.moved(to: next) }
        Task { @MainActor in await reconcileReminders() }
        return Deletion(record: .occurrence(before))
    }

    /// «Удалить» on a repeating one, «Все повторы»: the series and every time it left in «Прошедшие».
    @discardableResult
    func deleteSeries(_ id: UUID) -> Deletion? {
        let removed = data.events.enumerated().filter { $0.element.id == id || $0.element.seriesID == id }
        guard !removed.isEmpty else { return nil }
        let ids = Set(removed.map(\.element.id))
        update { $0.events.removeAll { ids.contains($0.id) } }
        Task { @MainActor in
            for removedID in ids { await removeNotifications(of: removedID) }
        }
        return Deletion(record: .series(removed.map { .init(event: $0.element, index: $0.offset) }))
    }

    /// The record a notification of the series at `occurrence` is about: the series itself while that is its time,
    /// the time it left in «Прошедшие» once it moved on. Without a time, or for a plain reminder: `id` itself.
    func eventID(_ id: UUID, at occurrence: Date?) -> UUID {
        guard let occurrence, let event = data.events.first(where: { $0.id == id }), event.recurrence != nil,
              abs(event.date.timeIntervalSince(occurrence)) > 1 else { return id }
        let past = FamilyEvent.occurrenceID(series: id, at: occurrence)
        return data.events.contains { $0.id == past } ? past : id
    }
}
