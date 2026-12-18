import AppIntents
import SwiftUI
import WidgetKit

/// «Напоминания» on the Home Screen (audit 3, item 7): the nearest reminders from now on, two in the small widget and
/// four in the medium one, «+N» under them. With «Отмечать выполнение» the overdue ones go on top and each line has
/// the circle «Выполнено»; without it the widget only shows. A line opens its card, the rest of the widget the tab.
struct RemindersWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: RemindersWidgetSnapshot.kind, provider: RemindersProvider()) { entry in
            RemindersWidgetView(entry: entry)
        }
        .configurationDisplayName("Напоминания")
        .description("Ближайшие напоминания и отметка «Выполнено».")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct RemindersEntry: TimelineEntry {
    let date: Date
    let snapshot: RemindersWidgetSnapshot?
    let done: Set<String>
}

private struct RemindersProvider: TimelineProvider {
    func placeholder(in context: Context) -> RemindersEntry {
        let now = Date.now
        let example = RemindersWidgetSnapshot(reminders: [
            .init(event: UUID(), title: String(localized: "Приём у врача"), date: now.addingTimeInterval(3_600)),
            .init(event: UUID(), title: String(localized: "Бассейн"), date: now.addingTimeInterval(86_400), repeats: true)
        ], tracksDone: false, appearance: .standard)
        return RemindersEntry(date: now, snapshot: example, done: [])
    }

    func getSnapshot(in context: Context, completion: @escaping (RemindersEntry) -> Void) {
        completion(context.isPreview ? placeholder(in: context) : RemindersEntry(date: .now, snapshot: snapshot(), done: done()))
    }

    /// An entry now and at every moment a line passes, and at the next midnights: a reminder leaves on time without
    /// the app. The app reloads the widget whenever the journal changes.
    func getTimeline(in context: Context, completion: @escaping (Timeline<RemindersEntry>) -> Void) {
        let now = Date.now
        let snapshot = snapshot()
        let done = done()
        let moments = snapshot?.changes(after: now) ?? []
        let entries = [RemindersEntry(date: now, snapshot: snapshot, done: done)]
            + moments.map { RemindersEntry(date: $0, snapshot: snapshot, done: done) }
        completion(Timeline(entries: entries, policy: moments.last.map { .after($0) } ?? .never))
    }

    private func snapshot() -> RemindersWidgetSnapshot? {
        QuickJournal.directory.flatMap(RemindersWidgetSnapshot.read(from:))
    }

    private func done() -> Set<String> { RemindersWidgetSnapshot.pendingDone() }
}

struct RemindersWidgetView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var renderingMode
    let entry: RemindersEntry

    private var appearance: BudgetWidgetSnapshot.Appearance { entry.snapshot?.appearance ?? .standard }
    private var colored: Bool { renderingMode == .fullColor }
    private var ink: Color { colored ? appearance.foreground.color : .primary }
    private var muted: Color { colored ? appearance.track.color : .secondary }
    private var limit: Int { family == .systemMedium ? RemindersWidgetSnapshot.mediumRows : RemindersWidgetSnapshot.smallRows }
    private var rows: [RemindersWidgetSnapshot.Row] { entry.snapshot?.rows(at: entry.date, done: entry.done) ?? [] }

    var body: some View {
        VStack(alignment: .leading, spacing: family == .systemMedium ? 6 : 5) {
            // A Label's icon gap cut the title to «Напоминан…» in the small widget; a tight gap keeps it whole.
            HStack(spacing: 4) {
                Image(systemName: "bell")
                Text("Напоминания")
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(ink)
            .lineLimit(1)
            .minimumScaleFactor(0.85)
            .accessibilityElement(children: .combine)
            if rows.isEmpty {
                empty
            } else {
                ForEach(rows.prefix(limit)) { row($0) }
                if rows.count > limit {
                    Text(verbatim: "+\(rows.count - limit)")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(muted)
                        .accessibilityLabel(Text("Ещё \(rows.count - limit)"))
                }
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .containerBackground(for: .widget) { colored ? appearance.background.color : Color.clear }
        .widgetURL(RemindersWidgetLink.tab)
    }

    private var empty: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Напоминаний нет").font(.subheadline).foregroundStyle(muted)
            Button(intent: OpenFromRemindersWidgetIntent(RemindersWidgetLink.new)) {
                Image(systemName: "plus")
                    .font(.headline.weight(.bold))
                    .frame(width: 36, height: 36)
                    .foregroundStyle(colored ? appearance.buttonText.color : .primary)
                    .background(colored ? appearance.accent.color : Color.primary.opacity(0.16), in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("Новое напоминание"))
        }
    }

    private func row(_ row: RemindersWidgetSnapshot.Row) -> some View {
        let reminder = row.reminder
        return HStack(spacing: 6) {
            if entry.snapshot?.tracksDone == true {
                Button(intent: CompleteReminderIntent(eventID: reminder.event, occurrence: reminder.date)) {
                    Image(systemName: "circle")
                        .font(.body)
                        .foregroundStyle(colored ? appearance.accent.color : .primary)
                        .frame(width: 26, height: 26)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Выполнено: \(reminder.title)"))
            }
            Button(intent: OpenFromRemindersWidgetIntent(RemindersWidgetLink.card(reminder.event, at: reminder.date))) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: RemindersWidgetText.when(reminder, overdue: row.overdue, now: entry.date))
                        .font(.caption2.weight(row.overdue ? .semibold : .regular))
                        .foregroundStyle(row.overdue && colored ? appearance.warning.color : muted)
                        .lineLimit(1)
                    HStack(spacing: 3) {
                        Text(verbatim: reminder.title)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(ink)
                            .lineLimit(1)
                        if reminder.repeats {
                            Image(systemName: "repeat").font(.system(size: 9, weight: .semibold)).foregroundStyle(muted)
                                .accessibilityLabel(Text("Повторяется"))
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }
}
