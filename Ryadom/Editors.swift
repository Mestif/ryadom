import SwiftUI
import UserNotifications

struct EntryEditor: View {
    @Environment(\.appPalette) private var palette
    @Environment(FamilyStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @AppStorage(EntryCategoryOrder.preferenceKey) private var sortsCategoriesByFrequency = true
    /// Category tiles widen with the text: three or four in a row, two at AX1, one at the largest sizes.
    @ScaledMetric(relativeTo: .caption) private var categoryTileWidth: CGFloat = 88
    @FocusState private var amountFocused: Bool
    @State private var amount: String
    @State private var categoryID: String?
    @State private var categoryOrder: EntryCategoryOrder?
    @State private var newKind: EntryKind = .expense
    @State private var date: Date
    @State private var note: String
    @State private var selectedCurrency: Currency?
    @State private var selectedAccountID: UUID?
    @State private var selectedDestinationID: UUID?
    @State private var receivedAmount: String
    @State private var fetchedRates: ExchangeRateTable?
    @State private var loadingDay: String?
    @State private var confirmDelete = false
    @State private var showCategoryEditor = false
    @State private var editingCategory: ExpenseCategory?
    @State private var recurringDraft: RecurringPayment?
    @State private var saveFailed = false
    @State private var draftID = UUID()
    private let entry: LedgerEntry?
    private let payment: IncomingPayment?

    init(entry: LedgerEntry? = nil, payment: IncomingPayment? = nil, initialKind: EntryKind = .expense,
         importedDestinationID: UUID? = nil, importedReceivedCents: Int64? = nil) {
        self.entry = entry
        self.payment = payment
        let cents = payment?.cents ?? entry?.cents
        _amount = State(initialValue: cents.map { moneyInput($0) } ?? "")
        let suggestedCategory = entry?.categoryID ?? payment?.suggestedCategoryID ?? payment?.suggestion.rawValue
        let initialType = entry?.kind ?? payment?.recurring?.kind ?? initialKind
        // An income keeps its category, built-in or the family's own (a UUID); anything else is «Прочие доходы».
        _categoryID = State(initialValue: suggestedCategory.map { id in
            initialType == .income && IncomeCategory(rawValue: id) == nil && UUID(uuidString: id) == nil
                ? IncomeCategory.other.rawValue : id
        })
        _date = State(initialValue: entry?.date ?? payment?.date ?? .now)
        _note = State(initialValue: entry?.note ?? payment?.recurring?.note ?? payment?.merchant ?? "")
        _newKind = State(initialValue: initialKind)
        _selectedAccountID = State(initialValue: entry?.accountID)
        _selectedDestinationID = State(initialValue: entry?.transfer?.destinationID ?? importedDestinationID)
        let receivedCents = entry?.transfer?.cents ?? importedReceivedCents
        _receivedAmount = State(initialValue: receivedCents.map { moneyInput($0) } ?? "")
    }

    private var title: LocalizedStringKey {
        if payment != nil { return "Проверить платёж" }
        if let entry { return entry.kind.title }
        if kind == .transfer { return "Новый перевод" }
        return kind == .income ? "Новый доход" : "Новый расход"
    }

    private var kind: EntryKind {
        entry?.kind ?? payment?.recurring?.kind ?? newKind
    }

    private var isNewEntry: Bool { entry == nil && payment == nil }
    private var addsEntry: Bool { isNewEntry && kind != .transfer }

    private var availableCategories: [ExpenseCategory] {
        kind == .income ? store.visibleIncomeCategories : store.visibleExpenseCategories
    }

    private func captureCategoryOrder() {
        guard isNewEntry, categoryOrder == nil else { return }
        categoryOrder = EntryCategoryOrder(categories: availableCategories, entries: store.data.entries,
                                           kind: kind == .income ? .income : .expense, byFrequency: sortsCategoriesByFrequency)
    }

    private var selectedCategoryID: String? {
        if let categoryID, entry != nil || payment != nil || !store.isExpenseCategoryHidden(categoryID) {
            return categoryID
        }
        return nil
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let payment {
                        Label(payment.displaySource, systemImage: "tray").font(.subheadline)
                    }
                    if entry == nil, payment == nil, kind != .income, canStartTransfer || kind == .transfer {
                        if dynamicTypeSize.isAccessibilitySize {
                            kindPicker.pickerStyle(.menu)
                        } else {
                            kindPicker.pickerStyle(.segmented)
                        }
                    }
                    if kind == .transfer {
                        if store.usesAccounts { transferFields }
                    } else {
                        amountField
                        if store.usesAccounts { accountField }
                        categories
                    }
                    VStack(spacing: 0) {
                        DatePicker("Дата", selection: $date, displayedComponents: .date)
                            .environment(\.locale, .autoupdatingCurrent)
                            .accessibilityIdentifier("entry-date")
                            .padding(12)
                        Divider().padding(.horizontal, 12)
                        TextField("Комментарий", text: $note).padding(12).accessibilityIdentifier("entry-note")
                    }
                    .modifier(Card())
                    if let details = entry?.importedDetails, details.hasRows {
                        DisclosureGroup("Исходные данные") { ImportedFinanceDetailsRows(details: details) }
                            .padding(12)
                            .modifier(Card())
                            .accessibilityIdentifier("imported-entry-details")
                    }
                    if payment?.recurring == nil, kind != .transfer, kind != .income || store.includesIncome {
                        Button {
                            amountFocused = false
                            let category = selectedCategoryID.map { id in
                                if kind == .income { return store.isIncomeCategory(id) ? id : IncomeCategory.other.rawValue }
                                return store.category(for: id).id
                            }
                            recurringDraft = .draft(cents: parseMoney(amount) ?? 0, currency: currency,
                                categoryID: category ?? "", note: note, kind: kind,
                                authorID: entry == nil ? store.myMember?.id : entry?.authorID, repeating: date)
                        } label: {
                            Label("Повторять", systemImage: "arrow.clockwise")
                                .frame(minHeight: 44)
                        }
                        .accessibilityIdentifier("make-recurring")
                    }
                    if entry != nil {
                        Button(deleteTitle, role: .destructive) { confirmDelete = true }
                            .frame(minHeight: 44)
                            .accessibilityIdentifier("delete-entry")
                    }
                }
                .padding(18)
            }
            .accessibilityIdentifier("entry-form-scroll")
            .scrollDismissesKeyboard(.immediately)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if addsEntry { saveBar }
                else if #unavailable(iOS 26.0) { saveBar }
            }
            .background(palette.paper.ignoresSafeArea())
            .foregroundStyle(palette.ink)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { entryToolbar }
            .onAppear(perform: captureCategoryOrder)
            .task { if entry == nil && payment == nil { amountFocused = true } }
            .onChange(of: kind) { _, _ in categoryID = nil }
            .task(id: requestedRateDay) { await loadRates() }
            .sheet(item: $editingCategory) {
                // A deleted category's operations are in «Другое» or «Прочие доходы»; the form follows them.
                CategoryEditor(editing: $0, onDelete: { id in
                    if categoryID == id { categoryID = kind == .income ? IncomeCategory.other.rawValue : Category.other.rawValue }
                })
            }
            .sheet(item: $recurringDraft) { RecurringPaymentEditor($0).presentationDragIndicator(.visible) }
            .sheet(isPresented: $showCategoryEditor) {
                CategoryEditor(kind: kind == .income ? .income : .expense, onSave: { categoryID = $0 })
                    .presentationDragIndicator(.visible)
            }
            .alert("Не удалось сохранить операцию", isPresented: $saveFailed) {
                Button("Готово", role: .cancel) {}
            }
            .confirmationDialog(deleteQuestion, isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Удалить", role: .destructive) {
                    if let entry { store.offerUndo(store.deleteEntry(entry.id)) }
                    dismiss()
                }
                .accessibilityIdentifier("confirm-delete-entry")
            }
        }
    }

    private var kindPicker: some View {
        Picker("Тип операции", selection: $newKind) {
            Text("Расход").tag(EntryKind.expense)
            if canStartTransfer || kind == .transfer { Text("Перевод").tag(EntryKind.transfer) }
        }
        .accessibilityIdentifier("entry-kind")
    }

    private var canStartTransfer: Bool { store.usesAccounts && store.activeAccounts.count >= 2 }

    private var accountID: UUID? {
        if let selectedAccountID { return selectedAccountID }
        if let entry { return entry.accountID }
        return store.primaryAccount?.id
    }

    private var account: FinanceAccount? { store.accounts.first { $0.id == accountID } }
    private var destination: FinanceAccount? { store.accounts.first { $0.id == selectedDestinationID } }

    private var sourceSelection: Binding<UUID?> {
        Binding(get: { accountID }, set: { id in
            selectedAccountID = id
            if entry == nil { selectedCurrency = nil }
            if selectedDestinationID == id { selectedDestinationID = nil }
        })
    }

    private var sourceOptions: [FinanceAccount] {
        store.accounts.filter { !$0.isArchived || $0.id == accountID }
    }

    private var accountField: some View {
        EntryAccountPicker(title: "Счёт", accounts: sourceOptions, selection: sourceSelection)
            .pickerStyle(.menu)
            .padding(12).frame(maxWidth: .infinity, alignment: .leading).modifier(Card())
            .accessibilityIdentifier("entry-account")
    }

    private var transferFields: some View {
        VStack(alignment: .leading, spacing: 12) {
            EntryAccountPicker(title: "Со счёта", accounts: sourceOptions, selection: sourceSelection)
                .pickerStyle(.menu)
                .accessibilityIdentifier("transfer-source")
            HStack {
                TextField(moneyInput(), text: $amount)
                    .keyboardType(.decimalPad)
                    .focused($amountFocused)
                    .accessibilityLabel("Сумма списания")
                    .accessibilityIdentifier("entry-amount")
                if account != nil { Text(currency.rawValue).foregroundStyle(palette.muted) }
            }
            Divider()
            EntryAccountPicker(title: "На счёт", accounts: store.accounts.filter {
                $0.id != accountID && (!$0.isArchived || $0.id == selectedDestinationID)
            }, selection: $selectedDestinationID)
            .pickerStyle(.menu)
            .accessibilityIdentifier("transfer-destination")
            HStack {
                TextField(moneyInput(), text: $receivedAmount)
                    .keyboardType(.decimalPad)
                    .accessibilityLabel("Сумма зачисления")
                    .accessibilityIdentifier("transfer-received")
                if let receivingCurrency { Text(receivingCurrency.rawValue).foregroundStyle(palette.muted) }
            }
        }
        .padding(12)
        .modifier(Card())
    }

    private var deleteTitle: LocalizedStringKey {
        switch kind {
        case .expense: "Удалить расход"
        case .income: "Удалить доход"
        case .transfer: "Удалить перевод"
        }
    }

    private var deleteQuestion: LocalizedStringKey {
        switch kind {
        case .expense: "Удалить расход?"
        case .income: "Удалить доход?"
        case .transfer: "Удалить перевод?"
        }
    }

    private var amountField: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                TextField(moneyInput(), text: $amount)
                    .font(.system(.largeTitle, design: .serif).weight(.medium))
                    .monospacedDigit()
                    .keyboardType(.decimalPad)
                    .focused($amountFocused)
                    .accessibilityLabel("Сумма")
                    .accessibilityIdentifier("entry-amount")
                if store.usesMultipleCurrencies && payment == nil {
                    Menu {
                        Picker("Валюта расхода", selection: Binding(
                            get: { currency },
                            set: { selectedCurrency = $0 }
                        )) {
                            ForEach(Currency.allCases) { option in
                                Text(verbatim: "\(option.rawValue) · \(option.title)").tag(option)
                            }
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Text(currency.rawValue).font(.subheadline.weight(.semibold))
                            Image(systemName: "chevron.down").font(.caption2.weight(.semibold)).accessibilityHidden(true)
                        }
                        .padding(.horizontal, 8)
                        .frame(minHeight: 44)
                        .background(palette.selection, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Валюта расхода")
                    .accessibilityValue(currency.rawValue)
                    .accessibilityIdentifier("entry-currency")
                } else {
                    Text(currency.rawValue).font(.subheadline.weight(.semibold)).foregroundStyle(palette.muted)
                }
            }
            if let day = requestedRateDay {
                if let cents = parseMoney(amount),
                   let converted = applicableRates?.convert(cents, from: currency, to: store.currency) {
                    Text(verbatim: "≈ \(money(converted, in: store.currency))")
                        .font(.subheadline.weight(.semibold)).monospacedDigit()
                        .accessibilityIdentifier("entry-conversion")
                } else if loadingDay == day {
                    ProgressView("Загрузка курса…").font(.caption)
                } else if applicableRates?.convert(100, from: currency, to: store.currency) == nil {
                    Text(kind == .income ? "Курс пока недоступен. Доход можно сохранить." : "Курс пока недоступен. Расход можно сохранить.")
                        .font(.caption).foregroundStyle(palette.muted)
                }
            }
        }
        .padding(15)
        .modifier(Card())
    }

    private var categories: some View {
        let header = dynamicTypeSize.stack(spacing: 0)
        let options = isNewEntry ? categoryOrder?.applying(to: availableCategories) ?? [] : availableCategories
        let needsCategory = addsEntry && enteredCents != nil && selectedCategoryID == nil
        return VStack(alignment: .leading, spacing: 8) {
            header {
                Text(needsCategory ? "Выберите категорию" : "Категория")
                    .font(.headline)
                    .foregroundStyle(needsCategory ? palette.action : palette.ink)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier(needsCategory ? "entry-category-required" : "entry-category-heading")
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button {
                    amountFocused = false
                    showCategoryEditor = true
                } label: {
                    Label("Новая категория", systemImage: "plus")
                        .font(.subheadline.weight(.semibold))
                        .multilineTextAlignment(dynamicTypeSize.isAccessibilitySize ? .leading : .trailing)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityIdentifier("new-category")
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: min(categoryTileWidth, 300)), spacing: 8)], spacing: 8) {
                ForEach(options) { option in
                    let isSelected = selectedCategoryID == option.id
                    Button {
                        if categoryID != option.id { Haptics.play(.selection) }
                        categoryID = option.id
                        amountFocused = false
                    } label: {
                        VStack(spacing: 5) {
                            Image(systemName: option.displayIcon).font(.body.weight(.medium)).accessibilityHidden(true)
                            Text(option.title)
                                .font(.caption.weight(.semibold))
                                .multilineTextAlignment(.center)
                                .lineLimit(3)
                        }
                        .padding(.horizontal, 4)
                        .padding(.vertical, 7)
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .background(isSelected ? palette.selection : option.style.tint(in: palette), in: RoundedRectangle(cornerRadius: 13))
                        .overlay {
                            if isSelected { RoundedRectangle(cornerRadius: 13).strokeBorder(palette.action, lineWidth: 1.5) }
                        }
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button {
                            amountFocused = false
                            editingCategory = option
                        } label: {
                            Label("Изменить категорию", systemImage: "pencil")
                        }
                    }
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                    .accessibilityActions {
                        Button("Изменить категорию") { editingCategory = option }
                    }
                    .accessibilityIdentifier("category-\(option.id)")
                }
            }
            .overlay {
                if needsCategory, !options.isEmpty {
                    RoundedRectangle(cornerRadius: 16)
                        .strokeBorder(palette.action.opacity(0.35), lineWidth: 1)
                        .padding(-4)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
        }
    }

    @ToolbarContentBuilder
    private var entryToolbar: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            if #available(iOS 26.0, *) {
                Button { dismiss() } label: { Label("Отмена", systemImage: "xmark") }
            } else {
                Button("Отмена") { dismiss() }
            }
        }
        if #available(iOS 26.0, *) {
            ToolbarItem(placement: .confirmationAction) {
                saveCheckmark.buttonStyle(.glassProminent).tint(palette.action)
            }
        } else if addsEntry {
            ToolbarItem(placement: .confirmationAction) {
                saveCheckmark.tint(palette.action)
            }
        }
    }

    private var saveCheckmark: some View {
        Button(action: save) {
            Label(saveTitle, systemImage: "checkmark")
                .labelStyle(.iconOnly)
                .foregroundStyle(checkmarkColor)
        }
        .disabled(!canSave)
        .accessibilityIdentifier("save-entry")
    }

    private var checkmarkColor: Color {
        if #available(iOS 26.0, *) { return canSave ? palette.onAction : palette.muted }
        return canSave ? palette.action : palette.muted
    }

    private var saveBar: some View {
        Button(action: save) {
            Text(addsEntry ? addTitle : saveTitle)
                .font(.headline)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, minHeight: addsEntry ? 52 : 48)
                .foregroundStyle(canSave ? palette.onAction : palette.muted)
                .background(canSave ? palette.action : palette.card, in: Capsule())
        }
        .buttonStyle(.plain).disabled(!canSave)
        .accessibilityIdentifier(addsEntry ? "add-entry" : "save-entry")
        .padding(.horizontal, 18).padding(.vertical, 9).background(palette.paper)
    }

    private var addTitle: LocalizedStringKey { kind == .income ? "Добавить доход" : "Добавить" }

    private var maximumCents: Int64 {
        entry?.importedDetails != nil ? FinanceHistoryArchive.maximumCents : 999_999_999
    }

    private var enteredCents: Int64? { parseMoney(amount, maximumCents: maximumCents) }

    private var canSave: Bool {
        guard enteredCents != nil else { return false }
        if kind == .income, entry == nil, payment == nil, !store.includesIncome { return false }
        if kind != .transfer { return selectedCategoryID != nil }
        return store.usesAccounts && account != nil && destination != nil &&
            accountID != selectedDestinationID && parseMoney(receivedAmount, maximumCents: maximumCents) != nil
    }
    private var saveTitle: LocalizedStringKey {
        if payment == nil { return "Сохранить" }
        return kind == .income ? "Подтвердить доход" : "Подтвердить расход"
    }
    private var currency: Currency {
        if kind == .transfer {
            if let entry, entry.accountID == accountID { return entry.displayCurrency }
            return account?.currency ?? store.currency
        }
        return payment?.currency ?? selectedCurrency ?? entry?.displayCurrency
            ?? (store.usesAccounts ? account?.currency : nil) ?? store.currency
    }

    private var receivingCurrency: Currency? {
        guard let destination else { return nil }
        if let transfer = entry?.transfer, transfer.destinationID == destination.id { return transfer.currency }
        return destination.currency
    }
    private var rateDay: String {
        if let entry, date == entry.date { return entry.exchangeDay }
        return ExchangeRateTable.dayKey(for: date)
    }

    private var requestedRateDay: String? {
        kind != .transfer && currency != store.currency ? rateDay : nil
    }

    private var applicableRates: ExchangeRateTable? {
        let saved = store.exchangeRates(for: rateDay) ?? entry?.exchangeRates.flatMap { $0.day == rateDay ? $0 : nil }
        guard let fetchedRates, fetchedRates.day == rateDay else { return saved }
        return saved?.fillingMissingQuotes(from: fetchedRates) ?? fetchedRates
    }

    @MainActor private func loadRates() async {
        guard let day = requestedRateDay else {
            loadingDay = nil
            return
        }
        if applicableRates?.convert(100, from: currency, to: store.currency) != nil {
            loadingDay = nil
            return
        }
        loadingDay = day
        let rates = try? await ExchangeRateService.shared.table(for: day)
        guard !Task.isCancelled else { return }
        fetchedRates = rates
        loadingDay = nil
    }

    private func save() {
        guard canSave, let cents = enteredCents else { return }
        var transfer: AccountTransfer?
        if kind == .transfer, let destination, let receivingCurrency,
           let received = parseMoney(receivedAmount, maximumCents: maximumCents) {
            transfer = AccountTransfer(destinationID: destination.id, cents: received, currency: receivingCurrency)
        }
        let updated = LedgerEntry(
            id: entry?.id ?? draftID,
            cents: cents,
            kind: kind,
            categoryID: selectedCategoryID.map { store.category(for: $0).id } ?? Category.other.rawValue,
            date: date,
            note: note.cleaned,
            currency: currency,
            rateDay: rateDay,
            exchangeRates: kind == .transfer ? nil : applicableRates,
            accountID: store.usesAccounts ? accountID : nil,
            transfer: transfer
        )
        if store.save(updated, confirming: payment?.id) {
            Haptics.play(.success)
            dismiss()
        } else {
            saveFailed = true
        }
    }
}

struct BudgetEditor: View {
    @Environment(\.appPalette) private var palette
    @Environment(FamilyStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @FocusState private var amountFocused: Bool
    @State private var amount = ""
    @State private var confirmRemove = false
    let month: Date

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        TextField(moneyInput(), text: $amount)
                            .keyboardType(.decimalPad)
                            .focused($amountFocused)
                            .accessibilityLabel("Сумма бюджета")
                            .accessibilityIdentifier("budget-amount")
                        Text(store.currency.rawValue).foregroundStyle(palette.muted)
                    }
                } header: {
                    Text(month.formatted(.dateTime.month(.wide).year().locale(appLocale)))
                }
                if store.budget(for: month) != nil {
                    Button("Убрать бюджет", role: .destructive) {
                        confirmRemove = true
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(palette.paper.ignoresSafeArea())
            .navigationTitle("Бюджет месяца")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Сохранить") {
                        guard let cents = parseMoney(amount) else { return }
                        store.setBudget(cents, for: month)
                        dismiss()
                    }
                    .accessibilityIdentifier("save-budget")
                    .disabled(parseMoney(amount) == nil)
                }
            }
            .task {
                if let budget = store.budget(for: month) { amount = moneyInput(budget) }
                amountFocused = true
            }
            .confirmationDialog("Убрать бюджет на этот месяц?", isPresented: $confirmRemove, titleVisibility: .visible) {
                Button("Убрать бюджет", role: .destructive) {
                    store.setBudget(nil, for: month)
                    dismiss()
                }
            }
        }
    }
}

struct ListEditor: View {
    @Environment(\.appPalette) private var palette
    @Environment(FamilyStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @FocusState private var nameFocused: Bool
    @State private var name: String
    @State private var icon: String
    @State private var color: ListColor
    @ScaledMetric(relativeTo: .body) private var swatchSize: CGFloat = 36
    private let list: ShoppingList?
    let onSave: (UUID) -> Void

    init(list: ShoppingList? = nil, onSave: @escaping (UUID) -> Void) {
        self.list = list
        self.onSave = onSave
        _name = State(initialValue: list?.name ?? "")
        _icon = State(initialValue: list?.displayIcon ?? ShoppingList.newListIcon)
        _color = State(initialValue: list?.displayColor ?? .peach)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 18) {
                    HStack(spacing: 10) {
                        SymbolTile(symbol: icon, color: color.tile(in: palette), size: 44)
                        TextField("Название", text: $name)
                            .focused($nameFocused)
                            .submitLabel(.done)
                            .onSubmit { nameFocused = false }
                            .accessibilityIdentifier("list-name")
                    }
                    .padding(10)
                    .modifier(Card())
                    colorPicker
                    IconPicker(selection: $icon, identifierPrefix: "list") { nameFocused = false }
                }
                .padding(18)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(palette.paper.ignoresSafeArea())
            .foregroundStyle(palette.ink)
            .navigationTitle(list == nil ? "Новый список" : "Изменить список")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(list == nil ? "Создать" : "Сохранить") {
                        let title = name.cleaned
                        guard !title.isEmpty else { return }
                        if let list {
                            store.editList(list.id, name: title, icon: icon, color: color)
                            onSave(list.id)
                        } else {
                            onSave(store.addList(title, icon: icon, color: color))
                        }
                        dismiss()
                    }
                    .disabled(name.cleaned.isEmpty)
                    .accessibilityIdentifier("save-list")
                }
            }
        }
    }
}

extension ListEditor {
    /// The list card's colour: six calm swatches, the chosen one ringed and ticked.
    fileprivate var colorPicker: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Цвет")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            let swatch = min(swatchSize, 57)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: swatch + 8), spacing: 8)], spacing: 8) {
                ForEach(ListColor.allCases) { option in
                    let selected = color == option
                    Button {
                        color = option
                        nameFocused = false
                    } label: {
                        Circle()
                            .fill(option.tile(in: palette))
                            .overlay { Circle().strokeBorder(option.accent(in: palette), lineWidth: 2) }
                            .overlay {
                                if selected {
                                    Image(systemName: "checkmark")
                                        .font(.system(size: swatch * 0.4, weight: .bold))
                                        .foregroundStyle(palette.ink)
                                }
                            }
                            .frame(width: swatch, height: swatch)
                            .padding(3)
                            .overlay {
                                if selected { Circle().strokeBorder(palette.action, lineWidth: 2) }
                            }
                            .frame(maxWidth: .infinity, minHeight: swatch + 8)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(option.name)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                    .accessibilityIdentifier("list-color-\(option.rawValue)")
                }
            }
        }
    }
}

struct ListNoteEditor: View {
    @Environment(\.appPalette) private var palette
    @Environment(FamilyStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @FocusState private var noteFocused: Bool
    @State private var text: String
    @State private var confirmDelete = false
    @State private var saveFailed = false
    let listID: UUID
    let note: ShoppingNote?

    init(listID: UUID, note: ShoppingNote?) {
        self.listID = listID
        self.note = note
        _text = State(initialValue: note?.text ?? "")
    }

    var body: some View {
        NavigationStack {
            TextEditor(text: $text)
                .focused($noteFocused)
                .scrollContentBackground(.hidden)
                .foregroundStyle(palette.ink)
                .overlay(alignment: .topLeading) {
                    if text.isEmpty {
                        Text("Что важно запомнить?")
                            .foregroundStyle(palette.muted)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 8)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                }
                .padding(14)
                .background(palette.paper.ignoresSafeArea())
                .accessibilityLabel("Текст заметки")
                .accessibilityIdentifier("list-note")
                .navigationTitle(note == nil ? "Новая заметка" : "Заметка")
                .navigationBarTitleDisplayMode(.inline)
                .task { if note == nil { noteFocused = true } }
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Сохранить") { save(replacing: note) }
                            .disabled(text.cleaned.isEmpty)
                            .accessibilityIdentifier("save-note")
                    }
                    if note != nil {
                        ToolbarItem(placement: .bottomBar) {
                            Button(role: .destructive) {
                                confirmDelete = true
                            } label: {
                                Label("Удалить заметку", systemImage: "trash")
                            }
                            .accessibilityIdentifier("delete-note")
                        }
                    }
                }
                .alert("Удалить заметку?", isPresented: $confirmDelete) {
                    Button("Удалить", role: .destructive) {
                        if let note { store.offerUndo(store.deleteNote(note.id, from: listID)) }
                        dismiss()
                    }
                    Button("Отмена", role: .cancel) {}
                }
                .alert("Не удалось сохранить заметку", isPresented: $saveFailed) {
                    if note != nil && store.list(listID) != nil {
                        Button("Сохранить копию") { save(replacing: nil) }
                    }
                    Button("Вернуться", role: .cancel) {}
                } message: {
                    Text("Список или заметка изменились, пока редактор был открыт.")
                }
        }
        .interactiveDismissDisabled(text.cleaned != (note?.text.cleaned ?? ""))
    }

    private func save(replacing original: ShoppingNote?) {
        if store.saveNote(text, replacing: original, in: listID) {
            dismiss()
        } else {
            saveFailed = true
        }
    }
}

struct InboxPage: View {
    @Environment(\.appPalette) private var palette
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(FamilyStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var selectedPayment: IncomingPayment?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if store.inbox.isEmpty {
                        EmptyNotice(title: "Всё разобрано", message: "Платежей на проверку нет.", symbol: "tray")
                    }
                    // At accessibility sizes the tile steps aside, the amount goes under the shop and the buttons stack.
                    let row = dynamicTypeSize.stack(spacing: dynamicTypeSize.isAccessibilitySize ? 4 : 10, rowAlignment: .top)
                    let actions = dynamicTypeSize.stack(spacing: dynamicTypeSize.isAccessibilitySize ? 4 : 12)
                    ForEach(store.inbox) { payment in
                        VStack(alignment: .leading, spacing: 12) {
                            row {
                                SymbolTile(symbol: "creditcard", color: palette.lilac)
                                    .hiddenAtAccessibilitySizes()
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(payment.merchant).font(.headline)
                                    Text("\(payment.displaySource) · \(calendarLabel(payment.date))")
                                        .font(.caption).foregroundStyle(palette.muted)
                                }
                                Spacer(minLength: 3)
                                Text(money(payment.cents, in: payment.currency)).font(.subheadline.weight(.semibold)).monospacedDigit()
                                    .amountOnOneLine()
                            }
                            actions {
                                ActionPill(title: "Разобрать") { selectedPayment = payment }
                                    .accessibilityIdentifier("review-payment")
                                Button("Пропустить") { store.ignore(payment.id) }
                                    .font(.subheadline.weight(.semibold)).frame(minHeight: 44)
                                    .accessibilityIdentifier("skip-payment")
                            }
                        }
                        .padding(14).modifier(Card())
                        .transition(.opacity.combined(with: .scale(scale: 0.97)))
                    }
                }
                .padding(18)
                // A sorted payment fades out and the rest close up, so the count visibly goes down.
                .animation(reduceMotion ? nil : .smooth(duration: 0.3), value: store.inbox.map(\.id))
            }
            .background(palette.paper.ignoresSafeArea())
            .foregroundStyle(palette.ink)
            .navigationTitle("Входящие")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                // The same count as on «Сегодня»; it rolls down as payments are sorted.
                ToolbarItem(placement: .principal) {
                    HStack(spacing: 8) {
                        Text("Входящие").font(.headline)
                        if !store.inbox.isEmpty {
                            Text(store.inbox.count.formatted())
                                .font(.caption.weight(.bold))
                                .monospacedDigit()
                                .contentTransition(.numericText(value: Double(store.inbox.count)))
                                .foregroundStyle(palette.onAction)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 4)
                                .frame(minWidth: 26)
                                .background(palette.action, in: Capsule())
                                .transition(.scale(scale: 0.6).combined(with: .opacity))
                                .accessibilityHidden(true)
                        }
                    }
                    .animation(reduceMotion ? nil : .smooth(duration: 0.4), value: store.inbox.count)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(store.inbox.isEmpty ? Text("Входящие") : Text("Входящие: \(store.inbox.count)"))
                    .accessibilityAddTraits(.isHeader)
                }
                ToolbarItem(placement: .confirmationAction) { Button("Готово") { dismiss() } }
            }
            .sheet(item: $selectedPayment) { EntryEditor(payment: $0).presentationDragIndicator(.visible) }
        }
    }
}

struct EventEditor: View {
    private enum ReminderTiming: Hashable {
        case none, relative(Int), exact

        var minutes: Int? {
            if case .relative(let minutes) = self { return minutes }
            return nil
        }
    }

    @Environment(\.appPalette) private var palette
    @Environment(FamilyStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var title: String
    @State private var date: Date
    private enum Assignee: Hashable {
        case family, legacy, member(UUID)
    }

    @State private var assignee: Assignee
    @State private var newMemberName = ""
    @State private var addingMember = false
    @State private var reminder: ReminderTiming
    @State private var notificationAt: Date?
    @State private var comment: String
    @State private var saving = false
    /// Notifications are turned off for the app in the iPhone settings: said in the form, not after saving.
    @State private var notificationsDenied = false
    @State private var confirmDelete = false
    @State private var allDay: Bool
    @State private var frequency: EventRecurrence.Frequency?
    @State private var weekdays: Set<Int>
    @AppStorage(EventRecurrenceSetting.enabledKey) private var recurrenceEnabled = true
    @AppStorage(AllDayReminder.minutesKey) private var allDayMinutes = AllDayReminder.defaultMinutes
    @Environment(\.openURL) private var openURL
    private let event: FamilyEvent?

    init(event: FamilyEvent?, day: Date? = nil, defaultMemberID: UUID? = nil) {
        self.event = event
        _title = State(initialValue: event?.title ?? "")
        _date = State(initialValue: event?.date ?? Self.suggestedDate(on: day))
        if let id = event?.memberID ?? (event == nil ? defaultMemberID : nil) {
            _assignee = State(initialValue: .member(id))
        } else {
            _assignee = State(initialValue: event.map { $0.person == "Вся семья" ? .family : .legacy } ?? .family)
        }
        _reminder = State(initialValue: event?.notificationAt != nil ? .exact : event?.reminderMinutes.map(ReminderTiming.relative) ?? .none)
        _notificationAt = State(initialValue: event?.notificationAt)
        _comment = State(initialValue: event?.comment ?? "")
        _allDay = State(initialValue: event?.isAllDay ?? false)
        _frequency = State(initialValue: event?.recurrence?.frequency)
        let start = event?.date ?? Self.suggestedDate(on: day)
        _weekdays = State(initialValue: event?.recurrence.map { $0.days() } ?? [Calendar.current.component(.weekday, from: start)])
    }

    /// «Повторять»: shown while the setting is on, and always for a reminder that already repeats so it can be
    /// switched off; never for a time a series left in «Прошедшие».
    private var showsRecurrence: Bool {
        event?.seriesID == nil && (recurrenceEnabled || event?.recurrence != nil)
    }

    private var allDayTime: String {
        let calendar = Calendar.current
        let time = calendar.date(bySettingHour: allDayMinutes / 60, minute: allDayMinutes % 60, second: 0, of: .now) ?? .now
        return clock(time)
    }

    private static func suggestedDate(on day: Date?) -> Date {
        let suggested = Date.now.addingTimeInterval(3600)
        guard let day else { return suggested }
        let calendar = Calendar.current
        return calendar.date(
            bySettingHour: calendar.component(.hour, from: suggested),
            minute: calendar.component(.minute, from: suggested),
            second: 0,
            of: day
        ) ?? day
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Название", text: $title).accessibilityIdentifier("event-title")
                    Toggle("Весь день", isOn: $allDay)
                        .accessibilityIdentifier("event-all-day")
                        .onChange(of: allDay) { _, isAllDay in
                            // A whole day has no moment to notify before: in the morning of it, or of the day before.
                            if isAllDay, reminder != .none, reminder != .relative(1440) { reminder = .relative(0) }
                        }
                    DatePicker("Когда", selection: $date, displayedComponents: allDay ? [.date] : [.date, .hourAndMinute])
                        .accessibilityIdentifier("event-date")
                    if showsRecurrence { recurrencePicker }
                    Picker("Кто", selection: $assignee) {
                        Text("Вся семья").tag(Assignee.family)
                        if let event, event.memberID == nil, event.person != "Вся семья" {
                            Text(store.personLabel(for: event)).tag(Assignee.legacy)
                        }
                        if let id = event?.memberID, !store.selectableMembers.contains(where: { $0.id == id }), let event {
                            Text(event.person).tag(Assignee.member(id))
                        }
                        ForEach(store.selectableMembers) { member in
                            Text(store.memberLabel(member.id) ?? member.name).tag(Assignee.member(member.id))
                        }
                    }
                    .listPickerAtAccessibilitySizes()
                    .accessibilityIdentifier("event-assignee")
                    Button {
                        newMemberName = ""
                        addingMember = true
                    } label: {
                        Label("Добавить участника", systemImage: "person.badge.plus")
                    }
                    .accessibilityIdentifier("add-family-member")
                    if let authorID = event?.authorID { RecordAuthor(id: authorID) }
                    TextField("Комментарий", text: $comment, axis: .vertical)
                        .lineLimit(2...5)
                        .accessibilityIdentifier("event-comment")
                } header: {
                    Text("Напоминание").font(.headline).headingTypeSize()
                }
                if event?.completedAt == nil {
                    Section {
                        // At accessibility sizes a menu cuts «Без уведомления» short; the choices are listed instead.
                        Group {
                            if allDay {
                                if dynamicTypeSize.isAccessibilitySize { allDayReminderPicker.pickerStyle(.inline) } else { allDayReminderPicker }
                            } else if dynamicTypeSize.isAccessibilitySize {
                                reminderPicker.pickerStyle(.inline)
                            } else {
                                reminderPicker
                            }
                        }
                        .onChange(of: reminder) { _, timing in
                            if timing == .exact, notificationAt == nil { notificationAt = date }
                        }
                        if reminder == .exact, !allDay {
                            DatePicker("Уведомить", selection: Binding(
                                get: { notificationAt ?? date },
                                set: { notificationAt = $0 }
                            ))
                            .accessibilityIdentifier("event-notification-date")
                        }
                        notificationHint
                    } header: {
                        Text("Уведомление на этом \(DeviceName.current)").font(.headline).headingTypeSize()
                    }
                }
                if let event {
                    if let date = event.completedAt {
                        ReminderCompletionLabel(date: date, memberID: event.completedByID)
                    } else {
                        Button("Отметить выполненным") {
                            store.completeEvent(event.id)
                            Haptics.play(.success)
                            dismiss()
                        }
                        .disabled(saving)
                    }
                    Button("Удалить напоминание", role: .destructive) { confirmDelete = true }
                        .disabled(saving)
                }
            }
            .scrollContentBackground(.hidden)
            .background(palette.paper.ignoresSafeArea())
            .navigationTitle(event == nil ? "Новое напоминание" : "Напоминание")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() }.disabled(saving) }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Сохранить") { Task { await save() } }
                        .accessibilityIdentifier("save-event").disabled(title.cleaned.isEmpty || saving)
                }
            }
            .interactiveDismissDisabled(saving)
            .task {
                notificationsDenied = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus == .denied
            }
            .alert("Новый участник", isPresented: $addingMember) {
                TextField("Имя участника", text: $newMemberName)
                    .accessibilityIdentifier("family-member-name")
                Button("Добавить участника") {
                    if let member = store.addMember(named: newMemberName) { assignee = .member(member.id) }
                }
                .disabled(newMemberName.cleaned.isEmpty)
                Button("Отмена", role: .cancel) {}
            }
            .confirmationDialog("Удалить напоминание?", isPresented: $confirmDelete, titleVisibility: .visible) {
                if let event, event.recurrence != nil {
                    // A repeating one: this time only, the series moving on, or the whole series.
                    Button("Только это", role: .destructive) {
                        store.offerUndo(store.skipOccurrence(event.id))
                        dismiss()
                    }
                    .accessibilityIdentifier("delete-occurrence")
                    Button("Все повторы", role: .destructive) {
                        store.offerUndo(store.deleteSeries(event.id))
                        dismiss()
                    }
                    .accessibilityIdentifier("delete-series")
                } else {
                    Button("Удалить", role: .destructive) {
                        if let event { store.offerUndo(store.deleteEvent(event.id)) }
                        dismiss()
                    }
                }
            }
        }
    }

    /// The event as it would be saved now, for the line under the choice.
    private var draft: FamilyEvent {
        FamilyEvent(title: title, date: savedDate, person: "", reminderMinutes: reminder.minutes,
                    notificationAt: reminder == .exact && !allDay ? notificationAt ?? date : nil, allDay: allDay ? true : nil)
    }

    /// An all-day one is kept at the start of its day.
    private var savedDate: Date { allDay ? Calendar.current.startOfDay(for: date) : date }

    private var recurrence: EventRecurrence? {
        guard showsRecurrence, let frequency else { return nil }
        let start = savedDate
        let days = frequency == .weekly ? weekdays.sorted() : nil
        return EventRecurrence(frequency: frequency, weekdays: days?.isEmpty == true ? nil : days, start: start)
    }

    @ViewBuilder
    private var recurrencePicker: some View {
        // «Повторять» alone is the button of a regular payment («Make Recurring»); here it names the field.
        Picker("Повторять напоминание", selection: $frequency) {
            Text("Никогда").tag(EventRecurrence.Frequency?.none)
            Text("Каждый день").tag(EventRecurrence.Frequency?.some(.daily))
            Text("Каждую неделю").tag(EventRecurrence.Frequency?.some(.weekly))
            Text("Каждый месяц").tag(EventRecurrence.Frequency?.some(.monthly))
            Text("Каждый год").tag(EventRecurrence.Frequency?.some(.yearly))
        }
        .listPickerAtAccessibilitySizes()
        .accessibilityIdentifier("event-repeat")
        .onChange(of: frequency) { _, chosen in
            // «Каждую неделю» starts on the day of the reminder.
            if chosen == .weekly, weekdays.isEmpty { weekdays = [Calendar.current.component(.weekday, from: date)] }
        }
        if frequency == .weekly { weekdayChooser }
        if let recurrence {
            Label(recurrence.label().capitalizedFirstLetter, systemImage: "repeat")
                .font(.footnote)
                .foregroundStyle(palette.muted)
                .accessibilityIdentifier("event-repeat-summary")
        }
    }

    /// The days of «Каждую неделю», Monday first; at least one stays chosen.
    private var weekdayChooser: some View {
        var calendar = Calendar.current
        calendar.locale = appLocale
        let short = calendar.veryShortStandaloneWeekdaySymbols
        let full = calendar.standaloneWeekdaySymbols
        return HStack(spacing: 6) {
            ForEach([2, 3, 4, 5, 6, 7, 1], id: \.self) { day in
                let chosen = weekdays.contains(day)
                Button {
                    if chosen { if weekdays.count > 1 { weekdays.remove(day) } } else { weekdays.insert(day) }
                } label: {
                    Text(verbatim: short[day - 1])
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(chosen ? palette.action : palette.selection, in: Circle())
                        .foregroundStyle(chosen ? palette.onAction : palette.ink)
                        .contentShape(Circle())
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(Text(verbatim: full[day - 1]))
                .accessibilityAddTraits(chosen ? .isSelected : [])
                .accessibilityIdentifier("event-weekday-\(day)")
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    private var allDayReminderPicker: some View {
        Picker("Когда уведомить", selection: $reminder) {
            Text("Без уведомления").tag(ReminderTiming.none)
            Text("В этот день в \(allDayTime)").tag(ReminderTiming.relative(0))
            Text("За день в \(allDayTime)").tag(ReminderTiming.relative(1440))
        }
    }

    /// Said before saving, under the choice: a time already gone, or notifications turned off for the app.
    @ViewBuilder
    private var notificationHint: some View {
        // Re-read every minute, so a form left open notices the time passing.
        TimelineView(.everyMinute) { context in
            switch draft.notificationPlan(now: context.date) {
            case .atTheReminder:
                hint("Это время уже прошло — уведомим в момент напоминания", symbol: "clock.arrow.circlepath")
            case .passed:
                hint("Время прошло, уведомления не будет", symbol: "clock.badge.xmark")
            case .none, .asChosen:
                EmptyView()
            }
        }
        if notificationsDenied, reminder != .none {
            hint("Уведомления для «Рядом» выключены в настройках iPhone", symbol: "bell.slash")
            Button("Открыть настройки") {
                if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
            }
            .accessibilityIdentifier("event-open-notification-settings")
        }
    }

    private func hint(_ text: LocalizedStringKey, symbol: String) -> some View {
        Label(text, systemImage: symbol)
            .font(.footnote)
            .foregroundStyle(palette.muted)
            .accessibilityIdentifier("event-notification-hint")
    }

    private var reminderPicker: some View {
        Picker("Когда уведомить", selection: $reminder) {
            Text("Без уведомления").tag(ReminderTiming.none)
            Text("Во время события").tag(ReminderTiming.relative(0))
            Text("За 15 минут").tag(ReminderTiming.relative(15))
            Text("За час").tag(ReminderTiming.relative(60))
            Text("За день").tag(ReminderTiming.relative(1440))
            Text("В указанное время").tag(ReminderTiming.exact)
            if let minutes = reminder.minutes, ![0, 15, 60, 1440].contains(minutes) {
                Text("За \(minutes) мин.").tag(ReminderTiming.relative(minutes))
            }
        }
    }

    @MainActor private func save() async {
        saving = true
        defer { saving = false }
        let id = event?.id ?? UUID()
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [id.uuidString])
        let person: String
        let memberID: UUID?
        switch assignee {
        case .family:
            person = "Вся семья"
            memberID = nil
        case .legacy:
            person = event?.person ?? "Вся семья"
            memberID = nil
        case .member(let id):
            person = store.selectableMembers.first { $0.id == id }?.name ?? event?.person ?? ""
            memberID = id
        }
        // A chosen time already gone becomes the moment of the reminder; the form said so before saving.
        let updated = FamilyEvent(
            id: id, title: title.cleaned, date: savedDate, person: person,
            reminderMinutes: reminder.minutes, completedAt: event?.completedAt,
            comment: comment.cleaned.isEmpty ? nil : comment.cleaned,
            notificationAt: reminder == .exact && !allDay ? notificationAt ?? date : nil,
            memberID: memberID,
            recurrence: recurrence,
            seriesID: event?.seriesID,
            allDay: allDay ? true : nil
        ).withNotificationStillAhead()
        // Saved quietly: a notification that cannot be set was announced in the form, never in an alert afterwards.
        // UI tests skip the system permission prompt.
        var notifies = !AppLock.uiTesting
        #if DEBUG
        // Promo demo: the reminder banner shows within the recording, see `PromoDemo.bannerDelay`.
        if PromoDemo.bannerDelay != nil { notifies = true }
        #endif
        if case .asChosen = updated.notificationPlan(), notifies,
           (try? await center.requestAuthorization(options: [.alert, .sound])) == true {
            #if DEBUG
            if let delay = PromoDemo.bannerDelay, let reminder = updated.notification {
                _ = try? await PromoDemo.soon(reminder, after: delay).schedule(using: center)
            } else {
                _ = try? await updated.scheduleNotification(using: center)
            }
            #else
            _ = try? await updated.scheduleNotification(using: center)
            #endif
        }
        store.save(updated)
        dismiss()
    }
}
