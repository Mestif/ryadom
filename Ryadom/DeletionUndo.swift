import SwiftUI

/// A record that was just deleted, kept so «Отменить» can put it back with the same ID and content.
/// `FamilyStore.delete…` functions return it, `offerUndo` shows the banner, `restore` puts the record back.
struct Deletion: Identifiable, Equatable {
    struct RemovedItem: Equatable {
        let item: ShoppingItem
        let index: Int
    }

    struct RemovedEvent: Equatable {
        let event: FamilyEvent
        let index: Int
    }

    enum Record: Equatable {
        case entry(LedgerEntry)
        case event(FamilyEvent, index: Int)
        /// «Только это» of a repeating one: the series as it was before it moved on.
        case occurrence(FamilyEvent)
        /// «Все повторы»: the series and the times it left in «Прошедшие».
        case series([RemovedEvent])
        case recurring(RecurringPayment, index: Int)
        case account(FinanceAccount, index: Int)
        case list(ShoppingList, index: Int)
        case items([RemovedItem], listID: UUID)
        case note(ShoppingNote, listID: UUID, index: Int)
    }

    let id = UUID()
    let record: Record

    enum Scope { case dashboard, recurringPayments, accounts }

    var scope: Scope {
        switch record {
        case .recurring: .recurringPayments
        case .account: .accounts
        default: .dashboard
        }
    }

    /// The banner text, e.g. «Удалено: «Молоко»» or «Удалено: список «Продукты»».
    var title: String {
        switch record {
        case .entry(let entry):
            let amount = money(entry.cents, in: entry.displayCurrency)
            switch entry.kind {
            case .expense: return String(localized: "Удалено: расход \(amount)")
            case .income: return String(localized: "Удалено: доход \(amount)")
            case .transfer: return String(localized: "Удалено: перевод \(amount)")
            }
        case .event(let event, _), .occurrence(let event): return String(localized: "Удалено: напоминание «\(event.title)»")
        case .series(let removed):
            let title = removed.first { $0.event.recurrence != nil }?.event.title ?? removed.first?.event.title ?? ""
            return String(localized: "Удалено: напоминание «\(title)»")
        case .recurring: return String(localized: "Удалён регулярный платёж")
        case .account(let account, _): return String(localized: "Удалён счёт «\(account.title)»")
        case .list(let list, _): return String(localized: "Удалено: список «\(list.name)»")
        case .items(let removed, _):
            if removed.count == 1 { return String(localized: "Удалено: «\(removed[0].item.name)»") }
            return String(localized: "Удалено пунктов: \(removed.count)")
        case .note: return String(localized: "Удалено: заметка")
        }
    }

    /// The deletion marker the journal keeps for this record. The list's original note is a field of the list and has none.
    var journalKey: String? {
        switch record {
        case .entry(let entry): entry.journalKey
        case .event(let event, _): event.journalKey
        case .occurrence: nil
        case .series: nil // Each restored reminder clears its own marker.
        case .recurring(let payment, _): payment.journalKey
        case .account: nil
        case .list(let list, _): list.journalKey
        case .items: nil // Each restored item clears its own marker.
        case .note(let note, let listID, _): note.id == listID ? nil : note.journalKey
        }
    }
}

enum DeletionUndo {
    /// How long the banner stays: short, it can also be swiped down or tapped away. VoiceOver reads it out first, so it stays longer.
    static func duration(voiceOver: Bool) -> Duration { .seconds(voiceOver ? 15 : 3) }

    static func announce(_ deletion: Deletion) {
        let text = String(localized: "\(deletion.title). Можно отменить.")
        Task { @MainActor in
            // When a sheet closes, VoiceOver first moves to the screen behind it and would cut the announcement short.
            try? await Task.sleep(for: .milliseconds(600))
            AccessibilityNotification.Announcement(text).post()
        }
    }
}

extension View {
    /// «Удалено: … · Отменить» at the bottom of a tab page, above the tab bar. Shared by every page that deletes records.
    func deletionUndo(_ scope: Deletion.Scope = .dashboard) -> some View {
        modifier(DeletionUndoBanner(scope: scope))
    }
}

private struct DeletionUndoBanner: ViewModifier {
    @Environment(FamilyStore.self) private var store
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let scope: Deletion.Scope

    private var visibleDeletion: Deletion? {
        guard let deletion = store.pendingDeletion,
              deletion.scope == scope else { return nil }
        return deletion
    }

    func body(content: Content) -> some View {
        content.overlay(alignment: .bottom) {
            ZStack {
                if let deletion = visibleDeletion {
                    DeletionUndoBar(deletion: deletion) {
                        Haptics.play(.selection)
                        store.restore(deletion)
                    } dismiss: {
                        store.dismissUndo(deletion.id)
                    }
                    // A new deletion replaces the banner at once, with its own timer and a fresh swipe.
                    .id(deletion.id)
                    .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                    .task(id: deletion.id) {
                        try? await Task.sleep(for: DeletionUndo.duration(voiceOver: voiceOver))
                        guard !Task.isCancelled else { return }
                        store.dismissUndo(deletion.id)
                    }
                }
            }
            .animation(reduceMotion ? nil : .snappy(duration: 0.25), value: visibleDeletion?.id)
        }
        .onDisappear {
            if scope != .dashboard, let deletion = visibleDeletion { store.dismissUndo(deletion.id) }
        }
    }
}

private struct DeletionUndoBar: View {
    @Environment(\.appPalette) private var palette
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// How far the banner follows a downward swipe; past `swipeAway` it goes.
    @State private var drag: CGFloat = 0
    private static let swipeAway: CGFloat = 24
    let deletion: Deletion
    let undo: () -> Void
    let dismiss: () -> Void

    var body: some View {
        let row = dynamicTypeSize.stack(spacing: dynamicTypeSize.isAccessibilitySize ? 4 : 12)
        row {
            Text(deletion.title)
                .font(.subheadline)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button(action: undo) {
                Text("Отменить")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(palette.heroAccent)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("undo-deletion")
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 16)
        .padding(.vertical, 4)
        .frame(maxWidth: 560)
        .background(palette.hero, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        // A light rim keeps the banner apart from the dark page of «Полночь».
        .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(.white.opacity(0.12))
        }
        .shadow(color: .black.opacity(0.18), radius: 10, y: 4)
        // A tap outside «Отменить» hides the banner.
        .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .onTapGesture(perform: dismiss)
        .offset(y: drag)
        // A swipe down hides it without waiting for the timer; a swipe up springs back.
        .gesture(
            DragGesture(minimumDistance: 8)
                .onChanged { drag = max(0, $0.translation.height) }
                .onEnded { value in
                    if value.translation.height > Self.swipeAway || value.predictedEndTranslation.height > 80 {
                        dismiss()
                    } else {
                        withAnimation(.snappy(duration: 0.2)) { drag = 0 }
                    }
                }
        )
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
        .accessibilityElement(children: .contain)
        .accessibilityAction(.escape, dismiss)
        .accessibilityAction(named: Text("Скрыть"), dismiss)
        .accessibilityIdentifier("deletion-undo")
    }
}
