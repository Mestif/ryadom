import SwiftUI
import UserNotifications

struct RecurringPaymentsPage: View {
    @Environment(FamilyStore.self) private var store
    @Environment(\.appPalette) private var palette
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var draft: RecurringPayment?
    @State private var deleting: RecurringPayment?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if store.recurringPayments.isEmpty {
                    EmptyNotice(title: "Регулярных платежей пока нет",
                                message: "Добавьте подписку, счёт или другую повторяющуюся операцию.",
                                symbol: "arrow.clockwise")
                }
                ForEach(store.recurringPayments) { payment in
                    row(payment)
                }
            }
            .padding(18)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .background(palette.paper.ignoresSafeArea())
        .foregroundStyle(palette.ink)
        .navigationTitle("Регулярные платежи")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    draft = .draft(currency: store.currency, authorID: store.myMember?.id)
                } label: {
                    Label("Добавить платёж", systemImage: "plus")
                }
                .accessibilityIdentifier("add-recurring-payment")
            }
        }
        .sheet(item: $draft) { RecurringPaymentEditor($0).presentationDragIndicator(.visible) }
        .confirmationDialog("Удалить регулярный платёж?", isPresented: Binding(
            get: { deleting != nil }, set: { if !$0 { deleting = nil } }
        ), titleVisibility: .visible, presenting: deleting) { payment in
            Button("Удалить", role: .destructive) {
                store.offerUndo(store.deleteRecurringPayment(payment.id))
            }
        }
        .deletionUndo(.recurringPayments)
    }

    private func row(_ payment: RecurringPayment) -> some View {
        let appearance = RecurringPaymentAppearance(payment, category: store.category(for: payment.categoryID))
        let content = dynamicTypeSize.stack(spacing: 8, rowAlignment: .top)
        return HStack(alignment: .top, spacing: 10) {
            Button { draft = payment } label: {
                content {
                    RecurringPaymentBadge(badge: appearance.badge)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(appearance.title).font(.headline)
                        Text(verbatim: money(payment.cents, in: payment.currency)).monospacedDigit()
                        Text(payment.frequency.title).font(.caption).foregroundStyle(palette.muted)
                        status(payment).font(.subheadline).foregroundStyle(palette.muted)
                    }
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("edit-recurring-payment")
            Menu {
                Button(payment.paused ? "Возобновить" : "Приостановить") {
                    store.setRecurringPaused(payment.id, !payment.paused)
                }
                Button("Удалить", role: .destructive) { deleting = payment }
            } label: {
                Image(systemName: "ellipsis").frame(minWidth: 44, minHeight: 44)
            }
            .accessibilityLabel("Действия с платежом")
            .accessibilityIdentifier("recurring-payment-actions")
        }
        .padding(12)
        .modifier(Card())
    }

    private func status(_ payment: RecurringPayment) -> Text {
        if payment.paused { return Text("На паузе") }
        if payment.kind == .income && !store.includesIncome { return Text("Учёт доходов выключен") }
        let calendar = payment.calendar
        guard let next = store.upcomingRecurringDays(for: payment, now: .now).first?.date(in: calendar) else {
            return Text("Расписание завершено")
        }
        var format = Date.FormatStyle.dateTime.day().month(.abbreviated).year().locale(appLocale)
        format.timeZone = calendar.timeZone
        return Text("Следующая дата: \(next.formatted(format))")
    }
}

struct RecurringPaymentEditor: View {
    @Environment(FamilyStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var payment: RecurringPayment
    @State private var amount: String
    @State private var start: Date
    @State private var hasEnd: Bool
    @State private var end: Date
    @State private var failed = false
    @State private var saving = false
    @State private var notificationsDenied = false

    init(_ initial: RecurringPayment) {
        _payment = State(initialValue: initial)
        _amount = State(initialValue: initial.cents > 0 ? moneyInput(initial.cents) : "")
        let date = initial.start.date(in: initial.calendar) ?? .now
        _start = State(initialValue: date)
        _hasEnd = State(initialValue: initial.end != nil)
        _end = State(initialValue: initial.end?.date(in: initial.calendar) ?? date)
    }

    var body: some View {
        NavigationStack {
            Form {
                operationFields
                scheduleFields
                Section {
                    Picker("Создание операции", selection: $payment.mode) {
                        Text("На проверку").tag(RecurringPayment.Mode.review)
                        Text("Создавать сам").tag(RecurringPayment.Mode.automatic)
                    }
                    .listPickerAtAccessibilitySizes()
                    Toggle("Напомнить за день", isOn: $payment.reminds)
                    if payment.reminds && notificationsDenied {
                        Text("Разрешите уведомления в настройках iOS.").font(.footnote)
                    }
                }
            }
            .environment(\.locale, .autoupdatingCurrent)
            .environment(\.calendar, editorCalendar)
            .environment(\.timeZone, editorCalendar.timeZone)
            .navigationTitle("Регулярный платёж")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Сохранить") { Task { await save() } }
                        .disabled(saving || !canSave)
                        .accessibilityIdentifier("save-recurring-payment")
                }
            }
            .task {
                notificationsDenied = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus == .denied
            }
            .alert("Не удалось сохранить платёж", isPresented: $failed) {
                Button("Готово", role: .cancel) {}
            }
        }
    }

    private var operationFields: some View {
        Section {
            if store.includesIncome {
                Picker("Тип операции", selection: $payment.kind) {
                    Text("Расход").tag(EntryKind.expense)
                    Text("Доход").tag(EntryKind.income)
                }
                .listPickerAtAccessibilitySizes()
                .onChange(of: payment.kind) { _, _ in payment.categoryID = "" }
            } else if payment.kind == .income {
                Text("Доход")
            }
            TextField(moneyInput(), text: $amount)
                .keyboardType(.decimalPad)
                .accessibilityLabel("Сумма")
                .accessibilityIdentifier("recurring-amount")
            Picker("Валюта", selection: $payment.currency) {
                ForEach(Currency.allCases) { currency in
                    Text(verbatim: "\(currency.rawValue) · \(currency.title)").tag(currency)
                }
            }
            .listPickerAtAccessibilitySizes()
            Picker("Категория", selection: $payment.categoryID) {
                Text("Выберите категорию").tag("")
                if store.isExpenseCategoryHidden(payment.categoryID) {
                    Text("Скрыта в формах").tag(payment.categoryID)
                }
                ForEach(payment.kind == .income ? store.visibleIncomeCategories : store.visibleExpenseCategories) { category in
                    Text(category.title).tag(category.id)
                }
            }
            .listPickerAtAccessibilitySizes()
            .accessibilityIdentifier("recurring-category")
            nameWithBadge
            Picker("Автор", selection: $payment.authorID) {
                Text("Участник не указан").tag(nil as UUID?)
                ForEach(store.selectableMembers) { member in Text(member.name).tag(Optional(member.id)) }
                if let author = payment.authorID, !store.selectableMembers.contains(where: { $0.id == author }) {
                    Text("Участник не указан").tag(Optional(author))
                }
            }
            .listPickerAtAccessibilitySizes()
        }
    }

    private var nameWithBadge: some View {
        let content = dynamicTypeSize.stack()
        return content {
            if !payment.note.cleaned.isEmpty || !payment.categoryID.isEmpty {
                let appearance = RecurringPaymentAppearance(payment, category: store.category(for: payment.categoryID))
                RecurringPaymentBadge(badge: appearance.badge)
            }
            TextField("Комментарий", text: $payment.note)
                .accessibilityIdentifier("recurring-note")
        }
    }

    private var scheduleFields: some View {
        Section {
            Picker("Период", selection: $payment.frequency) {
                ForEach(RecurringPayment.Frequency.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            .listPickerAtAccessibilitySizes()
            if payment.frequency == .monthly {
                Picker("Число месяца", selection: $payment.monthlyDay) {
                    ForEach(1...31, id: \.self) { Text($0, format: .number).tag($0) }
                }
                .listPickerAtAccessibilitySizes()
            }
            DatePicker("Дата начала", selection: $start, displayedComponents: .date)
                .accessibilityIdentifier("recurring-start")
                .onChange(of: start) { old, new in
                    let calendar = payment.calendar
                    if payment.monthlyDay == calendar.component(.day, from: old) {
                        payment.monthlyDay = calendar.component(.day, from: new)
                    }
                    end = max(end, new)
                }
            Toggle("Дата окончания", isOn: $hasEnd)
                .accessibilityIdentifier("recurring-has-end")
            if hasEnd {
                DatePicker("Последний день", selection: $end, in: start..., displayedComponents: .date)
                    .accessibilityIdentifier("recurring-end")
            }
            Toggle("На паузе", isOn: $payment.paused)
        } footer: {
            if payment.frequency == .monthly { Text("В коротком месяце платёж приходится на его последний день.") }
        }
    }

    private var editorCalendar: Calendar {
        var calendar = payment.calendar
        calendar.locale = .autoupdatingCurrent
        return calendar
    }

    private var canSave: Bool { parseMoney(amount) != nil && !payment.categoryID.isEmpty }

    @MainActor private func save() async {
        guard !saving, let cents = parseMoney(amount) else { return }
        saving = true
        defer { saving = false }
        var saved = payment
        saved.cents = cents
        saved.note = saved.note.cleaned
        saved.start = PaymentDay(start, in: saved.calendar)
        saved.end = hasEnd ? PaymentDay(end, in: saved.calendar) : nil
        if !saved.paused, store.recurringPayments.first(where: { $0.id == saved.id })?.paused == true {
            saved.resumedOn = PaymentDay(.now, in: saved.calendar)
        }
        if saved.reminds {
            let center = UNUserNotificationCenter.current()
            if await center.notificationSettings().authorizationStatus == .notDetermined {
                _ = try? await center.requestAuthorization(options: [.alert, .sound])
            }
        }
        if store.saveRecurringPayment(saved) { dismiss() } else { failed = true }
    }
}

extension RecurringPayment {
    static func draft(cents: Int64 = 0, currency: Currency, categoryID: String = "", note: String = "",
                      kind: EntryKind = .expense, authorID: UUID?, repeating date: Date? = nil) -> Self {
        let calendar = Calendar(identifier: .gregorian)
        let now = Date.now
        let day = calendar.component(.day, from: date ?? now)
        // A template taken from an operation starts in the next month by default.
        var start = now
        if let date, let month = calendar.dateInterval(of: .month, for: max(now, date))?.end,
           let days = calendar.range(of: .day, in: .month, for: month)?.count,
           let next = calendar.date(byAdding: .day, value: min(day, days) - 1, to: month) {
            start = next
        }
        return Self(cents: cents, currency: currency, categoryID: categoryID, note: note, kind: kind, authorID: authorID,
                    monthlyDay: day, start: PaymentDay(start, in: calendar), timeZoneID: calendar.timeZone.identifier)
    }
}

extension RecurringPayment.Frequency {
    var title: LocalizedStringKey {
        switch self {
        case .weekly: "Каждую неделю"
        case .monthly: "Каждый месяц"
        case .yearly: "Каждый год"
        }
    }
}
