import SwiftUI

struct ExpensesPage<Header: View>: View {
    private static var historyAnchor: String { "expense-history" }
    private static func categoryRowID(_ id: String) -> String { "expense-category-\(id)" }

    @Environment(\.appDesign) private var design
    @Environment(\.appPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(FamilyStore.self) private var store
    @AppStorage(CategoryBudget.enabledKey) private var categoryBudgets = false
    @State private var filter: String?
    @State private var historyKind: EntryKind?
    @State private var accountFilter: UUID?
    @State private var expandedCategories = false
    @State private var addingIncome = false
    @State private var limitsRequest: LimitsRequest?
    @State private var historyRevealRequest = 0
    /// Where the chosen category's row sits in the visible page; clearing the choice keeps it there.
    @State private var chosenRowPosition: CGFloat?
    @State private var showAllDates = false
    @State private var query = ""
    @FocusState private var searchFocused: Bool
    let interval: DateInterval
    /// The page's scroll view; `nil` in two columns, where the history scrolls on its own.
    let scroll: ScrollViewProxy?
    /// A wide iPad window: the card and breakdown on the left, the history on the right, each scrolling separately.
    var columns = false
    /// «Все» on «Сегодня»: only the history, from every date, on a page of its own.
    var historyOnly = false
    /// «Добавить расход» in the empty history of a family with no operations yet.
    var newExpense: (() -> Void)? = nil
    var edit: (LedgerEntry) -> Void
    @ViewBuilder var header: () -> Header

    var body: some View {
        let search = OperationSearch(query)
        let visibleEntries = store.history(in: allDates ? nil : interval, categoryID: filter,
                                           accountID: selectedAccount?.id, kind: historyKind, matching: search)
        Group {
            if columns {
                HStack(alignment: .top, spacing: 28) {
                    ScrollView {
                        overview
                            .padding(.top, 6)
                            .padding(.bottom, 22)
                    }
                    .scrollDismissesKeyboard(.automatic)
                    .familyRefresh()
                    .frame(maxWidth: 520)
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("finance-overview-column")
                    ScrollViewReader { proxy in
                        ScrollView {
                            LazyVStack(alignment: .leading, spacing: 0) {
                                history(visibleEntries, search: search)
                            }
                            .padding(.top, 6)
                            .padding(.bottom, 22)
                        }
                        .scrollDismissesKeyboard(.automatic)
                        .onChange(of: historyRevealRequest) { _, _ in reveal(in: proxy) }
                    }
                    .frame(maxWidth: 560)
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("finance-history-column")
                }
                .padding(.horizontal, 22)
                .frame(maxWidth: 1160)
                .frame(maxWidth: .infinity)
            } else {
                // The header, scroll target and operation rows share one lazy stack in the page's scroll view.
                LazyVStack(alignment: .leading, spacing: 0) {
                    if !historyOnly {
                        overview
                            .padding(.bottom, 16)
                    }
                    history(visibleEntries, search: search)
                    // A chosen category may have only a few operations; room under them lets «scroll to the history»
                    // bring the history to the top instead of stopping half-way.
                    if filter != nil {
                        Color.clear
                            .containerRelativeFrame(.vertical)
                            .accessibilityHidden(true)
                    }
                }
                .onChange(of: historyRevealRequest) { _, _ in
                    if let scroll { reveal(in: scroll) }
                }
            }
        }
        .onChange(of: store.includesIncome) { _, enabled in
            if !enabled {
                historyKind = nil
                if let filter, store.isIncomeCategory(filter) { self.filter = nil }
            }
        }
        .onChange(of: store.usesAccounts) { _, enabled in
            if !enabled { accountFilter = nil }
        }
        .sheet(isPresented: $addingIncome) {
            EntryEditor(initialKind: .income).presentationDragIndicator(.visible)
        }
    }

    private var overview: some View {
        VStack(alignment: .leading, spacing: 16) {
            header()
            // The categories belong to the card's period, so they come right under it; on an iPhone 13 Pro
            // their first rows show without scrolling. Charges and account balances follow.
            summary
            if interval.contains(.now), !store.upcomingCharges().isEmpty {
                UpcomingChargesCard()
            }
            if store.usesAccounts {
                AccountBalancesCard(openHistory: openAccountHistory)
            }
            ReportsLink()
            if store.includesIncome { incomeSection }
        }
    }

    @ViewBuilder private func history(_ visibleEntries: [LedgerEntry], search: OperationSearch) -> some View {
        historyHeader(count: visibleEntries.count)
            .id(Self.historyAnchor)
        if store.includesIncome { historyKindPicker }
        if let selectedAccount { accountFilterButton(selectedAccount) }
        searchField
            .padding(.vertical, 16)
        if visibleEntries.isEmpty {
            emptyHistory(search)
        } else {
            ForEach(visibleEntries) { entry in
                historyRow(entry, first: entry.id == visibleEntries.first?.id, last: entry.id == visibleEntries.last?.id)
            }
        }
    }

    /// Clearing a category brings the other operations back. The scroll view still remembered the earlier «scroll to
    /// the history» and jumped there, so the cleared row is put back where it was, before and after the change.
    private func keepInPlace(_ categoryID: String) {
        guard let scroll, let position = chosenRowPosition else { return }
        let anchor = UnitPoint(x: 0.5, y: position)
        let row = Self.categoryRowID(categoryID)
        scroll.scrollTo(row, anchor: anchor)
        Task { @MainActor in scroll.scrollTo(row, anchor: anchor) }
    }

    private func reveal(in proxy: ScrollViewProxy) {
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.25)) {
            proxy.scrollTo(Self.historyAnchor, anchor: .top)
        }
    }

    /// Every date, not only the period: chosen in the filters, and the starting point of the history-only page.
    private var allDates: Bool { showAllDates != historyOnly }

    private var selectedAccount: FinanceAccount? {
        guard store.usesAccounts, let accountFilter else { return nil }
        return store.accounts.first { $0.id == accountFilter }
    }

    private func openAccountHistory(_ account: FinanceAccount) {
        accountFilter = account.id
        showAllDates = true
        historyKind = nil
        filter = nil
        clearSearch()
        historyRevealRequest += 1
    }

    private func accountFilterButton(_ account: FinanceAccount) -> some View {
        Button {
            accountFilter = nil
        } label: {
            Label("Счёт · \(account.title)", systemImage: "xmark.circle")
                .font(.subheadline.weight(.semibold))
                .multilineTextAlignment(.leading)
                .padding(.horizontal, 12)
                .frame(minHeight: 44)
                .foregroundStyle(palette.action)
                .background(palette.selection, in: RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        .accessibilityHint("Снимает фильтр по счёту")
        .accessibilityIdentifier("clear-account-history-filter")
    }

    /// The limits page opened from «Расходы по категориям»: for every category or with one field ready to type.
    private struct LimitsRequest: Identifiable {
        let focus: String?
        var id: String { focus ?? "" }
    }

    @ViewBuilder private var summary: some View {
        let totals = store.spendingByCategory(in: interval)
        let showsLimits = categoryBudgets && CategoryBudget.applies(to: interval)
        let limits = showsLimits ? store.monthlyCategoryLimits : [:]
        let ranked = store.categories.filter { totals[$0.id] != nil }
            .sorted { (totals[$0.id] ?? 0) > (totals[$1.id] ?? 0) }
        let total = totals.values.reduce(0, +)
        let collapsedCount = 3
        let collapsed = ranked.enumerated().compactMap { index, category in
            index < collapsedCount || category.id == filter ? category : nil
        }
        if total > 0 {
            VStack(alignment: .leading, spacing: 0) {
                let heading = dynamicTypeSize.stack(spacing: 0)
                heading {
                    Text("Расходы по категориям").font(.title3.weight(design.headingWeight)).accessibilityAddTraits(.isHeader)
                        .headingTypeSize()
                    if showsLimits {
                        Spacer(minLength: 8)
                        Button("Лимиты") { limitsRequest = LimitsRequest(focus: nil) }
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(palette.action)
                            .frame(minWidth: 44, minHeight: 44, alignment: dynamicTypeSize.isAccessibilitySize ? .leading : .trailing)
                            .accessibilityIdentifier("category-limits")
                    }
                }
                if showsLimits { limitsHint(limits) }
                GeometryReader { proxy in
                    HStack(spacing: 0) {
                        ForEach(ranked) { category in
                            Rectangle().fill(category.style.chartColor(in: palette)).frame(width: proxy.size.width * Double(totals[category.id] ?? 0) / Double(total))
                        }
                    }
                    .clipShape(Capsule())
                }
                .frame(height: 8)
                .padding(.top, 10)
                .padding(.bottom, 6)
                .accessibilityHidden(true)
                ForEach(expandedCategories ? ranked : collapsed) { category in
                    Button {
                        // Choosing a category (or another one) scrolls to its operations; tapping the chosen one again
                        // only clears the choice and leaves the page where it is.
                        let deselecting = filter == category.id
                        filter = deselecting ? nil : category.id
                        if store.includesIncome { historyKind = .expense }
                        searchFocused = false
                        if deselecting {
                            keepInPlace(category.id)
                        } else {
                            historyRevealRequest += 1
                        }
                    } label: {
                        CategoryShareRow(
                            title: category.title,
                            color: category.style.chartColor(in: palette),
                            cents: totals[category.id] ?? 0,
                            share: Double(totals[category.id] ?? 0) / Double(total),
                            selected: filter == category.id,
                            limit: limits[category.id]
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(filter == category.id ? .isSelected : [])
                    .accessibilityIdentifier("operation-summary-\(category.id)")
                    .id(Self.categoryRowID(category.id))
                    .onGeometryChange(for: CGFloat?.self) { proxy in
                        // The anchor that puts the row back where it is: `scrollTo` lines up the point at this
                        // fraction of the row with the same fraction of the visible page.
                        let row = proxy.frame(in: .scrollView)
                        guard let page = proxy.bounds(of: .scrollView), page.height > row.height else { return nil }
                        return row.minY / (page.height - row.height)
                    } action: { position in
                        if filter == category.id { chosenRowPosition = position }
                    }
                    .modifier(LimitShortcut(enabled: showsLimits) { limitsRequest = LimitsRequest(focus: category.id) })
                }
                if collapsed.count < ranked.count {
                    Button {
                        expandedCategories.toggle()
                    } label: {
                        Label {
                            if expandedCategories {
                                Text("Свернуть категории")
                            } else {
                                Text("Показать все категории (\(ranked.count))")
                            }
                        } icon: {
                            Image(systemName: expandedCategories ? "chevron.up" : "chevron.down")
                        }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(palette.action)
                        .titleOnlyAtAccessibilitySizes()
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("toggle-expense-categories")
                }
            }
            .padding(.horizontal, 17)
            .padding(.top, 17)
            .padding(.bottom, 11)
            .modifier(Card())
            .sheet(item: $limitsRequest) { request in
                NavigationStack {
                    CategoryLimitsPage(focus: request.focus, month: interval.start, inSheet: true)
                }
            }
        }
    }

    private var incomeSection: some View {
        let summary = store.incomeSummary(in: interval)
        let heading = dynamicTypeSize.stack(spacing: 4)
        let preview = summary.entries.prefix(3)
        return VStack(alignment: .leading, spacing: 8) {
            heading {
                Text("Доходы")
                    .font(.title3.weight(design.headingWeight))
                    .headingTypeSize()
                    .accessibilityAddTraits(.isHeader)
                if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: 4) }
                Button("Добавить доход", systemImage: "plus") { addingIncome = true }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(palette.action)
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("add-finance-income")
            }
            VStack(alignment: .leading, spacing: 2) {
                incomeAmount(summary.received, pending: summary.pending)
                    .font(.title3.weight(.semibold))
                if summary.pending && summary.received > 0 {
                    Text("Доходы по известным курсам").font(.caption).foregroundStyle(palette.muted)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("income-period-total")
            if summary.entries.isEmpty {
                Text("За этот период доходов нет.").font(.subheadline).foregroundStyle(palette.muted)
            }
            ForEach(summary.groups) { group in
                Button { openIncomeHistory(categoryID: group.id) } label: { incomeCategoryRow(group) }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("income-summary-\(group.id)")
            }
            if !preview.isEmpty { Divider() }
            ForEach(preview) { entry in
                historyRow(entry, first: false, last: entry.id == preview.last?.id, inIncomeSection: true)
            }
            if summary.entries.count > preview.count {
                Button("Все доходы за период", systemImage: "arrow.down") { openIncomeHistory() }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(palette.action)
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("all-period-income")
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(Card())
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("finance-income-section")
    }

    private func incomeCategoryRow(_ group: IncomePeriodSummary.Group) -> some View {
        let row = dynamicTypeSize.stack(spacing: 5)
        return row {
            // The category's own icon in its colour, as in the expense list.
            Label {
                Text(group.category.title)
            } icon: {
                Image(systemName: group.category.displayIcon)
                    .foregroundStyle(group.category.style.chartColor(in: palette))
            }
            if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: 4) }
            incomeAmount(group.cents, pending: group.pending)
            if group.pending && group.cents > 0 {
                Image(systemName: "clock")
                    .foregroundStyle(palette.muted)
                    .accessibilityLabel("Ожидает курс")
            }
        }
        .font(.subheadline)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .contentShape(Rectangle())
    }

    @ViewBuilder private func incomeAmount(_ cents: Int64, pending: Bool) -> some View {
        if pending && cents == 0 {
            Text("Ожидает курс").foregroundStyle(palette.muted)
        } else {
            Text(money(cents, in: store.currency)).monospacedDigit().amountOnOneLine()
        }
    }

    private func openIncomeHistory(categoryID: String? = nil) {
        accountFilter = nil
        showAllDates = false
        historyKind = .income
        filter = categoryID
        clearSearch()
        historyRevealRequest += 1
    }

    private var historyKindPicker: some View {
        let picker = Picker("Тип операции", selection: Binding(get: { historyKind }, set: selectHistoryKind)) {
            Text("Расходы").tag(Optional(EntryKind.expense))
            Text("Доходы").tag(Optional(EntryKind.income))
            Text("Все").tag(nil as EntryKind?)
        }
        .accessibilityIdentifier("history-kind")
        return Group {
            if dynamicTypeSize.isAccessibilitySize {
                // Its own width: squeezed beside the filter it showed only «с» of «Все» at AX3.
                picker.pickerStyle(.menu).fixedSize().frame(minHeight: 44, alignment: .leading)
            } else {
                picker.pickerStyle(.segmented)
            }
        }
        .padding(.bottom, 8)
    }

    private func selectHistoryKind(_ kind: EntryKind?) {
        historyKind = kind
        if let filter, let kind, store.isIncomeCategory(filter) != (kind == .income) {
            self.filter = nil
        }
    }

    /// When the limits add up to more than the month's budget. The budget stays the main figure.
    @ViewBuilder
    private func limitsHint(_ limits: [String: Int64]) -> some View {
        let total = limits.values.reduce(0, +)
        if let budget = store.budget(for: interval.start), total > budget {
            Text("Лимиты в сумме больше бюджета месяца на \(money(total - budget, in: store.currency)). Главным остаётся общий бюджет.")
                .font(.caption)
                .foregroundStyle(palette.muted)
                .padding(.top, 2)
                .accessibilityIdentifier("category-limits-over-budget")
        }
    }

    private func historyHeader(count: Int) -> some View {
        let header = dynamicTypeSize.stack(spacing: 0)
        return header {
            VStack(alignment: .leading, spacing: 3) {
                Text("История").font(.title3.weight(design.sectionWeight)).accessibilityAddTraits(.isHeader)
                    .headingTypeSize()
                if allDates {
                    Text("Операций · \(count)")
                        .font(.caption)
                        .foregroundStyle(palette.muted)
                }
            }
            Spacer(minLength: 0)
            Menu {
                Toggle("Вся история", isOn: Binding(get: { allDates }, set: { showAllDates = $0 != historyOnly }))
                Picker("Категория", selection: $filter) {
                    Text("Все операции").tag(nil as String?)
                    ForEach(historyCategories) { category in Text(category.title).tag(Optional(category.id)) }
                }
            } label: {
                Label(filter.map { store.category(for: $0).title } ?? String(localized: "Все"), systemImage: "line.3.horizontal.decrease")
                    .font(.subheadline.weight(.semibold)).frame(minHeight: 44)
            }
            .accessibilityIdentifier("operation-filters")
        }
    }

    private var historyCategories: [ExpenseCategory] {
        switch historyKind {
        case .income: store.incomeCategories
        case .expense: store.categories
        default: store.historyCategories
        }
    }

    /// No operations at all: the first expense. Operations elsewhere, but none here: one button back to all of them.
    @ViewBuilder private func emptyHistory(_ search: OperationSearch) -> some View {
        if store.entries.isEmpty {
            EmptyNotice(title: "Пока нет операций", symbol: "list.bullet.rectangle",
                        action: newExpense.map { open in .init(title: "Добавить расход", id: "empty-history-add-expense", perform: open) },
                        id: "empty-history")
        } else if !search.isEmpty {
            // A search first takes back only the words; the category and the period stay.
            EmptyNotice(title: "Операции не найдены", symbol: "magnifyingglass",
                        action: .init(title: "Сбросить поиск", icon: "xmark", id: "reset-operation-search", perform: clearSearch),
                        id: "empty-history-search")
        } else {
            EmptyNotice(title: "Здесь пока пусто", symbol: "line.3.horizontal.decrease",
                        action: .init(title: "Сбросить фильтр", icon: "arrow.counterclockwise", id: "reset-operation-filters", perform: resetFilters),
                        id: "empty-history-filtered")
        }
    }

    /// «Сбросить фильтр»: the category, the account and the type go, and every date shows.
    private func resetFilters() {
        filter = nil
        accountFilter = nil
        historyKind = nil
        showAllDates = !historyOnly
    }

    private func historyRow(_ entry: LedgerEntry, first: Bool, last: Bool, inIncomeSection: Bool = false) -> some View {
        let radius = design.cardRadius
        let shape = UnevenRoundedRectangle(
            topLeadingRadius: first ? radius : 0, bottomLeadingRadius: last ? radius : 0,
            bottomTrailingRadius: last ? radius : 0, topTrailingRadius: first ? radius : 0
        )
        return VStack(spacing: 0) {
            Button {
                searchFocused = false
                edit(entry)
            } label: {
                entryRow(entry, showsKind: !inIncomeSection)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier(inIncomeSection ? "income-period-operation" : "history-operation")
            if !last { Divider().padding(.leading, dynamicTypeSize.isAccessibilitySize ? 12 : 60) }
        }
        .background(palette.card, in: shape)
    }

    private var searchField: some View {
        HStack(spacing: 9) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(palette.muted)
                .accessibilityHidden(true)
            TextField("Поиск по операциям", text: $query)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .focused($searchFocused)
                .onSubmit { searchFocused = false }
                .accessibilityIdentifier("operation-search")
            if !query.isEmpty {
                Button(action: clearSearch) {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(palette.muted)
                        .frame(minWidth: 44, minHeight: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Сбросить поиск")
                .accessibilityIdentifier("clear-operation-search")
            }
        }
        .padding(.leading, 14)
        .padding(.trailing, query.isEmpty ? 14 : 2)
        .frame(minHeight: 44)
        .modifier(Card())
    }

    private func clearSearch() {
        query = ""
        searchFocused = false
    }

    private func entryRow(_ entry: LedgerEntry, showsKind: Bool) -> some View {
        let category = store.category(for: entry)
        // At accessibility sizes the tile steps aside and the amount moves under the title.
        let row = dynamicTypeSize.stack(spacing: dynamicTypeSize.isAccessibilitySize ? 2 : 10)
        return row {
            SymbolTile(symbol: category.displayIcon, color: category.style.tint(in: palette))
                .hiddenAtAccessibilitySizes()
            VStack(alignment: .leading, spacing: 4) {
                Text(category.title)
                    .font(.subheadline.weight(.semibold))
                Text(calendarLabel(entry.date))
                    .font(.caption).foregroundStyle(palette.muted)
                if showsKind, entry.kind != .expense { Text(entry.kind.title).font(.caption).foregroundStyle(palette.muted) }
                EntryByline(entry: entry)
            }
            Spacer(minLength: 4)
            historyAmount(entry)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func historyAmount(_ entry: LedgerEntry) -> some View {
        if entry.kind == .transfer, let selectedAccount {
            let receiving = entry.transfer
            if entry.accountID == selectedAccount.id {
                transferAmount(entry.cents, currency: entry.displayCurrency, sign: "−")
            } else if let receiving, receiving.destinationID == selectedAccount.id {
                transferAmount(receiving.cents, currency: receiving.currency, sign: "+")
            } else {
                ExpenseAmount(entry: entry)
            }
        } else {
            ExpenseAmount(entry: entry)
        }
    }

    private func transferAmount(_ cents: Int64, currency: Currency, sign: String) -> some View {
        Text(verbatim: sign + money(cents, in: currency))
            .font(.caption.weight(.semibold))
            .monospacedDigit()
            .amountOnOneLine()
    }
}

/// The context menu item and the VoiceOver action that open the limit of a category.
private struct LimitShortcut: ViewModifier {
    let enabled: Bool
    let open: () -> Void

    func body(content: Content) -> some View {
        if enabled {
            content
                .contextMenu {
                    Button(action: open) { Label("Лимит на месяц", systemImage: "slider.horizontal.3") }
                }
                .accessibilityAction(named: Text("Лимит на месяц"), open)
        } else {
            content
        }
    }
}

/// One category in «Расходы по категориям»: name, share of the period and amount, with a thin bar of that share.
/// With a limit («Бюджет по категориям») the bar shows the part of the limit spent and a line says what is left.
private struct CategoryShareRow: View {
    @Environment(\.appPalette) private var palette
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(FamilyStore.self) private var store
    let title: String
    let color: Color
    let cents: Int64
    let share: Double
    let selected: Bool
    var limit: Int64? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            // Accessibility sizes stack every row the same way; otherwise only a row that does not fit.
            if dynamicTypeSize.isAccessibilitySize {
                stacked
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 6) {
                        dot
                        Text(title)
                        Spacer(minLength: 6)
                        percent
                        amount
                        checkmark
                    }
                    stacked
                }
            }
            bar.padding(.leading, 14)
            if let limit {
                CategoryLimitCaption(spent: cents, limit: limit, currency: store.currency)
                    .padding(.leading, 14)
            }
        }
        .font(.footnote.weight(.medium))
        .padding(.vertical, 6)
        .padding(.horizontal, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(selected ? palette.selection : .clear, in: RoundedRectangle(cornerRadius: 8))
        .contentShape(Rectangle())
    }

    /// The name on its own line, share and amount under it.
    private var stacked: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                dot
                Text(title).multilineTextAlignment(.leading)
                Spacer(minLength: 4)
                checkmark
            }
            // At accessibility sizes the share and the amount take a line each, so the amount stays whole.
            let shares = dynamicTypeSize.stack(spacing: dynamicTypeSize.isAccessibilitySize ? 0 : 4)
            shares {
                percent
                if !dynamicTypeSize.isAccessibilitySize { Text(verbatim: "·").foregroundStyle(palette.muted) }
                amount.amountOnOneLine()
            }
            .padding(.leading, 14)
        }
    }

    private var dot: some View {
        Circle().fill(color).frame(width: 8, height: 8).accessibilityHidden(true)
    }

    private var percent: some View {
        let style = FloatingPointFormatStyle<Double>.Percent(locale: appLocale).precision(.fractionLength(0))
        let text = share > 0 && share < 0.005 ? "< \(0.01.formatted(style))" : share.formatted(style)
        return Text(verbatim: text)
            .font(.caption)
            .foregroundStyle(palette.muted)
            .monospacedDigit()
    }

    private var amount: some View {
        Text(money(cents, in: store.currency)).monospacedDigit()
    }

    @ViewBuilder
    private var checkmark: some View {
        if selected { Image(systemName: "checkmark").accessibilityHidden(true) }
    }

    private var bar: some View {
        let over = limit.map { cents > $0 } ?? false
        let fill = over ? palette.overLimit(colorScheme) : color
        let part = limit.map { Double(cents) / Double(max($0, 1)) } ?? share
        return GeometryReader { proxy in
            Capsule().fill(fill.opacity(0.16))
                .overlay(alignment: .leading) {
                    Capsule().fill(fill).frame(width: max(proxy.size.width * min(part, 1), 3))
                }
        }
        .frame(height: 3)
        .accessibilityHidden(true)
    }
}

/// The round tick of a shopping item: an outline, or filled with a check mark once bought.
private struct ShoppingCheckMark: View {
    @Environment(\.appPalette) private var palette
    @ScaledMetric(relativeTo: .body) private var size: CGFloat = 24
    let checked: Bool

    var body: some View {
        ZStack {
            if checked {
                // Springs in with the row's toggle animation; Reduce Motion passes no animation, so it just appears.
                ZStack {
                    Circle().fill(palette.action)
                    Image(systemName: "checkmark")
                        .font(.system(size: size * 0.48, weight: .bold))
                        .foregroundStyle(palette.onAction)
                }
                .transition(.scale(scale: 0.5).combined(with: .opacity))
            } else {
                Circle().strokeBorder(palette.action.opacity(0.55), lineWidth: 1.6)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

struct CalendarPage: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appDesign) private var design
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.appPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(FamilyStore.self) private var store
    @Environment(FamilySyncCoordinator.self) private var synchronization
    @State private var week = Date.now
    @State private var selectedDay: Date?
    @State private var pastExpanded = false
    @State private var doneExpanded = false
    @State private var postponing: FamilyEvent?
    @State private var deletingSeries: FamilyEvent?
    @AppStorage(ReminderTracking.enabledKey) private var tracksDone = false
    let add: (Date?) -> Void
    /// A reminder opens its card, as on «Сегодня»; «Редактировать» there opens the form.
    let show: (FamilyEvent) -> Void

    private var calendar: Calendar {
        var calendar = Calendar.current
        calendar.firstWeekday = 2
        return calendar
    }
    private var days: [Date] {
        let start = calendar.dateInterval(of: .weekOfYear, for: week)?.start ?? week
        return (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: start) }
    }
    /// The chosen day or week, every reminder of it; this week, the ones still ahead.
    private var scopeEvents: [FamilyEvent] {
        if let selectedDay { return store.events.filter { calendar.isDate($0.date, inSameDayAs: selectedDay) } }
        if !isCurrentWeek { return store.events.filter { calendar.isDate($0.date, equalTo: week, toGranularity: .weekOfYear) } }
        return store.events.filter { $0.completedAt == nil && !$0.hasPassed(at: .now) }
    }
    /// With «Отмечать выполнение» the done ones are folded into «Выполнено · N» instead.
    private var visibleEvents: [FamilyEvent] {
        tracksDone ? scopeEvents.filter { $0.completedAt == nil } : scopeEvents
    }
    /// With «Отмечать выполнение»: «Просрочено» above «Предстоящие напоминания», not done and the time has passed,
    /// kept until done or deleted.
    private var overdueEvents: [FamilyEvent] {
        tracksDone && selectedDay == nil && isCurrentWeek ? store.overdueEvents(before: .now) : []
    }
    /// «Прошедшие» under «Предстоящие напоминания», folded, newest first: by default reminders simply pass and stay here.
    private var pastEvents: [FamilyEvent] {
        !tracksDone && selectedDay == nil && isCurrentWeek ? store.pastEvents(before: .now, tracksDone: false) : []
    }
    /// With «Отмечать выполнение»: «Выполнено · N», folded like «Отмечено» in a list, newest first — this week every
    /// done one, a chosen day or week its own.
    private var doneEvents: [FamilyEvent] {
        guard tracksDone else { return [] }
        let done = selectedDay == nil && isCurrentWeek ? store.events : scopeEvents
        return done.filter { $0.completedAt != nil }.sorted { $0.date > $1.date }
    }
    private var isCurrentWeek: Bool { calendar.isDate(week, equalTo: .now, toGranularity: .weekOfYear) }

    var body: some View {
        let header = dynamicTypeSize.stack(spacing: 0)
        List {
            Group {
                if #unavailable(iOS 26.0) { PageTitle(title: "Напоминания") }
                if synchronization.refreshProblem != nil { SyncRefreshNote() }
                weekStrip
                ActionPill(title: "Напоминание", icon: "plus") { add(selectedDay) }
                    .accessibilityIdentifier("new-event")
                if !overdueEvents.isEmpty {
                    Text("Просрочено")
                        .font(.title3.weight(design.sectionWeight)).accessibilityAddTraits(.isHeader)
                        .headingTypeSize()
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .accessibilityIdentifier("overdue-events-heading")
                    ForEach(overdueEvents) { eventRow($0, id: "overdue-event", overdue: true) }
                }
                header {
                    (selectedDay.map { Text(calendarLabel($0)) } ?? Text(isCurrentWeek ? "Предстоящие напоминания" : "Напоминания на неделю"))
                        .font(.title3.weight(design.sectionWeight)).accessibilityAddTraits(.isHeader)
                        .headingTypeSize()
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if selectedDay != nil {
                        Button { selectedDay = nil } label: {
                            Text("Все").frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
                        }
                        .buttonStyle(.borderless)
                    }
                }
                if store.events.isEmpty {
                    EmptyNotice(title: "Пока нет напоминаний", symbol: "bell",
                                action: .init(title: "Новое напоминание", id: "empty-new-event") { add(selectedDay) },
                                id: "empty-reminders")
                } else if visibleEvents.isEmpty, doneEvents.isEmpty {
                    EmptyNotice(title: "Свободно", message: "Здесь появятся запланированные напоминания.", symbol: "calendar")
                }
                ForEach(visibleEvents) { eventRow($0, id: "calendar-event") }
                if !pastEvents.isEmpty {
                    foldHeading(.past, count: pastEvents.count, expanded: $pastExpanded)
                    if pastExpanded { ForEach(pastEvents) { eventRow($0, id: "past-event") } }
                }
                if !doneEvents.isEmpty {
                    foldHeading(.done, count: doneEvents.count, expanded: $doneExpanded)
                    if doneExpanded { ForEach(doneEvents) { eventRow($0, id: "done-event") } }
                }
            }
            .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0))
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
        }
        .listStyle(.plain)
        .environment(\.defaultMinListRowHeight, 0)
        .readablePlainListWidth()
        .contentMargins(.top, 6, for: .scrollContent)
        .contentMargins(.bottom, 22, for: .scrollContent)
        .scrollContentBackground(.hidden)
        .scrollIndicators(.hidden)
        .familyRefresh()
        .background(palette.paper.ignoresSafeArea())
        .foregroundStyle(palette.ink)
        .confirmationDialog("Отложить напоминание", isPresented: Binding(get: { postponing != nil }, set: { if !$0 { postponing = nil } }),
                            titleVisibility: .visible, presenting: postponing) { event in
            if !event.isAllDay {
                Button("На час") { postpone(event, .hour) }
                    .accessibilityIdentifier("postpone-hour")
            }
            Button("На завтра") { postpone(event, .day) }
                .accessibilityIdentifier("postpone-day")
            Button("Отмена", role: .cancel) {}
        } message: { event in
            Text(verbatim: event.title)
        }
        .confirmationDialog("Удалить напоминание?", isPresented: Binding(get: { deletingSeries != nil },
                                                                          set: { if !$0 { deletingSeries = nil } }),
                            titleVisibility: .visible, presenting: deletingSeries) { event in
            Button("Только это", role: .destructive) { store.offerUndo(store.skipOccurrence(event.id)) }
                .accessibilityIdentifier("delete-occurrence")
            Button("Все повторы", role: .destructive) { store.offerUndo(store.deleteSeries(event.id)) }
                .accessibilityIdentifier("delete-series")
            Button("Отмена", role: .cancel) {}
        } message: { event in
            Text(verbatim: event.recurrence.map { "\(event.title) · \($0.label())" } ?? event.title)
        }
    }

    private func postpone(_ event: FamilyEvent, _ postponement: FamilyStore.Postponement) {
        store.postponeEvent(event.id, postponement)
        postponing = nil
        Haptics.play(.selection)
    }

    private func toggleDone(_ event: FamilyEvent) {
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.18)) {
            if event.completedAt == nil { store.completeEvent(event.id) } else { store.reopenEvent(event.id) }
        }
        Haptics.play(.selection)
    }

    private enum Fold { case past, done }

    /// «Прошедшие · 8» or, with «Отмечать выполнение», «Выполнено · 3» like «Отмечено» in a list: folded, a tap shows them.
    private func foldHeading(_ fold: Fold, count: Int, expanded: Binding<Bool>) -> some View {
        Button {
            withAnimation(reduceMotion ? nil : .snappy(duration: 0.3)) { expanded.wrappedValue.toggle() }
        } label: {
            HStack(spacing: 8) {
                Group {
                    if fold == .past { Text("Прошедшие") } else { Text("Выполнено") }
                }
                .font(.title3.weight(design.sectionWeight))
                .headingTypeSize()
                Text(verbatim: "\(count)")
                    .font(.subheadline.weight(.semibold)).monospacedDigit()
                    .padding(.horizontal, 8).padding(.vertical, 2)
                    .background(palette.selection, in: Capsule())
                Spacer(minLength: 4)
                Image(systemName: expanded.wrappedValue ? "chevron.up" : "chevron.down")
                    .font(.caption.weight(.bold))
                    .accessibilityHidden(true)
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
        .accessibilityValue(Text(expanded.wrappedValue ? "Развёрнуто" : "Свёрнуто"))
        .accessibilityIdentifier(fold == .past ? "past-events-heading" : "done-events-heading")
    }

    /// A reminder of the list; a tap opens its card. An overdue one says «Не выполнено · вчера, 16:30» in the warning
    /// colour instead of its day and time. Swipes: «Отложить» and «Удалить» with undo; with «Отмечать выполнение»
    /// also a circle on the left, marked with one tap, and «Выполнено» from the leading edge.
    private func eventRow(_ event: FamilyEvent, id: String, overdue: Bool = false) -> some View {
        let done = event.completedAt != nil
        return HStack(spacing: 12) {
            if tracksDone {
                Button { toggleDone(event) } label: {
                    ShoppingCheckMark(checked: done)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(Text(event.title))
                .accessibilityValue(done ? LocalizedStringKey("Выполнено") : LocalizedStringKey("Не выполнено"))
                .accessibilityHint(done ? LocalizedStringKey("Снять отметку") : LocalizedStringKey("Отметить выполненным"))
                .accessibilityIdentifier("event-check")
            }
            Button { show(event) } label: {
                HStack(spacing: 12) {
                    if !tracksDone {
                        SymbolTile(symbol: done ? "checkmark" : "calendar", color: palette.peach)
                            .hiddenAtAccessibilitySizes()
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text(event.title).font(.subheadline.weight(.semibold))
                            .strikethrough(done)
                        if overdue {
                            Text(verbatim: "\(overdueLabel(event)) · \(store.personLabel(for: event))")
                                .font(.caption.weight(.semibold)).foregroundStyle(palette.overLimit(colorScheme))
                        } else {
                            Text(verbatim: "\(calendarLabel(event.date)) · \(eventTime(event)) · \(store.personLabel(for: event))")
                                .font(.caption).foregroundStyle(palette.muted)
                        }
                        if let rule = event.recurrence {
                            Label(rule.label(), systemImage: "repeat")
                                .font(.caption).foregroundStyle(palette.muted)
                                .accessibilityIdentifier("event-repeat-label")
                        }
                        if let comment = event.comment, !comment.isEmpty {
                            Text(comment).font(.caption).foregroundStyle(palette.muted).lineLimit(2)
                        }
                        if let date = event.completedAt {
                            ReminderCompletionLabel(date: date, memberID: event.completedByID)
                        }
                    }
                    Spacer(minLength: 4)
                    if event.reminderDate != nil { Image(systemName: "bell").font(.caption).accessibilityLabel("Есть напоминание") }
                    Image(systemName: "chevron.right").font(.caption).accessibilityHidden(true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .foregroundStyle(palette.ink)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier(id)
        }
        .padding(.vertical, tracksDone ? 6 : 12)
        .padding(.leading, tracksDone ? 4 : 12)
        .padding(.trailing, 12)
        .modifier(Card())
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button("Удалить", systemImage: "trash", role: .destructive) {
                if event.recurrence != nil { deletingSeries = event } else { store.offerUndo(store.deleteEvent(event.id)) }
            }
            Button("Отложить", systemImage: "clock.arrow.circlepath") { postponing = event }
                .tint(.orange)
        }
        .modifier(DoneSwipe(shown: tracksDone && !done, tint: palette.action) { toggleDone(event) })
    }

    /// «Выполнено» from the leading edge, only with «Отмечать выполнение» and only for one not done: without it the row
    /// has no leading swipe at all.
    private struct DoneSwipe: ViewModifier {
        let shown: Bool
        let tint: Color
        let action: () -> Void

        func body(content: Content) -> some View {
            if shown {
                content.swipeActions(edge: .leading, allowsFullSwipe: false) {
                    Button("Выполнено", systemImage: "checkmark", action: action).tint(tint)
                }
            } else {
                content
            }
        }
    }

    private var weekStrip: some View {
        VStack(spacing: 7) {
            HStack {
                weekArrow(-1, title: "Предыдущая неделя", icon: "chevron.left")
                Spacer()
                Text(week.formatted(.dateTime.month(.wide).year().locale(appLocale)))
                    .font(.subheadline.weight(.semibold))
                Spacer()
                weekArrow(1, title: "Следующая неделя", icon: "chevron.right")
            }
            HStack(spacing: 2) {
                ForEach(days, id: \.self) { day in
                    let selected = selectedDay.map { calendar.isDate($0, inSameDayAs: day) } ?? false
                    let today = calendar.isDateInToday(day)
                    Button { selectedDay = selected ? nil : day } label: {
                        VStack(spacing: 5) {
                            Text(day.formatted(.dateTime.weekday(.narrow).locale(appLocale))).font(.caption2)
                            Text(day.formatted(.dateTime.day().locale(appLocale))).font(.subheadline.weight(.semibold)).monospacedDigit()
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                            Circle().fill(store.events.contains { calendar.isDate($0.date, inSameDayAs: day) } ? palette.ink : Color.clear)
                                .frame(width: 4, height: 4)
                        }
                        .frame(maxWidth: .infinity, minHeight: 59)
                        .background(selected ? palette.selection : today ? palette.mint : Color.clear, in: RoundedRectangle(cornerRadius: 12))
                        // The whole seventh of the strip is the target, not just the digits.
                        .contentShape(RoundedRectangle(cornerRadius: 12))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(longDate(day))
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
            // Seven days share the width of the phone, so the strip stops growing at AX1, like the system calendar.
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        }
        .padding(10)
        .modifier(Card())
    }

    private func weekArrow(_ direction: Int, title: LocalizedStringKey, icon: String) -> some View {
        Button {
            guard let next = calendar.date(byAdding: .weekOfYear, value: direction, to: week) else { return }
            week = next
            selectedDay = nil
        } label: {
            Image(systemName: icon).font(.caption.weight(.bold)).frame(width: 44, height: 44)
                // A plain button only takes taps on drawn pixels; the whole 44 pt square should.
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
    }
}

struct ListsPage: View {
    @Environment(\.appDesign) private var design
    @AppStorage(CompletionAttribution.enabledKey) private var showsCompletionAttribution = true
    @AppStorage(ShoppingQuantity.enabledKey) private var recognizeQuantity = true
    @AppStorage(ShoppingQuickEntry.suggestionsKey) private var showShoppingSuggestions = true
    private enum Editor: Identifiable {
        case newList, editList(ShoppingList), note(listID: UUID, note: ShoppingNote?)
        case itemDetails(ShoppingItem)

        var id: String {
            switch self {
            case .newList: "new-list"
            case .editList(let list): "edit-\(list.id)"
            case .note(let listID, let note): "note-\(listID)-\(note?.id.uuidString ?? "new")"
            case .itemDetails(let item): "item-details-\(item.id)"
            }
        }
    }

    private struct ItemEdit {
        let listID: UUID
        let itemID: UUID
    }

    @Environment(\.appPalette) private var palette
    @Environment(FamilyStore.self) private var store
    @Environment(FamilySyncCoordinator.self) private var synchronization
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .body) private var checkSize: CGFloat = 24
    @ScaledMetric(relativeTo: .title2) private var listIconSize: CGFloat = 42
    @State private var drafts: [UUID: String] = [:]
    @State private var duplicateNotice = false
    @State private var showChecked = false
    @State private var editor: Editor?
    @State private var listToDelete: ShoppingList?
    @State private var showDeleteConfirmation = false
    @State private var itemEdit: ItemEdit?
    @State private var itemName = ""
    @State private var showItemEdit = false
    @State private var lockScreenListID: UUID?
    @State private var changingActivity = false
    @State private var showActivityError = false
    @Binding var listToOpen: UUID?
    @Binding var itemFocused: Bool
    /// The tab is on screen: only then do the open list's items count as seen on this phone.
    var visible = true

    /// The family's active list, shared between phones (`FamilyStore.activeShoppingList`).
    private var currentList: ShoppingList? {
        listToOpen.flatMap(store.list) ?? store.activeShoppingList ?? store.lists.first
    }

    private struct SeenState: Equatable {
        let visible: Bool
        let listID: UUID?
        let items: [UUID]
    }

    var body: some View {
        List {
            if #unavailable(iOS 26.0) {
                PageTitle(title: "Списки и заметки")
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            }
            if synchronization.refreshProblem != nil {
                SyncRefreshNote()
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            }

            if let list = currentList {
                Section {
                    // The list's own soft colour, with the margins and corners of the items below; no finance colours.
                    listHeader(list)
                        .listRowInsets(EdgeInsets(top: 14, leading: 16, bottom: 14, trailing: 16))
                        .listRowBackground(list.displayColor.tile(in: palette))
                }

                checklist(list)

                notesSection(list)
            } else {
                EmptyNotice(title: "Создайте первый список", symbol: "checklist",
                            action: .init(title: "Новый список", id: "new-list") { editor = .newList },
                            id: "empty-lists")
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            }
        }
        .id(currentList?.id)
        .readableListWidth()
        .listStyle(.insetGrouped)
        .listSectionSpacing(16)
        .scrollContentBackground(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .familyRefresh()
        .background(palette.paper.ignoresSafeArea())
        .foregroundStyle(palette.ink)
        .sheet(item: $editor) { route in
            switch route {
            case .newList:
                ListEditor(onSave: selectList).presentationDragIndicator(.visible)
            case .editList(let list):
                ListEditor(list: list, onSave: selectList).presentationDragIndicator(.visible)
            case .note(let listID, let note):
                ListNoteEditor(listID: listID, note: note).presentationDragIndicator(.visible)
            case .itemDetails(let item):
                NavigationStack {
                    ScrollView { itemDetails(item) }
                        .background(palette.paper.ignoresSafeArea())
                        .navigationTitle("Подробности пункта")
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) {
                                Button("Готово") { editor = nil }
                                    .accessibilityIdentifier("close-shopping-details")
                            }
                        }
                }
                .presentationDragIndicator(.visible)
            }
        }
        .onChange(of: listToOpen, initial: true) { _, id in
            guard let id else { return }
            if store.list(id) != nil { selectList(id) }
            listToOpen = nil
        }
        .onChange(of: SeenState(visible: visible && scenePhase == .active, listID: currentList?.id,
                                items: currentList?.items.map(\.id) ?? []), initial: true) { _, state in
            if state.visible, let id = state.listID { store.markListSeen(id) }
        }
        .onChange(of: currentList?.id) {
            itemFocused = false
            showChecked = false
            duplicateNotice = false
        }
        .task(id: scenePhase) {
            if scenePhase == .active { lockScreenListID = ShoppingLiveActivity.visibleListID }
        }
        .alert("Не удалось показать список", isPresented: $showActivityError) {
            Button("Готово", role: .cancel) {}
        } message: {
            Text("Проверьте разрешение на эфиры для «Рядом» в настройках \(DeviceName.current).")
        }
        .alert("Изменить пункт", isPresented: $showItemEdit, presenting: itemEdit) { edit in
            TextField("Название", text: $itemName)
                .accessibilityIdentifier("edit-shopping-item-name")
            Button("Сохранить") {
                let name = itemName.cleaned
                if !name.isEmpty {
                    store.renameItem(edit.itemID, in: edit.listID, to: name, recognizeQuantity: recognizeQuantity)
                }
            }
            .disabled(itemName.cleaned.isEmpty)
            Button("Отмена", role: .cancel) {}
        }
        .alert("Удалить список «\(listToDelete?.name ?? "")»?", isPresented: $showDeleteConfirmation, presenting: listToDelete) { list in
            Button("Удалить", role: .destructive) {
                drafts.removeValue(forKey: list.id)
                store.offerUndo(store.deleteList(list.id))
            }
            Button("Отмена", role: .cancel) {}
        } message: { _ in
            Text("Пункты и заметки этого списка тоже будут удалены.")
        }
    }

    private var otherListNews: Int { store.listsWithNews.reduce(0) { $0 + $1.count } }

    private func selectList(_ id: UUID) {
        itemFocused = false
        store.chooseActiveList(id)
    }

    /// The list card: a light surface like the rest of the page, the list's icon in a coloured tile, name, actions,
    /// what is left to buy with a thin bar, and the Lock Screen badge. The finance card colour does not reach it.
    private func listHeader(_ list: ShoppingList) -> some View {
        let colors = FinanceCardColors.listCard(palette, accent: list.displayColor.accent(in: palette))
        return VStack(alignment: .leading, spacing: 12) {
            listTitleRow(list, colors: colors)
            listProgress(list, colors: colors)
            if lockScreenListID == list.id { lockScreenBadge(list, colors: colors) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .foregroundStyle(colors.ink)
        .buttonStyle(.borderless)
    }

    @ViewBuilder
    private func listProgress(_ list: ShoppingList, colors: FinanceCardColors) -> some View {
        let total = list.items.count
        let pending = list.remaining
        if total == 0 {
            Text("Добавьте первую покупку")
                .font(.footnote.weight(.medium))
                .foregroundStyle(colors.label)
        } else {
            VStack(alignment: .leading, spacing: 8) {
                if pending == 0 {
                    Label("Всё отмечено", systemImage: "checkmark.circle.fill")
                        .font(.headline)
                } else {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(pending, format: .number)
                            .font(.largeTitle.weight(design == .calmBank ? .light : .heavy))
                            .monospacedDigit()
                        Text("из \(total) осталось")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(colors.label)
                    }
                }
                // A thin bar, not a heavy gauge.
                Capsule()
                    .fill(colors.track)
                    .frame(height: 4)
                    .overlay(alignment: .leading) {
                        GeometryReader { bar in
                            Capsule()
                                .fill(colors.mark)
                                .frame(width: bar.size.width * Double(total - pending) / Double(total))
                        }
                    }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(pending == 0 ? Text("Всё отмечено") : Text("Осталось \(pending) из \(total)"))
            .accessibilityIdentifier("shopping-progress")
        }
    }

    /// Shown while the list is on the Lock Screen; tapping it takes the list off.
    private func lockScreenBadge(_ list: ShoppingList, colors: FinanceCardColors) -> some View {
        Button { setLockScreenVisibility(false, for: list) } label: {
            HStack(spacing: 6) {
                Image(systemName: "lock.fill").accessibilityHidden(true)
                Text("На экране блокировки")
                Image(systemName: "xmark").font(.caption2.weight(.bold)).opacity(0.6).accessibilityHidden(true)
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(colors.ink)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(palette.card, in: Capsule())
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .disabled(changingActivity)
        .accessibilityLabel("На экране блокировки")
        .accessibilityHint("Убрать с экрана блокировки")
        .accessibilityIdentifier("shopping-lock-screen-badge")
    }

    private func listTitleRow(_ list: ShoppingList, colors: FinanceCardColors) -> some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(spacing: 6))
        return layout {
            Menu {
                ForEach(store.lists) { option in
                    // A small dot after the name: someone else added to this list since it was open on this phone.
                    let news = option.id != list.id && store.newItemCount(in: option) > 0
                    Button { selectList(option.id) } label: {
                        Label {
                            Text(option.name) + Text(verbatim: news ? "  •" : "")
                        } icon: {
                            Image(systemName: option.id == list.id ? "checkmark" : option.displayIcon)
                        }
                    }
                    .accessibilityLabel(news ? Text("\(option.name), есть новое") : Text(option.name))
                    .accessibilityIdentifier("shopping-list-option-\(option.id.uuidString)")
                }
            } label: {
                HStack(spacing: 10) {
                    // Grows with the text up to the largest standard size, then steps aside for the name.
                    Image(systemName: list.displayIcon)
                        .font(.system(size: listIconSize * 0.45, weight: .semibold))
                        .frame(width: listIconSize, height: listIconSize)
                        .foregroundStyle(palette.card)
                        .background(list.displayColor.accent(in: palette), in: RoundedRectangle(cornerRadius: listIconSize * 0.31))
                        .accessibilityHidden(true)
                        .hiddenAtAccessibilitySizes()
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 5) {
                            // One long word («Supermercado») would break with a hyphen; it shrinks a little instead.
                            Text(list.name).font(.title2.weight(design.sectionWeight)).headingTypeSize()
                                .lineLimit(list.name.contains(" ") ? nil : 1)
                                .minimumScaleFactor(list.name.contains(" ") ? 1 : 0.6)
                            Image(systemName: "chevron.down")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(colors.label)
                                .accessibilityHidden(true)
                            if otherListNews > 0 {
                                // Someone added to another list: a dot by the switcher.
                                Circle()
                                    .fill(colors.warning)
                                    .frame(width: 8, height: 8)
                                    .accessibilityHidden(true)
                                    .accessibilityIdentifier("shopping-list-news-dot")
                            }
                        }
                        if let author = store.authorName(list.authorID) {
                            Text("Автор · \(author)")
                                .font(.caption)
                                .foregroundStyle(colors.label)
                        }
                    }
                    .multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .accessibilityLabel("Выбрать список")
            .accessibilityValue(otherListNews > 0 ? Text("\(list.name), новое в других списках: \(otherListNews)") : Text(list.name))
            .accessibilityHint(store.authorName(list.authorID).map { Text("Автор · \($0)") } ?? Text(""))
            .accessibilityIdentifier("select-shopping-list")

            HStack(spacing: 6) {
            Button {
                itemFocused = false
                editor = .newList
            } label: {
                listActionIcon("plus", fill: colors.buttonFill, color: colors.buttonText)
            }
            .accessibilityLabel("Новый список")
            .accessibilityIdentifier("new-list")

            Menu {
                Button {
                    itemFocused = false
                    editor = .editList(list)
                } label: {
                    Label("Изменить список", systemImage: "pencil")
                }
                let shown = lockScreenListID == list.id
                if ShoppingLiveActivity.isSupported || shown {
                    Button { setLockScreenVisibility(!shown, for: list) } label: {
                        Label(shown ? LocalizedStringKey("Убрать с экрана блокировки") : "Показать на экране блокировки",
                              systemImage: shown ? "lock.open" : "lock")
                    }
                    .disabled(changingActivity)
                    .accessibilityIdentifier("shopping-lock-screen")
                }
                Button(role: .destructive) {
                    itemFocused = false
                    listToDelete = list
                    showDeleteConfirmation = true
                } label: {
                    Label("Удалить список", systemImage: "trash")
                }
            } label: {
                listActionIcon("ellipsis", fill: palette.card, color: colors.ink)
            }
            .accessibilityLabel("Действия со списком")
            .accessibilityIdentifier("shopping-list-actions")
            }
        }
    }

    private func listActionIcon(_ symbol: String, fill: Color, color: Color) -> some View {
        Image(systemName: symbol)
            .font(.subheadline.weight(.semibold))
            // The circle stays 44 pt, so the symbol stops growing before it fills it; at AX5 «+» and «…» ran together.
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .frame(width: 44, height: 44)
            .background(fill, in: Circle())
            .foregroundStyle(color)
    }

    private func setLockScreenVisibility(_ visible: Bool, for list: ShoppingList) {
        guard !changingActivity, visible != (lockScreenListID == list.id) else { return }
        itemFocused = false
        changingActivity = true
        Task {
            defer {
                lockScreenListID = ShoppingLiveActivity.visibleListID
                changingActivity = false
            }
            do {
                if visible {
                    guard let current = store.list(list.id) else { return }
                    try await ShoppingLiveActivity.show(current)
                } else {
                    await ShoppingLiveActivity.hide(list.id)
                }
            } catch {
                showActivityError = true
            }
        }
    }

    private func notesSection(_ list: ShoppingList) -> some View {
        let notes = list.notes
        return Section {
            if notes.isEmpty {
                Text("Сохраните рецепт, адрес или другую подсказку для этого списка.")
                    .font(.footnote)
                    .foregroundStyle(palette.muted)
            }
            ForEach(notes) { note in
                noteRow(note, in: list.id)
            }
        } header: {
            // At accessibility sizes the button goes under the title, so neither word breaks.
            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
                : AnyLayout(HStackLayout())
            layout {
                Text("Заметки")
                    .font(.title3.weight(design.sectionWeight))
                    .headingTypeSize()
                    .foregroundStyle(palette.ink)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityAddTraits(.isHeader)
                Button {
                    openNote(in: list.id, note: nil)
                } label: {
                    Label("Заметка", systemImage: "plus")
                        .font(.subheadline.weight(.semibold))
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(palette.action)
                .accessibilityLabel("Новая заметка")
                .accessibilityIdentifier("new-note")
            }
            .textCase(nil)
        }
        .listRowBackground(palette.card)
    }

    private func noteRow(_ note: ShoppingNote, in listID: UUID) -> some View {
        let lines = note.text.split(maxSplits: 1, whereSeparator: \.isNewline)
        return Button {
            openNote(in: listID, note: note)
        } label: {
            HStack(spacing: 12) {
                SymbolTile(symbol: "note.text", color: palette.peach, size: 34)
                    .hiddenAtAccessibilitySizes()
                VStack(alignment: .leading, spacing: 3) {
                    Text(lines.first.map(String.init) ?? note.text)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(2)
                    if lines.count > 1 {
                        Text(String(lines[1]))
                            .font(.footnote)
                            .foregroundStyle(palette.muted)
                            .lineLimit(2)
                    }
                    RecordAuthor(id: note.authorID)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 4)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(palette.muted)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("open-note-\(note.id)")
    }

    private func openNote(in listID: UUID, note: ShoppingNote?) {
        itemFocused = false
        editor = .note(listID: listID, note: note)
    }

    @ViewBuilder
    private func checklist(_ list: ShoppingList) -> some View {
        let pending = list.items.filter { !$0.isChecked }
        let checked = list.items.filter(\.isChecked)
        // What is left and the progress are on the list card above.
        Section {
            ForEach(pending) { itemRow($0, in: list) }
            composer(for: list)
        }
        .listRowBackground(palette.card)

        if !checked.isEmpty {
            Section {
                Button {
                    withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.18)) { showChecked.toggle() }
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "checkmark")
                            .font(.caption.weight(.bold))
                            .frame(width: checkSize + 4, height: checkSize + 4)
                            .background(palette.mint, in: Circle())
                            .accessibilityHidden(true)
                            .hiddenAtAccessibilitySizes()
                        Text("Отмечено")
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                            .layoutPriority(1)
                        Text(checked.count, format: .number)
                            .font(.caption.weight(.bold))
                            .monospacedDigit()
                            .padding(.horizontal, 8)
                            .padding(.vertical, 2)
                            .background(palette.softNeutral, in: Capsule())
                            .fixedSize()
                        Spacer(minLength: 0)
                        Image(systemName: showChecked ? "chevron.up" : "chevron.down")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(palette.muted)
                            .accessibilityHidden(true)
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text("Отмечено: \(checked.count)"))
                .accessibilityAddTraits(.isButton)
                .accessibilityValue(showChecked ? LocalizedStringKey("Развёрнуто") : LocalizedStringKey("Свёрнуто"))
                .accessibilityIdentifier("shopping-checked")
                if showChecked {
                    ForEach(checked) { itemRow($0, in: list) }
                    Button {
                        updateChecklist { store.resetCheckedItems(in: list.id) }
                    } label: {
                        Label("Снять все отметки", systemImage: "arrow.uturn.backward")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(palette.action)
                            .frame(minHeight: 44)
                    }
                    .buttonStyle(.plain)
                    Button(role: .destructive) {
                        updateChecklist { store.offerUndo(store.deleteCheckedItems(in: list.id)) }
                    } label: {
                        Label("Удалить отмеченные", systemImage: "trash")
                            .font(.subheadline.weight(.semibold))
                            .frame(minHeight: 44)
                            .foregroundStyle(.red)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("delete-checked-items")
                }
            }
            .listRowBackground(palette.card)
        }
    }

    private func itemRow(_ item: ShoppingItem, in list: ShoppingList) -> some View {
        Button {
            withAnimation(reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.72)) {
                store.toggleItem(item.id, in: list.id)
            }
            Haptics.play(.selection)
        } label: {
            HStack(spacing: dynamicTypeSize.isAccessibilitySize ? 6 : 12) {
                ShoppingCheckMark(checked: item.isChecked)
                Text(verbatim: item.name)
                    .strikethrough(item.isChecked)
                    .contentTransition(.interpolate)
                    .multilineTextAlignment(.leading)
                    .layoutPriority(1)
                Spacer(minLength: 0)
                if let quantity = item.quantity, !quantity.cleaned.isEmpty {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(verbatim: quantity.cleaned)
                            .font(.caption)
                            .multilineTextAlignment(.trailing)
                            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                            .foregroundStyle(palette.muted)
                        completionLabel(item)
                    }
                    .frame(maxWidth: 120, alignment: .trailing)
                    .layoutPriority(2)
                } else {
                    completionLabel(item)
                }
            }
            .frame(minHeight: 48)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(item.isChecked ? palette.muted : palette.ink)
        .accessibilityIdentifier("shopping-\(item.name)")
        .accessibilityValue(item.isChecked ? LocalizedStringKey("Отмечено") : LocalizedStringKey("Не отмечено"))
        .accessibilityAction(named: Text("Подробности пункта")) { openItemDetails(item) }
        .contextMenu {
            Button("Подробности пункта", systemImage: "info.circle") { openItemDetails(item) }
        } preview: {
            itemDetails(item)
                .frame(width: 290)
                .fixedSize(horizontal: false, vertical: true)
                .background(palette.card)
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        }
        .listRowInsets(EdgeInsets(top: 3, leading: 20, bottom: 3, trailing: 20))
        .swipeActions(allowsFullSwipe: false) {
            Button("Удалить", systemImage: "trash", role: .destructive) {
                store.offerUndo(store.deleteItem(item.id, from: list.id))
            }
            Button("Изменить пункт", systemImage: "pencil") {
                itemFocused = false
                itemName = recognizeQuantity ? itemTitle(item) : item.name
                itemEdit = ItemEdit(listID: list.id, itemID: item.id)
                showItemEdit = true
            }
            .tint(palette.action)
        }
    }

    @ViewBuilder
    private func completionLabel(_ item: ShoppingItem) -> some View {
        if showsCompletionAttribution, item.isChecked, let date = item.checkedAt {
            let time = clock(date)
            let label = store.authorName(item.checkedByID).map { "\($0) · \(time)" } ?? time
            Text(verbatim: label)
                .font(.caption2)
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .truncationMode(.middle)
                .foregroundStyle(palette.muted)
                .accessibilityIdentifier("shopping-completion")
        }
    }

    private func itemTitle(_ item: ShoppingItem) -> String {
        guard let quantity = item.quantity, !quantity.cleaned.isEmpty else { return item.name }
        return "\(item.name) \(quantity.cleaned)"
    }

    private func itemDetails(_ item: ShoppingItem) -> ShoppingItemDetails {
        ShoppingItemDetails(item: item, author: store.authorName(item.authorID),
                            checkedBy: store.authorName(item.checkedByID), palette: palette)
    }

    private func openItemDetails(_ item: ShoppingItem) {
        itemFocused = false
        editor = .itemDetails(item)
    }

    private func updateChecklist(_ update: () -> Void) {
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.18), update)
    }

    private func composer(for list: ShoppingList) -> some View {
        let draft = Binding(
            get: { drafts[list.id, default: ""] },
            set: {
                drafts[list.id] = $0
                duplicateNotice = false
            }
        )
        let canAdd = !draft.wrappedValue.cleaned.isEmpty
        let suggestions = showShoppingSuggestions && itemFocused ? list.suggestions(for: draft.wrappedValue) : []
        return VStack(alignment: .leading, spacing: 4) {
            composerControls(for: list.id, draft: draft, canAdd: canAdd)
            if duplicateNotice {
                Text("Уже в списке")
                    .font(.footnote)
                    .foregroundStyle(palette.muted)
                    .accessibilityIdentifier("shopping-duplicate")
            }
            ForEach(suggestions, id: \.self) { name in
                Button {
                    addItems([name], to: list.id, recognizeQuantity: false)
                } label: {
                    Label { Text(verbatim: name) } icon: { Image(systemName: "plus") }
                        .font(.subheadline)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(palette.action)
                .accessibilityIdentifier("shopping-suggestion-\(name)")
            }
        }
        .listRowInsets(EdgeInsets(top: 3, leading: 20, bottom: 3, trailing: 20))
    }

    private func composerControls(for listID: UUID, draft: Binding<String>, canAdd: Bool) -> some View {
        HStack(spacing: 12) {
            Button {
                itemFocused = true
            } label: {
                Image(systemName: "plus")
                    .font(.footnote.weight(.bold))
                    .frame(width: checkSize, height: checkSize)
                    .background(palette.selection, in: Circle())
                    .foregroundStyle(palette.ink)
            }
            .buttonStyle(.plain)
            .accessibilityHidden(true)

            // At accessibility sizes the long hint was cut off in the one-line field; a short one fits.
            ShoppingInputField(text: draft, focused: $itemFocused,
                               placeholder: dynamicTypeSize.isAccessibilitySize ? String(localized: "Покупка…")
                                   : String(localized: "Добавить покупку…"), palette: palette) {
                if canAdd { submitItems(to: listID) } else { itemFocused = false }
            }
            .frame(minHeight: 48)

            if canAdd {
                Button {
                    submitItems(to: listID)
                } label: {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.title3.weight(design.sectionWeight))
                        .frame(minWidth: 44, minHeight: 44)
                        .foregroundStyle(palette.action)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Добавить покупку…")
                .accessibilityIdentifier("shopping-add-item")
            }

            if itemFocused {
                Button {
                    drafts.removeValue(forKey: listID)
                    itemFocused = false
                } label: {
                    Text("Отмена")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(palette.action)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("shopping-cancel-item")
            }
        }
    }

    private func submitItems(to id: UUID) {
        addItems(ShoppingQuickEntry.names(in: drafts[id, default: ""]), to: id, recognizeQuantity: recognizeQuantity)
    }

    private func addItems(_ names: [String], to id: UUID, recognizeQuantity: Bool) {
        guard !names.isEmpty else { return }
        duplicateNotice = store.addItems(names, to: id, recognizeQuantity: recognizeQuantity)
        if duplicateNotice {
            AccessibilityNotification.Announcement(String(localized: "Уже в списке")).post()
        }
        drafts.removeValue(forKey: id)
        itemFocused = true
    }
}
