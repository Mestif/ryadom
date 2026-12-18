import SwiftUI

/// A short sheet as tall as its rows and the bars around them (title bar, buttons, home indicator), so everything
/// shows without scrolling; taller than the screen allows, it opens at the top and scrolls. Large text gets the
/// whole screen at once. `.medium` is there only until the rows are measured.
enum FittedSheet {
    static func detent(content: CGFloat, chrome: CGFloat) -> PresentationDetent? {
        guard content > 0, chrome > 0 else { return nil }
        return .height((content + chrome + 12).rounded(.up))
    }

    static func detents(fitted: PresentationDetent?, current: PresentationDetent, accessibility: Bool) -> Set<PresentationDetent> {
        if accessibility { return [.large] }
        var all: Set<PresentationDetent> = [.large, current]
        if let fitted { all.insert(fitted) }
        return all
    }
}

extension FamilyStore {
    /// The regular payment an operation was written by, if any: its id is the payment's occurrence on that day.
    func recurringPayment(for entry: LedgerEntry) -> RecurringPayment? {
        recurringPayments.first { payment in
            let day = PaymentDay(entry.date, in: payment.calendar)
            return payment.occurrenceID(on: day) == entry.id || payment.occurrenceID(on: day, forReview: true) == entry.id
        }
    }
}

/// The short sheet an operation opens from the history, «Все операции» and «Операции за сегодня»: the amount, the
/// category, the date and time, the author, the account, the whole comment and whether it repeats. «Редактировать»
/// opens the full form; «Удалить» deletes with «Отменить», like the swipe in the list.
struct OperationCard: View {
    @Environment(FamilyStore.self) private var store
    @Environment(\.appPalette) private var palette
    @Environment(\.appDesign) private var design
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let entry: LedgerEntry
    let edit: () -> Void
    /// The rows, and the bars above and below them, as laid out: the sheet opens just as tall as they need.
    @State private var contentHeight: CGFloat = 0
    @State private var chrome: CGFloat = 0
    @State private var detent: PresentationDetent = .medium

    private var sign: String {
        switch entry.kind {
        case .expense: "−"
        case .income: "+"
        case .transfer: ""
        }
    }

    var body: some View {
        // The sheet follows the journal: an edit from another phone shows here at once.
        let saved = store.data.entries.first { $0.id == entry.id } ?? entry
        let category = store.category(for: saved)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    amount(saved)
                    details(saved, category: category)
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 8)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
            }
            // Inside the inset below, so the bars counted are the title bar and the buttons with the home indicator.
            .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.top + $0.safeAreaInsets.bottom } action: { chrome = $0 }
            // The buttons stay at the bottom on the sheet's colour; the rows scroll above them, never under.
            .safeAreaInset(edge: .bottom, spacing: 0) { actions }
            .background(palette.paper.ignoresSafeArea())
            .foregroundStyle(palette.ink)
            .navigationTitle(saved.kind.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Готово") { dismiss() }
                        .accessibilityIdentifier("close-operation-card")
                }
            }
        }
        // As tall as the rows and the buttons, so every line shows without scrolling; taller than the screen allows,
        // it opens at the top and scrolls. Large text gets the whole screen at once.
        .presentationDetents(detents, selection: $detent)
        .presentationDragIndicator(.visible)
        .onChange(of: fitted) { _, height in
            if let height, !dynamicTypeSize.isAccessibilitySize { detent = height }
        }
        .onAppear { if dynamicTypeSize.isAccessibilitySize { detent = .large } }
    }

    private var fitted: PresentationDetent? { FittedSheet.detent(content: contentHeight, chrome: chrome) }

    private var detents: Set<PresentationDetent> {
        FittedSheet.detents(fitted: fitted, current: detent, accessibility: dynamicTypeSize.isAccessibilitySize)
    }

    private func amount(_ entry: LedgerEntry) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: sign + money(entry.cents, in: entry.displayCurrency))
                .font(.largeTitle.weight(design == .calmBank ? .light : .bold))
                .monospacedDigit()
                .amountOnOneLine()
                .accessibilityIdentifier("operation-card-amount")
            if entry.kind != .transfer, entry.displayCurrency != store.currency,
               let converted = store.amountInPrimaryCurrency(for: entry) {
                Text(verbatim: "≈ \(money(converted, in: store.currency))")
                    .font(.subheadline)
                    .foregroundStyle(palette.muted)
                    .monospacedDigit()
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func details(_ entry: LedgerEntry, category: ExpenseCategory) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if entry.kind != .transfer {
                row("Категория", id: "operation-card-category") {
                    HStack(spacing: 8) {
                        SymbolTile(symbol: category.displayIcon, color: category.style.tint(in: palette), size: 28)
                            .hiddenAtAccessibilitySizes()
                        Text(category.title)
                    }
                }
            }
            row("Дата", id: "operation-card-date") {
                Text(verbatim: entry.date.formatted(.dateTime.day().month(.wide).year().hour().minute().locale(appLocale)))
            }
            if let author = store.authorName(entry.authorID) {
                row("Автор", id: "operation-card-author") { Text(verbatim: author) }
            }
            if store.usesAccounts, let account = store.accounts.first(where: { $0.id == entry.accountID }) {
                row(entry.kind == .transfer ? "Со счёта" : "Счёт", id: "operation-card-account") { Text(verbatim: account.title) }
                if entry.kind == .transfer, let transfer = entry.transfer,
                   let destination = store.accounts.first(where: { $0.id == transfer.destinationID }) {
                    row("На счёт", id: "operation-card-destination") { Text(verbatim: destination.title) }
                }
            }
            if let payment = store.recurringPayment(for: entry) {
                row("Повторяется", id: "operation-card-recurring") { Text(payment.frequency.title) }
            }
            if !entry.note.cleaned.isEmpty {
                row("Комментарий", id: "operation-card-note") { Text(verbatim: entry.note) }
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

    private var actions: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 10))
            : AnyLayout(HStackLayout(spacing: 10))
        return layout {
            Button(action: edit) {
                Label("Редактировать", systemImage: "pencil")
                    .titleOnlyAtAccessibilitySizes()
                    .font(.body.weight(.semibold))
                    .foregroundStyle(palette.onAction)
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .background(palette.action, in: Capsule())
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("operation-card-edit")
            Button(role: .destructive) {
                store.offerUndo(store.deleteEntry(entry.id))
                dismiss()
            } label: {
                Label("Удалить", systemImage: "trash")
                    .titleOnlyAtAccessibilitySizes()
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.red)
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .background(palette.card, in: Capsule())
                    .overlay { Capsule().strokeBorder(palette.line) }
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("operation-card-delete")
        }
        .padding(.horizontal, 18)
        .padding(.top, 10)
        .padding(.bottom, 8)
        .background(palette.paper)
        .overlay(alignment: .top) { Rectangle().fill(palette.line).frame(height: 0.5) }
    }
}
