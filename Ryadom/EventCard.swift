import SwiftUI

/// The short sheet a reminder opens from «Сегодня»: what, when, for whom, when the phone reminds, the comment and
/// who added it. «Выполнено» marks it done; «Редактировать» swaps the card for the same form as in «Напоминания».
struct EventCard: View {
    @Environment(FamilyStore.self) private var store
    @Environment(\.appPalette) private var palette
    @Environment(\.appDesign) private var design
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let event: FamilyEvent
    let edit: (FamilyEvent) -> Void
    @State private var contentHeight: CGFloat = 0
    @State private var chrome: CGFloat = 0
    @State private var detent: PresentationDetent = .medium

    var body: some View {
        // The sheet follows the journal: a change from another phone shows here at once.
        let saved = store.events.first { $0.id == event.id } ?? event
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text(verbatim: saved.title)
                        .font(.title2.weight(design.headingWeight))
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("event-card-title")
                    details(saved)
                    if saved.completedAt == nil {
                        // Marks it done for the family; the notification and its repeats go on every phone.
                        ActionPill(title: "Выполнено", icon: "checkmark", wide: true) {
                            Haptics.play(.success)
                            store.completeEvent(saved.id)
                            dismiss()
                        }
                        .accessibilityIdentifier("event-card-done")
                    } else if let date = saved.completedAt {
                        ReminderCompletionLabel(date: date, memberID: saved.completedByID)
                    }
                    Button { edit(saved) } label: {
                        Label("Редактировать", systemImage: "pencil")
                            .font(.body.weight(.semibold))
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .foregroundStyle(palette.action)
                    .accessibilityIdentifier("event-card-edit")
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 8)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
            }
            .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.top + $0.safeAreaInsets.bottom } action: { chrome = $0 }
            .background(palette.paper.ignoresSafeArea())
            .foregroundStyle(palette.ink)
            .navigationTitle("Напоминание")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Готово") { dismiss() }
                        .accessibilityIdentifier("close-event-card")
                }
            }
        }
        .presentationDetents(FittedSheet.detents(fitted: fitted, current: detent,
                                                 accessibility: dynamicTypeSize.isAccessibilitySize), selection: $detent)
        .presentationDragIndicator(.visible)
        .onChange(of: fitted) { _, height in
            if let height, !dynamicTypeSize.isAccessibilitySize { detent = height }
        }
        .onAppear { if dynamicTypeSize.isAccessibilitySize { detent = .large } }
    }

    private var fitted: PresentationDetent? { FittedSheet.detent(content: contentHeight, chrome: chrome) }

    /// «Завтра · 6 декабря · 16:30»: the word of the tile, then the date itself.
    static func when(_ date: Date, allDay: Bool = false) -> String {
        let day = date.formatted(.dateTime.day().month(.wide).locale(appLocale))
        let word = calendarLabel(date)
        let calendar = Calendar.current
        let named = calendar.isDateInToday(date) || calendar.isDateInTomorrow(date)
        let time = allDay ? String(localized: "Весь день") : clock(date)
        return (named ? [word, day, time] : [day, time]).joined(separator: " · ")
    }

    private func details(_ event: FamilyEvent) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            row("Когда", id: "event-card-date") { Text(verbatim: Self.when(event.date, allDay: event.isAllDay)) }
            if let rule = event.recurrence {
                row("Повтор", id: "event-card-repeat") {
                    Label(rule.label().capitalizedFirstLetter, systemImage: "repeat")
                }
            }
            row("Для кого", id: "event-card-person") { Text(verbatim: store.personLabel(for: event)) }
            if let reminder = event.reminderDate {
                row("Напомнить", id: "event-card-reminder") { Text(verbatim: Self.when(reminder)) }
            }
            if let comment = event.comment, !comment.cleaned.isEmpty {
                row("Комментарий", id: "event-card-comment") { Text(verbatim: comment) }
            }
            if let author = store.authorName(event.authorID) {
                row("Автор", id: "event-card-author") { Text(verbatim: author) }
            }
        }
        .padding(.horizontal, 14)
        .modifier(Card())
    }

    /// A label above its value; the rows are divided by a hairline.
    private func row(_ title: LocalizedStringKey, id: String, @ViewBuilder value: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.caption).foregroundStyle(palette.muted)
            value().font(.body)
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .padding(.vertical, 8)
        .overlay(alignment: .bottom) { Rectangle().fill(palette.line).frame(height: 0.5) }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(id)
    }
}
