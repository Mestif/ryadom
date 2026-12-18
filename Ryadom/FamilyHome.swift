import SwiftUI

private enum Section: String, CaseIterable, Identifiable {
    case today, expenses, calendar, lists
    var id: String { rawValue }
    var title: LocalizedStringKey {
        switch self {
        case .today: "Сегодня"
        case .expenses: "Финансы"
        case .calendar: "Напоминания"
        case .lists: "Списки"
        }
    }
    var icon: String {
        switch self {
        case .today: "house"
        case .expenses: "chart.bar.xaxis"
        case .calendar: "bell"
        case .lists: "checklist"
        }
    }
}

private enum HomeSheet: Identifiable {
    case entry(LedgerEntry?), operation(LedgerEntry), eventCard(FamilyEvent), newIncome, event(FamilyEvent?, day: Date? = nil), budget(Date), inbox, settings, newShoppingList
    var id: String {
        switch self {
        case .entry(let entry): "entry-\(entry?.id.uuidString ?? "new")"
        case .operation(let entry): "operation-\(entry.id.uuidString)"
        case .eventCard(let event): "event-card-\(event.id.uuidString)"
        case .newIncome: "entry-new-income"
        case .event(let event, _): "event-\(event?.id.uuidString ?? "new")"
        case .budget: "budget"
        case .inbox: "inbox"
        case .settings: "settings"
        case .newShoppingList: "new-shopping-list"
        }
    }
}

/// Wide iPad windows split «Финансы» and «Отчёты» into two columns. Split View, Slide Over and portrait iPad mini
/// stay in one column, like the iPhone.
enum FinanceColumns {
    static let minimumWidth: CGFloat = 900

    static func fit(width: CGFloat, sizeClass: UserInterfaceSizeClass?) -> Bool {
        sizeClass == .regular && width >= minimumWidth
    }
}

/// Keeps a full-width list at the page width of the other tabs (560 pt plus the list's own insets) on a wide window.
private struct ReadableListWidth: ViewModifier {
    @State private var width: CGFloat = 0
    static let phoneMargin: CGFloat = 16
    var margin = phoneMargin
    var page: CGFloat = 600

    func body(content: Content) -> some View {
        content
            // Never below the inset list's own margin, or the cards run edge to edge on a phone.
            .contentMargins(.horizontal, max(margin, (width - page) / 2), for: .scrollContent)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    }
}

extension View {
    func readableListWidth() -> some View { modifier(ReadableListWidth()) }
    /// A plain list of cards, like «Напоминания»: the 22 pt margins and 560 pt page of the scrolling tabs.
    func readablePlainListWidth() -> some View { modifier(ReadableListWidth(margin: 22, page: 560)) }
}

struct FamilyHome: View {
    @AppStorage(ReminderTracking.enabledKey) private var tracksReminders = false
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appPalette) private var palette
    @Environment(\.appDesign) private var design
    @Environment(FamilyStore.self) private var store
    @Environment(FamilySyncCoordinator.self) private var synchronization
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var section = Section.today
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var windowWidth: CGFloat = 0
    @State private var sheet: HomeSheet?
    @State private var expensePeriod = ExpensePeriod.month
    @State private var expenseDate = Date.now
    @State private var listToOpen: UUID?
    /// «Последние операции → Все»: the full history over «Сегодня», with the way back.
    @State private var allOperationsShown = false
    @State private var reminderOpenRequest = ReminderOpenRequest.shared
    @AppStorage(TodayRemindersStyle.storageKey) private var remindersStyle = TodayRemindersStyle.stack
    @AppStorage(TodayShoppingStyle.storageKey) private var shoppingStyle = TodayShoppingStyle.stack
    @State private var remindersExpanded = false
    @State private var shoppingExpanded = false
    @State private var shoppingInputFocused = false

    var body: some View {
        Group {
            if #available(iOS 26.0, *) {
                TabView(selection: $section) {
                    ForEach(Section.allCases) { tab in
                        Tab(tab.title, systemImage: tab.icon, value: tab) {
                            glassPage(for: tab)
                        }
                    }
                }
                .tabBarMinimizeBehavior(.never)
            } else {
                ZStack {
                    // A fresh page per tab keeps scroll and page state separate; the change cross-fades.
                    dashboardPage(for: section)
                        .id(section)
                        .transition(.opacity)
                }
                .animation(reduceMotion ? .linear(duration: 0.12) : .easeInOut(duration: 0.22), value: section)
                    .deletionUndo()
                    // Without a navigation stack before iOS 26 the history comes up as a sheet.
                    .sheet(isPresented: $allOperationsShown) {
                        NavigationStack {
                            allOperations
                                .toolbar {
                                    ToolbarItem(placement: .confirmationAction) {
                                        Button("Готово") { allOperationsShown = false }
                                    }
                                }
                        }
                    }
                    .safeAreaInset(edge: .bottom, spacing: 0) {
                        if !shoppingInputFocused { tabBar }
                    }
            }
        }
        .tint(palette.action)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { windowWidth = $0 }
        .onReceive(NotificationCenter.default.publisher(for: ExpenseOpenRequest.notification)) { _ in
            openExpenseFromSystem()
        }
        .onAppear { openExpenseFromSystem() }
        #if DEBUG
        .onAppear { if let tab = PromoDemo.initialTab.flatMap(Section.init(rawValue:)) { section = tab } }
        #endif
        .onReceive(NotificationCenter.default.publisher(for: RemindersWidgetOpenRequest.notification)) { _ in
            openRemindersWidgetRequest()
        }
        .onAppear { openRemindersWidgetRequest() }
        .onOpenURL { url in
            if let target = RemindersWidgetLink.target(of: url) {
                openFromRemindersWidget(target)
                return
            }
            guard let id = ShoppingActivityAttributes.shoppingListID(for: url) else { return }
            sheet = nil
            listToOpen = store.list(id)?.id
            section = .lists
        }
        .onChange(of: reminderOpenRequest.eventID, initial: true) { _, id in
            guard let id else { return }
            reminderOpenRequest.eventID = nil
            guard let event = store.events.first(where: { $0.id == id }) else { return }
            shoppingInputFocused = false
            // A notification opens the reminder's card, as on «Сегодня»; «Редактировать» there opens the form.
            sheet = .eventCard(event)
        }
        .sheet(item: $sheet) { route in
            Group {
                switch route {
                case .entry(let entry):
                    if let entry {
                        EntryDetails(entry: entry)
                    } else {
                        EntryEditor()
                    }
                case .operation(let entry):
                    // «Редактировать» swaps the short sheet for the full form.
                    OperationCard(entry: entry) { sheet = .entry(entry) }
                case .eventCard(let event):
                    // «Редактировать» swaps the card for the form of «Напоминания»; saving closes it.
                    EventCard(event: event) { sheet = .event($0) }
                case .newIncome:
                    EntryEditor(initialKind: .income)
                case .event(let event, let day):
                    EventEditor(event: event, day: day, defaultMemberID: store.myMember?.id)
                case .budget(let month): BudgetEditor(month: month)
                case .inbox: InboxPage()
                case .settings: SettingsPage()
                case .newShoppingList:
                    ListEditor { id in
                        listToOpen = id
                        section = .lists
                    }
                }
            }
            .presentationDragIndicator(.visible)
        }
    }

    private func openExpenseFromSystem() {
        guard ExpenseOpenRequest.shared.pending else { return }
        ExpenseOpenRequest.shared.pending = false
        shoppingInputFocused = false
        sheet = .entry(nil)
    }

    private func openRemindersWidgetRequest() {
        guard let url = RemindersWidgetOpenRequest.shared.pending else { return }
        RemindersWidgetOpenRequest.shared.pending = nil
        if let target = RemindersWidgetLink.target(of: url) { openFromRemindersWidget(target) }
    }

    /// The widget «Напоминания»: a line opens its card, the heading or an empty spot the tab, «+» the form.
    private func openFromRemindersWidget(_ target: RemindersWidgetLink.Target) {
        shoppingInputFocused = false
        switch target {
        case .tab:
            sheet = nil
            section = .calendar
        case .new:
            section = .calendar
            sheet = .event(nil)
        case .card(let id, let occurrence):
            store.rollEventSeries()
            let resolved = store.eventID(id, at: occurrence)
            if let event = store.events.first(where: { $0.id == resolved }) {
                sheet = .eventCard(event)
            } else {
                sheet = nil
                section = .calendar
            }
        }
    }

    @ViewBuilder
    private func dashboardPage(for tab: Section) -> some View {
        if tab == .lists {
            ListsPage(listToOpen: $listToOpen, itemFocused: $shoppingInputFocused, visible: section == .lists)
                .safeAreaInset(edge: .top, spacing: 0) {
                    if #unavailable(iOS 26.0) {
                        masthead
                            .padding(.horizontal, 22)
                            .padding(.vertical, 6)
                            .background(palette.paper)
                    }
                }
        } else if tab == .calendar {
            // A list, so a reminder has the swipes of a shopping item.
            CalendarPage(add: { sheet = .event(nil, day: $0) }, show: { sheet = .eventCard($0) })
                .safeAreaInset(edge: .top, spacing: 0) {
                    if #unavailable(iOS 26.0) {
                        masthead
                            .padding(.horizontal, 22)
                            .padding(.vertical, 6)
                            .background(palette.paper)
                    }
                }
        } else if tab == .expenses, FinanceColumns.fit(width: windowWidth, sizeClass: sizeClass) {
            ExpensesPage(
                interval: expensePeriod.interval(containing: expenseDate),
                scroll: nil,
                columns: true,
                newExpense: { sheet = .entry(nil) },
                edit: { sheet = .operation($0) }
            ) { expensesHeader }
            .scrollIndicators(.hidden)
            .background(palette.paper.ignoresSafeArea())
            .foregroundStyle(palette.ink)
        } else {
            dashboardScroll(for: tab)
        }
    }

    @ViewBuilder private var expensesHeader: some View {
        if #unavailable(iOS 26.0) {
            masthead
            PageTitle(title: "Финансы")
        }
        SyncRefreshNote()
        expenseCard
    }

    private func dashboardScroll(for tab: Section) -> some View {
        ScrollViewReader { scroll in
            ScrollView {
                Group {
                    if tab == .expenses {
                        ExpensesPage(
                            interval: expensePeriod.interval(containing: expenseDate),
                            scroll: scroll,
                            newExpense: { sheet = .entry(nil) },
                            edit: { sheet = .operation($0) }
                        ) { expensesHeader }
                    } else {
                        VStack(alignment: .leading, spacing: 20) {
                            if #unavailable(iOS 26.0) { masthead }
                            SyncRefreshNote()
                            if tab == .today { today }
                        }
                    }
                }
                .frame(maxWidth: 560, alignment: .leading)
                .padding(.horizontal, 22)
                .padding(.top, 6)
                .padding(.bottom, 22)
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.automatic)
            .familyRefresh()
        }
        .scrollIndicators(.hidden)
        .background(palette.paper.ignoresSafeArea())
        .foregroundStyle(palette.ink)
    }

    /// A compact title centred between the glass buttons, so the bar and the cards below share one layout in every design.
    @available(iOS 26.0, *)
    private func glassPage(for tab: Section) -> some View {
        NavigationStack {
            Group {
                if tab == .today {
                    dashboardPage(for: tab).navigationSubtitle(Text(longDate(.now).capitalizedFirstLetter))
                } else {
                    dashboardPage(for: tab)
                }
            }
            .deletionUndo()
            .navigationTitle(tab.title)
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(isPresented: tab == .today ? $allOperationsShown : .constant(false)) { allOperations }
            .toolbarVisibility(shoppingInputFocused ? .hidden : .automatic, for: .tabBar)
            .toolbar {
                if tab == .today {
                    ToolbarItem(placement: .topBarLeading) {
                        AppMark(size: 26)
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel("Рядом")
                            .accessibilityIdentifier("app-mark")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    settingsButton
                }
            }
        }
        // A new navigation bar picks up the heading weight of the chosen design.
        .id(design)
    }

    /// The same history as on «Финансы», from every date, with its search and filters.
    private var allOperations: some View {
        ScrollViewReader { scroll in
            ScrollView {
                ExpensesPage(
                    interval: ExpensePeriod.month.interval(containing: .now),
                    scroll: scroll,
                    historyOnly: true,
                    newExpense: { sheet = .entry(nil) },
                    edit: { sheet = .operation($0) }
                ) { EmptyView() }
                .frame(maxWidth: 560, alignment: .leading)
                .padding(.horizontal, 22)
                .padding(.top, 6)
                .padding(.bottom, 22)
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.automatic)
        }
        .scrollIndicators(.hidden)
        .background(palette.paper.ignoresSafeArea())
        .foregroundStyle(palette.ink)
        .navigationTitle("Все операции")
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("all-operations-page")
    }

    private var masthead: some View {
        HStack {
            HStack(spacing: 8) {
                AppMark(size: 30).accessibilityHidden(true)
                Text("Рядом").font(.headline.weight(.semibold))
            }
            Spacer()
            settingsButton.buttonStyle(.plain)
        }
    }

    private var settingsButton: some View {
        Button {
            shoppingInputFocused = false
            sheet = .settings
        } label: {
            if #available(iOS 26.0, *) {
                Image(systemName: "gearshape")
                    .foregroundStyle(palette.ink)
                    .overlay(alignment: .topTrailing) {
                        syncProblemDot.offset(x: 4, y: -3)
                    }
            } else {
                Image(systemName: "gearshape")
                    .font(.system(size: 16, weight: .semibold))
                    .frame(width: 44, height: 44)
                    .background(palette.card, in: Circle())
                    .overlay { Circle().strokeBorder(palette.line) }
                    .overlay(alignment: .topTrailing) { syncProblemDot.padding(5) }
            }
        }
        .accessibilityLabel("Настройки")
        .accessibilityValue(synchronization.problem == nil ? "" : "Синхронизация требует внимания")
        .accessibilityIdentifier("open-settings")
    }

    @ViewBuilder
    private var syncProblemDot: some View {
        if synchronization.problem != nil {
            Circle().fill(palette.action).frame(width: 8, height: 8)
                .accessibilityHidden(true)
        }
    }

    private var today: some View {
        let date = Date.now
        return VStack(alignment: .leading, spacing: 17) {
            if #unavailable(iOS 26.0) {
                PageTitle(title: "Сегодня", subtitle: Text(longDate(.now).capitalizedFirstLetter))
            }
            ExpenseOverviewCard(
                period: .constant(.month),
                date: .constant(date),
                editBudget: { sheet = .budget(date) },
                newExpense: { sheet = .entry(nil) },
                newIncome: { sheet = .newIncome },
                openCurrentMonth: openFinance
            )
            InboxBanner(count: store.inbox.count) { sheet = .inbox }
            Text("Напоминания и списки").font(.title3.weight(design.headingWeight))
            .headingTypeSize()
            .padding(.top, 4)
            .accessibilityAddTraits(.isHeader)
            familyThings
            recentEntries
        }
    }

    /// «Операции за сегодня»: every operation of today, newest first, however many, with today's spending on the right.
    /// No operations today: a short line and «Добавить расход», never yesterday's instead. A new day starts at midnight
    /// without reopening the app.
    private var recentEntries: some View {
        TimelineView(.everyMinute) { context in
            todayOperations(store.operations(on: context.date))
        }
    }

    private func todayOperations(_ today: [LedgerEntry]) -> some View {
        let header = dynamicTypeSize.stack(spacing: 0)
        let row = dynamicTypeSize.stack(spacing: dynamicTypeSize.isAccessibilitySize ? 2 : 10)
        let spent = store.spentInPrimaryCurrency(today)
        return VStack(alignment: .leading, spacing: 8) {
            header {
                Text("Операции за сегодня").font(.title3.weight(design.headingWeight)).accessibilityAddTraits(.isHeader)
                    .headingTypeSize()
                Spacer(minLength: 0)
                HStack(spacing: 4) {
                    if spent > 0 {
                        Text(verbatim: "−\(money(spent, in: store.currency))")
                            .font(.subheadline.weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(palette.muted)
                            .amountOnOneLine()
                            .accessibilityLabel(Text("Расходы за сегодня"))
                            .accessibilityValue(money(spent, in: store.currency))
                            .accessibilityIdentifier("today-spent")
                    }
                    if !store.entries.isEmpty {
                        // The 44 pt frame is inside the label, so the whole of it takes the tap, not just the word.
                        Button { allOperationsShown = true } label: {
                            Text("Все")
                                .font(.subheadline.weight(.semibold))
                                .frame(minWidth: 44, minHeight: 44, alignment: dynamicTypeSize.isAccessibilitySize ? .leading : .center)
                                .contentShape(Rectangle())
                        }
                        .accessibilityIdentifier("today-all-operations")
                    }
                }
            }
            if today.isEmpty {
                EmptyNotice(title: store.entries.isEmpty ? "Пока нет расходов" : "Сегодня операций нет", symbol: "creditcard",
                            action: .init(title: "Добавить расход", id: "empty-add-expense") { sheet = .entry(nil) },
                            id: "empty-today-operations")
            } else {
                VStack(spacing: 0) {
                    ForEach(today) { entry in
                        let category = store.category(for: entry)
                        Button { sheet = .operation(entry) } label: {
                            row {
                                SymbolTile(symbol: category.displayIcon, color: category.style.tint(in: palette), size: 31)
                                    .hiddenAtAccessibilitySizes()
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(category.title)
                                        .font(.subheadline.weight(.medium))
                                    EntryByline(entry: entry)
                                }
                                .multilineTextAlignment(.leading)
                                Spacer(minLength: 4)
                                ExpenseAmount(entry: entry)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 12).padding(.vertical, 7)
                            .contentShape(Rectangle())
                            .accessibilityElement(children: .combine)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("today-operation")
                        if entry.id != today.last?.id { Divider().padding(.leading, dynamicTypeSize.isAccessibilitySize ? 12 : 50) }
                    }
                }
                .modifier(Card())
            }
        }
    }

    private func openFinance() {
        expensePeriod = .month
        expenseDate = .now
        section = .expenses
    }

    private var expenseCard: ExpenseOverviewCard {
        ExpenseOverviewCard(
            period: $expensePeriod,
            date: $expenseDate,
            editBudget: { sheet = .budget(expenseDate) },
            newExpense: { sheet = .entry(nil) },
            newIncome: { sheet = .newIncome }
        )
    }

    /// Two thin plates over the whole width: «Напоминания» (the nearest one with the rest of today and tomorrow in a
    /// stack, or all of them, as chosen in «Внешний вид») and the active list.
    private var familyThings: some View {
        TimelineView(.periodic(from: .now, by: 60)) { context in
            VStack(spacing: 8) {
                remindersPlate(store.soonEvents(after: context.date, tracksDone: tracksReminders), now: context.date)
                shoppingPlate
            }
        }
    }

    /// Reminders of today and tomorrow (or the next one). «Стопкой»: the nearest one, and «+N» with a card or two
    /// peeking underneath, like folded notifications; «+N» or the heading opens the rest in place. «Все на день»: all
    /// of them under «Сегодня» and «Завтра». A row opens the reminder's card.
    @ViewBuilder
    private func remindersPlate(_ events: [FamilyEvent], now: Date) -> some View {
        if let first = events.first {
            let folds = remindersStyle == .stack && events.count > 1
            let folded = folds && !remindersExpanded
            VStack(alignment: .leading, spacing: 0) {
                remindersHeading(folds: folds)
                if folded || events.count == 1 {
                    HStack(spacing: 4) {
                        reminderRow(first, showsDay: !Calendar.current.isDateInToday(first.date), now: now, chevron: !folded)
                        if folded { Button { toggleReminders() } label: {
                            Text(verbatim: "+\(events.count - 1)")
                                .font(.subheadline.weight(.semibold))
                                .monospacedDigit()
                                .padding(.horizontal, 10)
                                .frame(minWidth: 44, minHeight: 28)
                                .background(palette.selection, in: Capsule())
                                .frame(minHeight: 44)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Text("Ещё \(events.count - 1), показать"))
                        .accessibilityIdentifier("home-events-expand") }
                    }
                } else {
                    let overdue = events.filter { $0.hasPassed(at: now) }
                    if !overdue.isEmpty {
                        Text("Просрочено")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(palette.muted)
                            .padding(.top, 4)
                            .accessibilityAddTraits(.isHeader)
                        ForEach(overdue) { reminderRow($0, showsDay: true, now: now) }
                    }
                    let days = Dictionary(grouping: events.filter { !$0.hasPassed(at: now) }) { Calendar.current.startOfDay(for: $0.date) }
                        .sorted { $0.key < $1.key }
                    ForEach(days, id: \.key) { day, events in
                        Text(calendarLabel(day))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(palette.muted)
                            .padding(.top, 4)
                            .accessibilityAddTraits(.isHeader)
                        ForEach(events) { reminderRow($0, showsDay: false, now: now) }
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 4)
            .frame(maxWidth: .infinity, alignment: .leading)
            .modifier(Card())
            .background(alignment: .bottom) { if folded { foldedStack(count: events.count - 1) } }
            .padding(.bottom, folded ? (events.count > 2 ? 14 : 7) : 0)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("home-events")
        } else {
            thinPlate(icon: "bell", tone: palette.peach, title: String(localized: "Напоминания"),
                      detail: String(localized: "Добавьте напоминание")) { section = .calendar }
                .accessibilityIdentifier("home-events-empty")
        }
    }

    /// «Напоминания» with a small bell; in a stack it also folds and unfolds the block.
    @ViewBuilder
    private func remindersHeading(folds: Bool) -> some View {
        let label = HStack(spacing: 8) {
            smallBadge("bell", tone: palette.peach)
            Text("Напоминания").font(.subheadline.weight(.semibold))
            Spacer(minLength: 4)
            if folds && remindersExpanded {
                Label("Свернуть", systemImage: "chevron.up")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(palette.action)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .contentShape(Rectangle())
        if folds {
            Button { toggleReminders() } label: { label }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Напоминания"))
                .accessibilityValue(Text(remindersExpanded ? "Развёрнуто" : "Свёрнуто"))
                .accessibilityHint(Text(remindersExpanded ? "Свернуть" : "Показать все"))
                .accessibilityIdentifier("home-events-heading")
        } else {
            label
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("home-events-heading")
        }
    }

    private func toggleReminders() {
        withAnimation(.snappy(duration: 0.3)) { remindersExpanded.toggle() }
    }

    /// «16:30  Приём у врача», with «Завтра ·» in front when the folded row is not today's; one whose time has
    /// passed says «Не выполнено · вчера, 16:30» in the warning colour.
    private func reminderRow(_ event: FamilyEvent, showsDay: Bool, now: Date, chevron: Bool = true) -> some View {
        let row = dynamicTypeSize.stack(spacing: dynamicTypeSize.isAccessibilitySize ? 2 : 10, rowAlignment: .firstTextBaseline)
        let overdue = event.hasPassed(at: now)
        let time = overdue ? overdueLabel(event, now: now)
            : showsDay ? "\(calendarLabel(event.date)) · \(eventTime(event))" : eventTime(event)
        return Button { sheet = .eventCard(event) } label: {
            HStack(spacing: 8) {
                row {
                    Text(verbatim: time)
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(overdue ? AnyShapeStyle(palette.overLimit(colorScheme)) : AnyShapeStyle(.primary))
                    HStack(spacing: 4) {
                        Text(verbatim: event.title)
                            .font(.subheadline)
                            .multilineTextAlignment(.leading)
                            .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                        if event.recurrence != nil {
                            Image(systemName: "repeat").font(.caption2).foregroundStyle(palette.muted)
                                .accessibilityHidden(true)
                        }
                    }
                }
                Spacer(minLength: 0)
                if chevron {
                    Image(systemName: "chevron.right").font(.caption.weight(.semibold))
                        .foregroundStyle(palette.muted)
                        .hiddenAtAccessibilitySizes()
                        .accessibilityHidden(true)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: overdue ? "\(time), \(event.title)"
                                 : "\(calendarLabel(event.date)), \(eventTime(event)), \(event.title)\(event.recurrence.map { ", " + $0.label() } ?? "")"))
        .accessibilityIdentifier(overdue ? "home-event-overdue" : "home-event")
    }

    /// One or two cards peeking from under the plate, narrower each, as iOS folds notifications.
    private func foldedStack(count: Int) -> some View {
        let radius = design.cardRadius
        func layer(inset: CGFloat, drop: CGFloat, shade: Double) -> some View {
            RoundedRectangle(cornerRadius: radius)
                .fill(palette.card)
                .overlay { RoundedRectangle(cornerRadius: radius).fill(palette.ink.opacity(shade)) }
                .overlay { RoundedRectangle(cornerRadius: radius).strokeBorder(palette.line, lineWidth: 1) }
                .shadow(color: .black.opacity(0.06), radius: 2, y: 1)
                .padding(.horizontal, inset)
                .offset(y: drop)
        }
        return ZStack {
            if count > 1 { layer(inset: 26, drop: 14, shade: 0.08) }
            layer(inset: 13, drop: 7, shade: 0.04)
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    @ViewBuilder
    private var shoppingPlate: some View {
        let lists = store.dashboardPendingShoppingLists
        if let first = lists.first {
            let folds = shoppingStyle == .stack && lists.count > 1
            let folded = folds && !shoppingExpanded
            VStack(alignment: .leading, spacing: 0) {
                if folded {
                    Button { toggleShopping() } label: { shoppingRowLabel(first, more: lists.count - 1) }
                        .buttonStyle(.plain)
                        .accessibilityValue(Text("Ещё \(lists.count - 1)"))
                        .accessibilityHint(Text("Показать все"))
                        .accessibilityIdentifier("home-shopping")
                } else {
                    if folds {
                        Button { toggleShopping() } label: {
                            HStack {
                                Text("Списки").font(.subheadline.weight(.semibold))
                                Spacer(minLength: 4)
                                Label("Свернуть", systemImage: "chevron.up")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(palette.action)
                            }
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Text("Списки"))
                        .accessibilityValue(Text("Развёрнуто"))
                        .accessibilityHint(Text("Свернуть"))
                        .accessibilityIdentifier("home-shopping-heading")
                    }
                    ForEach(lists) { list in
                        Button { openShoppingList(list) } label: { shoppingRowLabel(list) }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier(lists.count == 1 ? "home-shopping" : "home-shopping-row")
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 2)
            .modifier(Card())
            .background(alignment: .bottom) {
                if folded { foldedStack(count: lists.count - 1) }
            }
            .padding(.bottom, folded ? (lists.count > 2 ? 14 : 7) : 0)
            .onChange(of: shoppingStyle) { shoppingExpanded = false }
        } else {
            emptyShoppingPlate
        }
    }

    private func toggleShopping() {
        withAnimation(.snappy(duration: 0.3)) { shoppingExpanded.toggle() }
    }

    private func shoppingRowLabel(_ list: ShoppingList, more: Int = 0) -> some View {
        let line = dynamicTypeSize.stack(spacing: 2, rowAlignment: .firstTextBaseline)
        return HStack(spacing: 8) {
            smallBadge(list.displayIcon, tone: palette.mint)
                .hiddenAtAccessibilitySizes()
            line {
                Text(verbatim: list.name).font(.subheadline.weight(.semibold))
                if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: 6) }
                Text("Осталось · \(list.remaining)").font(.subheadline).foregroundStyle(palette.muted)
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            if more > 0 {
                Text(verbatim: "+\(more)")
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
                    .padding(.horizontal, 8)
                    .frame(minWidth: 34, minHeight: 26)
                    .background(palette.selection, in: Capsule())
                    .accessibilityHidden(true)
            } else {
                Image(systemName: "chevron.right").font(.caption.weight(.semibold))
                    .foregroundStyle(palette.muted)
                    .hiddenAtAccessibilitySizes()
                    .accessibilityHidden(true)
            }
        }
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }

    private var emptyShoppingPlate: some View {
        let list = store.dashboardShoppingList
        return thinPlate(
            icon: list?.displayIcon ?? "basket", tone: palette.mint,
            title: list?.name ?? String(localized: "Списки"),
            detail: list == nil ? String(localized: "Добавить список") : String(localized: "Всё куплено")
        ) {
            if let list {
                openShoppingList(list)
            } else {
                sheet = .newShoppingList
            }
        }
        .accessibilityIdentifier("home-shopping")
    }

    private func openShoppingList(_ list: ShoppingList) {
        store.markListOpened(list.id)
        listToOpen = list.id
        section = .lists
    }

    /// A one-line plate: a small icon, the title and, on the right, the detail; under each other at AX sizes.
    private func thinPlate(icon: String, tone: Color, title: String, detail: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                smallBadge(icon, tone: tone)
                let line = dynamicTypeSize.stack(spacing: 2, rowAlignment: .firstTextBaseline)
                line {
                    Text(verbatim: title).font(.subheadline.weight(.semibold))
                    if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: 6) }
                    Text(verbatim: detail).font(.subheadline).foregroundStyle(palette.muted)
                }
                .multilineTextAlignment(.leading)
                Image(systemName: "chevron.right").font(.caption.weight(.semibold))
                    .foregroundStyle(palette.muted)
                    .hiddenAtAccessibilitySizes()
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 4)
            .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
            .modifier(Card())
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }

    /// The small icon in front of a plate's title, a circle or a rounded tile by design.
    @ViewBuilder
    private func smallBadge(_ icon: String, tone: Color) -> some View {
        switch design {
        case .confident:
            Image(systemName: icon)
                .font(.system(size: 13, weight: .semibold))
                .frame(width: 28, height: 28)
                .background(tone, in: Circle())
                .accessibilityHidden(true)
        case .calmBank:
            SymbolTile(symbol: icon, color: tone, size: 28)
        }
    }

    private var tabBar: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 2), spacing: 4) {
                    ForEach(Section.allCases) { tabButton($0) }
                }
            } else {
                HStack(spacing: 2) {
                    ForEach(Section.allCases) { tabButton($0) }
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 5)
        .background(palette.card.ignoresSafeArea(edges: .bottom))
        .overlay(alignment: .top) {
            Rectangle().fill(palette.line).frame(height: 1).allowsHitTesting(false)
        }
    }

    private func tabButton(_ tab: Section) -> some View {
        Button { section = tab } label: {
            VStack(spacing: 4) {
                Image(systemName: tab.icon)
                    .font(.system(size: 17, weight: .semibold))
                    .frame(width: 50, height: 27)
                    .background(section == tab ? palette.selection : Color.clear, in: Capsule())
                    .accessibilityHidden(true)
                Text(tab.title)
                    .font(.caption2.weight(section == tab ? .bold : .medium))
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
                    .minimumScaleFactor(dynamicTypeSize.isAccessibilitySize ? 0.8 : 0.65)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity, minHeight: 51)
            .contentShape(Rectangle())
            .foregroundStyle(section == tab ? palette.ink : palette.muted)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(section == tab ? .isSelected : [])
        .accessibilityIdentifier("tab-\(tab.rawValue)")
    }
}

/// Payments caught from SMS or Apple Pay that still need a category. Hidden while the inbox is empty.
/// One look in both designs and every card colour: a plain card with the tray, the title and a short note, and the count
/// in the theme's accent on the right with a chevron. Hidden while the inbox is empty.
struct InboxBanner: View {
    @Environment(\.appPalette) private var palette
    @Environment(\.appDesign) private var design
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let count: Int
    var action: () -> Void

    var body: some View {
        if count > 0 {
            Button(action: action) {
                HStack(spacing: 10) {
                    Image(systemName: "tray.full.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(palette.ink)
                        .frame(width: 36, height: 36)
                        .background(palette.peach, in: Circle())
                        .accessibilityHidden(true)
                        .hiddenAtAccessibilitySizes()
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Платежи на проверку")
                            .font(.subheadline.weight(design == .calmBank ? .medium : .semibold))
                        Text("Ждут категорию")
                            .font(.caption)
                            .foregroundStyle(palette.muted)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 4)
                    Text(count.formatted())
                        .font(.caption.weight(.bold))
                        .monospacedDigit()
                        .contentTransition(.numericText(value: Double(count)))
                        .animation(reduceMotion ? nil : .smooth(duration: 0.4).delay(0.15), value: count)
                        .foregroundStyle(palette.onAction)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .frame(minWidth: 26)
                        .background(palette.action, in: Capsule())
                        .fixedSize()
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(palette.muted)
                        .accessibilityHidden(true)
                }
                .foregroundStyle(palette.ink)
                .padding(.horizontal, 12)
                .padding(.vertical, 11)
                .frame(minHeight: 48)
                .modifier(Card())
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Платежи на проверку: \(count)")
            .accessibilityHint("Ждут категорию")
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier("open-inbox")
        }
    }
}

extension String {
    var capitalizedFirstLetter: String { prefix(1).uppercased() + dropFirst() }
}

/// «Не выполнено · вчера, 16:30»: a reminder whose time has passed, on «Сегодня» and in «Просрочено».
func overdueLabel(_ date: Date, now: Date = .now) -> String {
    String(localized: "Не выполнено · \(overdueDay(date, now: now)), \(clock(date))")
}

/// «Не выполнено · вчера» for an all-day one, with the time for the others.
func overdueLabel(_ event: FamilyEvent, now: Date = .now) -> String {
    guard event.isAllDay else { return overdueLabel(event.date, now: now) }
    return String(localized: "Не выполнено · \(overdueDay(event.date, now: now))")
}

private func overdueDay(_ date: Date, now: Date) -> String {
    let calendar = Calendar.current
    return calendar.isDate(date, inSameDayAs: now) ? String(localized: "сегодня")
        : calendar.isDate(date, inSameDayAs: calendar.date(byAdding: .day, value: -1, to: now) ?? now) ? String(localized: "вчера")
        : date.formatted(.dateTime.day().month(.abbreviated).locale(appLocale))
}

/// The time of a reminder in a row: «16:30», or «Весь день».
func eventTime(_ event: FamilyEvent) -> String {
    event.isAllDay ? String(localized: "Весь день") : clock(event.date)
}

func calendarLabel(_ date: Date) -> String {
    let calendar = Calendar.current
    if calendar.isDateInToday(date) { return String(localized: "Сегодня") }
    if calendar.isDateInTomorrow(date) { return String(localized: "Завтра") }
    return date.formatted(.dateTime.day().month(.abbreviated).locale(appLocale))
}

/// How «Напоминания» look on «Сегодня», chosen on each phone in «Внешний вид».
enum TodayRemindersStyle: String, CaseIterable, Identifiable {
    /// The nearest one; the rest of today and tomorrow folded under «+N».
    case stack
    /// All of today and tomorrow at once.
    case all

    static let storageKey = "ryadom.todayReminders"

    var id: String { rawValue }
    var title: LocalizedStringKey {
        switch self {
        case .stack: "Стопкой"
        case .all: "Все на день"
        }
    }
}
