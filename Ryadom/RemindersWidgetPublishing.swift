import SwiftUI
import WidgetKit

extension FamilyStore {
    /// How far the widget «Напоминания» is given: the next times of the reminders not done, and — for «Отмечать
    /// выполнение» — the most recent overdue ones.
    static let widgetUpcoming = 30
    static let widgetOverdue = 12
    static let widgetSeriesTimes = 6

    /// What the widget shows, at `now`: not done; a series at its time and its next ones, so the widget moves on to the
    /// next time by itself.
    func remindersWidgetSnapshot(now: Date = .now, tracksDone: Bool, appearance: BudgetWidgetSnapshot.Appearance,
                                 calendar: Calendar = .current) -> RemindersWidgetSnapshot {
        let open = data.events.filter { $0.completedAt == nil }
        func line(_ event: FamilyEvent, at date: Date? = nil) -> RemindersWidgetSnapshot.Reminder {
            .init(event: event.id, title: AmountPrivacy.outside(event.title), date: date ?? event.date,
                  allDay: event.isAllDay, repeats: event.recurrence != nil)
        }
        var ahead: [RemindersWidgetSnapshot.Reminder] = []
        for event in open where !event.hasPassed(at: now, calendar: calendar) || event.recurrence != nil {
            if !event.hasPassed(at: now, calendar: calendar) { ahead.append(line(event)) }
            guard let rule = event.recurrence else { continue }
            var date = event.date
            for _ in 0..<Self.widgetSeriesTimes {
                guard let next = rule.next(after: date, calendar: calendar) else { break }
                ahead.append(line(event, at: next))
                date = next
            }
        }
        let overdue = tracksDone
            ? open.filter { $0.hasPassed(at: now, calendar: calendar) }.sorted { $0.date > $1.date }.prefix(Self.widgetOverdue).map { line($0) }
            : []
        let upcoming = ahead.sorted { $0.date < $1.date }.prefix(Self.widgetUpcoming)
        return RemindersWidgetSnapshot(reminders: (overdue + upcoming).sorted { $0.date < $1.date },
                                       tracksDone: tracksDone, appearance: appearance)
    }

    func publishRemindersWidget(theme: AppTheme) {
        let arguments = ProcessInfo.processInfo.arguments
        guard !arguments.contains("-ryadom-ui-testing") || PromoWidgets.on, let directory = QuickJournal.directory else { return }
        let tracksDone = UserDefaults.standard.bool(forKey: ReminderTracking.enabledKey)
        let snapshot = journalNeedsRecovery ? nil
            : remindersWidgetSnapshot(tracksDone: tracksDone, appearance: .reminders(theme))
        if (try? RemindersWidgetSnapshot.publish(snapshot, to: directory)) == true {
            WidgetCenter.shared.reloadTimelines(ofKind: RemindersWidgetSnapshot.kind)
        }
    }

    /// «Выполнено» from the widget: the time it was about — the series itself, or the time it left in «Прошедшие» —
    /// done at the moment of the tap, by this phone's member, as in the app.
    func completeFromWidget(event id: UUID, occurrence: Date, at date: Date) {
        rollEventSeries()
        let target = eventID(id, at: occurrence)
        guard let event = data.events.first(where: { $0.id == target }), event.completedAt == nil else { return }
        // A series not yet at that time (marked ahead of the app): nothing to mark but its nearest one.
        if event.recurrence != nil, abs(event.date.timeIntervalSince(occurrence)) > 1 { return }
        completeEvent(target, at: date)
    }
}

extension BudgetWidgetSnapshot.Appearance {
    /// The widget «Напоминания» in the theme: the card, its ink and the action colour, the warning of «Просрочено».
    static func reminders(_ theme: AppTheme) -> Self {
        let palette = theme.palette
        return Self(background: Tint(palette.card), foreground: Tint(palette.ink), accent: Tint(palette.action),
                    track: Tint(palette.muted), warning: Tint(palette.overLimit(theme.colorScheme)),
                    buttonText: Tint(palette.onAction), amountStyle: .bold)
    }
}

private extension BudgetWidgetSnapshot.Appearance.Tint {
    init(_ color: Color) {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        UIColor(color).getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        self.init(red: red, green: green, blue: blue, alpha: alpha)
    }
}
