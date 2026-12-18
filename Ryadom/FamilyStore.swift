import Foundation
import CryptoKit
import WidgetKit
import Observation
import UserNotifications

enum Category: String, CaseIterable, Identifiable, Codable {
    case groceries, transport, home, family, health, other

    var id: String { rawValue }
    var title: String {
        switch self {
        case .groceries: String(localized: "Продукты")
        case .transport: String(localized: "Транспорт")
        case .home: String(localized: "Дом")
        case .family: String(localized: "Семья")
        case .health: String(localized: "Здоровье")
        case .other: String(localized: "Другое")
        }
    }
    var icon: String {
        switch self {
        case .groceries: "basket"
        case .transport: "tram"
        case .home: "house"
        case .family: "heart"
        case .health: "cross.case"
        case .other: "ellipsis"
        }
    }
}

enum IncomeCategory: String, CaseIterable {
    case salary = "income-salary"
    case sideJob = "income-side-job"
    case gift = "income-gift"
    case refund = "income-refund"
    case other = "income-other"

    var title: String { title(in: .main) }

    func title(in bundle: Bundle) -> String {
        switch self {
        case .salary: String(localized: "Зарплата", bundle: bundle)
        case .sideJob: String(localized: "Подработка", bundle: bundle)
        case .gift: String(localized: "Подарок", bundle: bundle)
        case .refund: String(localized: "Возврат", bundle: bundle)
        case .other: String(localized: "Прочие доходы", bundle: bundle)
        }
    }

    var icon: String {
        switch self {
        case .salary: "banknote"
        case .sideJob: "briefcase"
        case .gift: "gift"
        case .refund: "arrow.uturn.backward"
        case .other: "ellipsis"
        }
    }

    var style: Category {
        switch self {
        case .salary: .groceries
        case .sideJob: .transport
        case .gift: .family
        case .refund: .home
        case .other: .other
        }
    }
}

struct ExpenseCategory: Identifiable, Codable, Equatable {
    let id: String
    var icon: String
    /// The colour tone of the category; the family can change it.
    var style: Category
    /// Empty for a built-in category that keeps its localized title.
    var name: String
    var updatedAt: Date?
    /// `.income` for the family's own income category (and a renamed built-in one); `nil` for expenses, as every
    /// category was before income categories could be edited.
    var kind: EntryKind?

    /// A category of the income form: built-in («Зарплата» …) or the family's own.
    var isIncome: Bool { kind == .income || IncomeCategory(rawValue: id) != nil }

    var title: String {
        guard name.isEmpty else { return name }
        return Category(rawValue: id)?.title ?? StarterExpenseCategory(rawValue: id)?.title ?? IncomeCategory(rawValue: id)?.title ?? ""
    }
    var isBuiltIn: Bool { Category(rawValue: id) != nil || StarterExpenseCategory(rawValue: id) != nil || IncomeCategory(rawValue: id) != nil }

    init(id: String, icon: String, style: Category) {
        self.id = id
        self.icon = icon
        self.style = style
        name = ""
    }

    init(_ category: Category) {
        id = category.rawValue
        icon = category.icon
        style = category
        name = ""
    }

    init(income category: IncomeCategory) {
        id = category.rawValue
        icon = category.icon
        style = category.style
        name = ""
        kind = .income
    }

    init(name: String, icon: String, style: Category, kind: EntryKind = .expense) {
        id = UUID().uuidString
        self.name = name
        self.icon = icon
        self.style = style
        self.kind = kind == .income ? .income : nil
    }
}

enum EntryKind: String, Codable {
    case expense, income, transfer
}

enum Currency: String, CaseIterable, Identifiable, Codable {
    case byn = "BYN", eur = "EUR", usd = "USD", pln = "PLN", rub = "RUB", gbp = "GBP"
    case uah = "UAH", chf = "CHF", czk = "CZK", cad = "CAD", mxn = "MXN", brl = "BRL"

    var id: String { rawValue }
    var title: String { appLocale.localizedString(forCurrencyCode: rawValue) ?? rawValue }
}

enum ExpensePeriod: String, CaseIterable, Identifiable {
    case day, week, month

    var id: String { rawValue }

    var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.firstWeekday = 2
        return calendar
    }

    private var component: Calendar.Component {
        switch self {
        case .day: .day
        case .week: .weekOfYear
        case .month: .month
        }
    }

    func interval(containing date: Date) -> DateInterval {
        calendar.dateInterval(of: component, for: date) ?? DateInterval(start: date, duration: 0)
    }

    func shift(_ date: Date, by count: Int) -> Date {
        calendar.date(byAdding: component, value: count, to: date) ?? date
    }
}

struct LedgerEntry: Identifiable, Codable, Equatable {
    var id = UUID()
    var cents: Int64
    var kind: EntryKind = .expense
    var categoryID: String
    var date: Date = .now
    var note: String = ""
    var currency: Currency?
    var rateDay: String?
    var exchangeRates: ExchangeRateTable?
    var authorID: UUID?
    var importedDetails: ImportedFinanceDetails?
    var updatedAt: Date?
    var accountID: UUID?
    var transfer: AccountTransfer?
    var accountBalanceExcluded: Bool?

    var displayCurrency: Currency { currency ?? .byn }
    var exchangeDay: String { rateDay ?? ExchangeRateTable.dayKey(for: date) }

    private enum CodingKeys: String, CodingKey {
        case id, cents, kind, date, note, currency, rateDay, exchangeRates, authorID, importedDetails, updatedAt, accountID, transfer, accountBalanceExcluded
        case categoryID = "category"
    }
}

struct IncomingPayment: Identifiable, Codable, Equatable {
    var id = UUID()
    var merchant: String
    var cents: Int64
    var date: Date
    var source: String
    var suggestion: Category
    var updatedAt: Date?
    var paymentCurrency: Currency?
    var suggestedCategoryID: String?
    var recurring: RecurringPaymentReview?
    var currency: Currency { paymentCurrency ?? .byn }

    var displaySource: String {
        recurring == nil ? source : String(localized: "Регулярный платёж")
    }
}

struct ActiveListChoice: Codable, Equatable {
    var id: UUID
    var updatedAt: Date
}

struct FamilyMember: Identifiable, Codable, Equatable {
    var id = UUID()
    var name: String
    var updatedAt: Date?
}

struct FamilyEvent: Identifiable, Codable, Equatable {
    var id = UUID()
    var title: String
    var date: Date
    var person: String
    var reminderMinutes: Int?
    var completedAt: Date?
    var completedByID: UUID?
    var comment: String?
    var notificationAt: Date?
    var memberID: UUID?
    var authorID: UUID?
    var updatedAt: Date?
    /// «Повторять»: the record is a series at its nearest time (`EventRecurrence`).
    var recurrence: EventRecurrence?
    /// A time a series left in «Прошедшие»: the series it came from.
    var seriesID: UUID?
    /// «Весь день»: a date without a time, `date` at the start of the day.
    var allDay: Bool?

    mutating func setCompletion(at date: Date?, by memberID: UUID? = nil) {
        completedAt = date
        completedByID = date == nil ? nil : memberID
    }

    var reminderDate: Date? {
        guard completedAt == nil else { return nil }
        if isAllDay {
            // In the morning of its day, or of the day before, at the time of «Напоминать о «весь день» в».
            guard let reminderMinutes, (0...1440).contains(reminderMinutes) else { return nil }
            let calendar = Calendar.current
            let day = calendar.date(byAdding: .day, value: reminderMinutes >= 1440 ? -1 : 0, to: calendar.startOfDay(for: date)) ?? date
            return day.addingTimeInterval(TimeInterval(AllDayReminder.minutes() * 60))
        }
        if let notificationAt { return notificationAt }
        guard let reminderMinutes, (0...1440).contains(reminderMinutes) else { return nil }
        return date.addingTimeInterval(-TimeInterval(reminderMinutes) * 60)
    }

    private var notificationBody: String {
        let summary = (comment ?? "").split(whereSeparator: \.isWhitespace).joined(separator: " ")
        if summary.isEmpty { return String(localized: "Семейное напоминание") }
        return summary.count > 150 ? String(summary.prefix(149)) + "…" : summary
    }

    var notification: JournalReminder? {
        reminderDate.map { JournalReminder(id: id.uuidString, date: $0, title: title, body: notificationBody, event: id,
                                           occurrence: recurrence == nil ? nil : date) }
    }

    /// What becomes of the chosen notification time when the reminder is saved at `now`.
    enum NotificationPlan: Equatable {
        /// No notification asked for, or the reminder is done.
        case none
        /// At the chosen time, still ahead.
        case asChosen(Date)
        /// The chosen time has passed (say «за день» for tomorrow morning, late in the evening): at the reminder itself.
        case atTheReminder(Date)
        /// The reminder itself has passed: nothing to notify.
        case passed
    }

    func notificationPlan(now: Date = .now) -> NotificationPlan {
        guard let reminderDate else { return .none }
        if reminderDate.timeIntervalSince(now) > 1 { return .asChosen(reminderDate) }
        // An all-day one has no moment of its own to move the notification to.
        if isAllDay { return .passed }
        if date.timeIntervalSince(now) > 1 { return .atTheReminder(date) }
        return .passed
    }

    /// The event as saved: a chosen time already gone becomes «Во время события», so every phone schedules the same
    /// one notification and nothing fires twice.
    func withNotificationStillAhead(now: Date = .now) -> FamilyEvent {
        guard case .atTheReminder = notificationPlan(now: now) else { return self }
        var event = self
        event.reminderMinutes = 0
        event.notificationAt = nil
        return event
    }

    func scheduleNotification(using center: UNUserNotificationCenter) async throws -> Bool {
        guard let notification else { return false }
        return try await notification.schedule(using: center)
    }


}

struct ShoppingItem: Identifiable, Codable, Equatable {
    var id = UUID()
    var name: String
    var isChecked = false
    var authorID: UUID?
    var updatedAt: Date?
    var checkedByID: UUID?
    var checkedAt: Date?
    var quantity: String?
    var createdAt: Date?

    mutating func setChecked(at date: Date?, by memberID: UUID? = nil) {
        isChecked = date != nil
        checkedAt = date
        checkedByID = date == nil ? nil : memberID
    }
}

struct ShoppingNote: Identifiable, Codable, Equatable {
    var id = UUID()
    var text: String
    var createdAt = Date.now
    var authorID: UUID?
    var updatedAt: Date?
}

struct ShoppingList: Identifiable, Codable, Equatable {
    static let defaultIcon = "list.bullet"

    var id = UUID()
    var name: String
    var icon: String = ShoppingList.defaultIcon
    /// `ListColor` raw value, shared with the family like the name and icon. Kept as text, so a colour from a newer
    /// version never breaks reading the journal; `nil` and unknown values show as peach, the colour lists had before.
    var color: String?
    var items: [ShoppingItem] = []
    var purchaseFrequency: [String: ShoppingFrequency]?
    /// Latest addition or check, including items that were later removed.
    var lastPurchaseActivity: Date?
    var note: String?
    var additionalNotes: [ShoppingNote]?
    var authorID: UUID?
    /// Changes only when the list's own fields change, not its items or notes.
    var updatedAt: Date?
    var remaining: Int { items.filter { !$0.isChecked }.count }

    var purchaseActivity: Date {
        items.reduce(lastPurchaseActivity ?? .distantPast) { latest, item in
            max(latest, item.createdAt ?? .distantPast, item.checkedAt ?? .distantPast)
        }
    }

    var notes: [ShoppingNote] {
        let recent = (additionalNotes ?? []).sorted { $0.createdAt > $1.createdAt }
        // Keep the original note in its shared journal field for older installs.
        guard let note, !note.cleaned.isEmpty else { return recent }
        return recent + [ShoppingNote(id: id, text: note, createdAt: .distantPast)]
    }
}

struct FamilyData: Codable, Equatable {
    var entries: [LedgerEntry]
    var inbox: [IncomingPayment]
    var events: [FamilyEvent]
    var lists: [ShoppingList]
    var monthlyBudgets: [String: Int64]?
    var customCategories: [ExpenseCategory]?
    var currency: Currency?
    var multipleCurrencies: Bool?
    var includesIncome: Bool?
    var incomeBudgetUpdatedAt: Date?
    var members: [FamilyMember]?
    /// Deleted record IDs with the deletion time, so a sync never brings a deleted record back.
    var deletedRecords: [String: Date]?
    /// Exchange rates shared by every entry recorded on the same day.
    var exchangeRates: [String: ExchangeRateTable]?
    var settingsUpdatedAt: Date?
    var budgetsUpdatedAt: Date?
    var recurringPayments: [RecurringPayment]?
    /// Each device advances this independently of edits to the corresponding template.
    var recurringThrough: [String: PaymentDay]?
    /// Monthly limits per expense category, for the option «Бюджет по категориям» (`CategoryBudget.swift`).
    var categoryLimits: [CategoryLimit]?
    var accounts: [FinanceAccount]?
    var accountSettings: AccountSettings?
    var accountRemovals: [String: AccountRemoval]?
    /// The list the whole family is on («Общий активный список»); the latest choice on any phone wins.
    /// An older build ignores the field and may drop it on its next write; records stay intact, so no new version.
    var activeList: ActiveListChoice?
    var expenseCategoryCatalog: ExpenseCategoryCatalog?
    var expenseCategoryVisibility: [String: ExpenseCategoryVisibility]?

    static let empty = FamilyData(entries: [], inbox: [], events: [], lists: [])

    static func demo(now: Date = .now) -> Self {
        let calendar = Calendar.current
        let morning = calendar.startOfDay(for: now)
        let upcoming = calendar.date(byAdding: .day, value: 1, to: morning) ?? morning
        let month = calendar.dateInterval(of: .month, for: now)?.start ?? morning
        func expenseDate(daysAgo: Int) -> Date {
            max(month, calendar.date(byAdding: .day, value: -daysAgo, to: now) ?? now)
        }
        return FamilyData(
            entries: [
                .init(cents: 7250, categoryID: Category.groceries.rawValue, date: expenseDate(daysAgo: 0), note: String(localized: "Продукты на неделю")),
                .init(cents: 3600, categoryID: Category.family.rawValue, date: expenseDate(daysAgo: 1), note: String(localized: "Подарок")),
                .init(cents: 1880, categoryID: Category.transport.rawValue, date: expenseDate(daysAgo: 2), note: String(localized: "Такси")),
                .init(cents: 9600, categoryID: Category.home.rawValue, date: expenseDate(daysAgo: 4), note: String(localized: "Для дома")),
                .init(cents: 5400, categoryID: Category.health.rawValue, date: expenseDate(daysAgo: 5), note: String(localized: "Аптека"))
            ],
            inbox: [
                .init(merchant: String(localized: "Продуктовый магазин"), cents: 4280, date: now, source: String(localized: "Тест · Apple Pay"), suggestion: .groceries),
                .init(merchant: String(localized: "Городское такси"), cents: 1260, date: expenseDate(daysAgo: 1), source: String(localized: "Тест · Банковское SMS"), suggestion: .transport)
            ],
            events: [
                .init(title: String(localized: "Приём у врача"), date: upcoming.addingTimeInterval(16.5 * 3600), person: "Вся семья"),
                .init(title: String(localized: "Занятие в бассейне"), date: upcoming.addingTimeInterval(2 * 86400 + 18 * 3600), person: "Я")
            ],
            lists: [
                .init(name: String(localized: "Продукты"), icon: "basket", items: [
                    .init(name: String(localized: "Молоко")),
                    .init(name: String(localized: "Яблоки")),
                    .init(name: String(localized: "Хлеб")),
                    .init(name: String(localized: "Чай"), isChecked: true)
                ]),
                .init(name: String(localized: "Покупки"), icon: "bag", items: [
                    .init(name: String(localized: "Батарейки")),
                    .init(name: String(localized: "Блокнот"))
                ])
            ]
        )
    }
}

@Observable
final class FamilyStore {
    @MainActor static let shared: FamilyStore = {
        // UI tests start from an empty journal of their own and never touch real data.
        let arguments = ProcessInfo.processInfo.arguments
        guard arguments.contains("-ryadom-ui-testing") else {
            let firstLaunch = !UserDefaults.standard.bool(forKey: Onboarding.completedKey)
                && FamilySyncCoordinator.shared.connection == nil
            return FamilyStore(enableStarterCategoriesOnFirstLaunch: firstLaunch)
        }
        let name = "ryadom-ui-\(UUID().uuidString)"
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(name, isDirectory: true)
        let starter = arguments.contains("-ryadom-ui-onboarding") || arguments.contains("-ryadom-ui-starter-categories")
        var defaults = UserDefaults(suiteName: name) ?? .standard
        var journal = folder.appendingPathComponent("journal.json")
        #if DEBUG
        if PromoDemo.isOn(arguments) { (defaults, journal) = PromoDemo.freshStorage() }
        #endif
        let store = FamilyStore(defaults: defaults, storage: JournalStorage(url: journal),
                                enableStarterCategoriesOnFirstLaunch: starter)
        #if DEBUG
        // Promo videos: a rich invented journal with a monthly budget and income shown.
        if PromoDemo.isOn(arguments) {
            let day = PromoDemo.day(arguments)
            store.update { $0 = .promo(now: day) }
            store.setIncludesIncome(true)
            store.setBudget(120_000, for: day)
            store.setMyName(PromoDemo.myName)
            TouchLog.startIfNeeded(arguments: arguments)
            PromoDemo.startRelay(in: store, arguments: arguments)
            return store
        }
        #endif
        // Screenshots of charts need something to draw: the sample journal plus a monthly budget.
        if ProcessInfo.processInfo.arguments.contains("-ryadom-ui-sample") {
            store.update { $0 = .demo() }
            store.setBudget(60_000, for: .now)
        }
        if arguments.contains("-ryadom-ui-shopping-stack"), store.lists.count > 1 {
            store.chooseActiveList(store.lists[0].id)
            store.addItem(String(localized: "Чай"), to: store.lists[1].id)
        }
        // «Общий активный список»: the partner adds two items to the second list after this phone saw it.
        if ProcessInfo.processInfo.arguments.contains("-ryadom-ui-list-news"), store.lists.count > 1 {
            let partner = FamilyMember(name: "Партнёр")
            store.markListSeen(store.lists[1].id)
            store.update { data in
                data.members = (data.members ?? []) + [partner]
                data.lists[1].items += [ShoppingItem(name: "Батарейки", authorID: partner.id),
                                        ShoppingItem(name: "Лампочка", authorID: partner.id)]
            }
        }
        // A copy of a real journal for checks on the simulator: `-ryadom-ui-journal <path>`. The copy is read only;
        // the store keeps working on its own temporary file.
        if let index = arguments.firstIndex(of: "-ryadom-ui-journal"), arguments.indices.contains(index + 1),
           let bytes = try? Data(contentsOf: URL(fileURLWithPath: arguments[index + 1])),
           let journal = try? JSONDecoder().decode(FamilyData.self, from: bytes) {
            store.data = JournalMerge.normalized(journal)
        }
        if ProcessInfo.processInfo.arguments.contains("-ryadom-ui-long-history") {
            let monthStart = ExpensePeriod.month.interval(containing: .now).start
            let categories = [Category.home.rawValue, Category.transport.rawValue]
            store.update { data in
                data.entries += (1...8_500).map { offset in
                    LedgerEntry(cents: 500, categoryID: categories[offset % categories.count],
                                date: monthStart.addingTimeInterval(-Double(offset)))
                }
            }
        }
        // Recurring templates for «Ближайшие списания» (`UpcomingCharges.swift`).
        if arguments.contains("-ryadom-ui-recurring") {
            for payment in RecurringPayment.uiSamples(currency: store.currency) { store.saveRecurringPayment(payment) }
        }
        // Fourteen months for «Отчёты» (`Reports.swift`); `-ryadom-ui-income` also turns on «Учитывать доходы».
        if arguments.contains("-ryadom-ui-reports") {
            store.update { $0.entries += ReportSamples.entries() }
        }
        if arguments.contains("-ryadom-ui-income") { store.setIncludesIncome(true) }
        if arguments.contains("-ryadom-ui-completion") { store.setMyName("Аня") }
        if arguments.contains("-ryadom-ui-income-section") { store.addIncomeSectionSamples() }
        if arguments.contains("-ryadom-ui-account-balances") {
            store.addAccountBalanceSamples(includeUnpostedTransfer: arguments.contains("-ryadom-ui-unposted-transfer"))
        }
        // One operation with every line of its card: account, «Повторяется» and a long comment (`OperationCard.swift`).
        if arguments.contains("-ryadom-ui-full-operation") {
            if !store.usesAccounts { store.setUsesAccounts(true, now: .distantPast) }
            let calendar = Calendar(identifier: .gregorian)
            let today = PaymentDay(.now, in: calendar)
            let note = "Интернет и телевидение за месяц, тариф «Семейный», оплата с карты по счёту из личного кабинета"
            let payment = RecurringPayment(cents: 4_990, currency: store.currency, categoryID: Category.home.rawValue, note: note,
                                           frequency: .monthly, monthlyDay: today.day, start: today,
                                           timeZoneID: calendar.timeZone.identifier)
            store.saveRecurringPayment(payment)
            var entry = LedgerEntry(cents: 4_990, categoryID: Category.home.rawValue, date: .now, note: note,
                                    accountID: store.primaryAccount?.id)
            entry.id = payment.occurrenceID(on: today)
            store.save(entry)
        }
        // Several reminders soon: another one at the same time as the sample's tomorrow, and one later today.
        if arguments.contains("-ryadom-ui-soon-events"), let tomorrow = store.upcomingEvent(after: .now) {
            store.update { data in
                data.events.append(FamilyEvent(title: "Забрать посылку", date: tomorrow.date, person: "Вся семья"))
                data.events.append(FamilyEvent(title: "Позвонить в школу", date: .now.addingTimeInterval(180), person: "Вся семья"))
            }
        }
        // A tap on a reminder notification: the same request iOS hands over (`ReminderNotificationDelegate`).
        if arguments.contains("-ryadom-ui-notification-tap"), let event = store.upcomingEvent(after: .now) {
            ReminderOpenRequest.shared.eventID = event.id
        }
        // Three reminders on one day, the sample's tomorrow: «Сегодня» folds them into a stack.
        if arguments.contains("-ryadom-ui-day-events"), let tomorrow = store.upcomingEvent(after: .now) {
            store.update { data in
                data.events.append(FamilyEvent(title: "Забрать посылку", date: tomorrow.date.addingTimeInterval(1_800), person: "Вся семья"))
                data.events.append(FamilyEvent(title: "Позвонить в школу", date: tomorrow.date.addingTimeInterval(3_600), person: "Вся семья"))
            }
        }
        // A reminder from yesterday at 16:30 nobody marked done («Просрочено»).
        if arguments.contains("-ryadom-ui-overdue-event") {
            let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: .now) ?? .now
            let date = Calendar.current.date(bySettingHour: 16, minute: 30, second: 0, of: yesterday) ?? yesterday
            store.update { $0.events.append(FamilyEvent(title: "Оплатить кружок", date: date, person: "Вся семья")) }
        }
        // A reminder in 23 hours: «За день» would be an hour ago (`EventEditor`).
        if arguments.contains("-ryadom-ui-event-soon") {
            store.update { $0.events.append(FamilyEvent(title: "Звонок бабушке", date: .now.addingTimeInterval(23 * 3_600),
                                                        person: "Вся семья")) }
        }
        // Operations, but none today: today's move to yesterday («Операции за сегодня» shows its empty line).
        if arguments.contains("-ryadom-ui-nothing-today") {
            let today = ExpensePeriod.day.interval(containing: .now)
            store.update { data in
                for index in data.entries.indices where data.entries[index].date >= today.start {
                    data.entries[index].date = today.start.addingTimeInterval(-3_600)
                }
            }
        }
        return store
    }()
    private static let legacyKey = "ryadom.family-data.v1"
    private static let demoKey = "ryadom.untouched-demo"
    private static let profileKey = "ryadom.my-family-member"
    private static let shoppingHistoryKey = "ryadom.openedShoppingLists"
    private static let seenItemsKey = "ryadom.seenListItems"
    private let defaults: UserDefaults
    private let storage: JournalStorage
    let journalNeedsRecovery: Bool
    let recoveryData: Data?
    private var openedListIDs: [UUID]
    /// Items this phone has shown, per list. Kept on the phone: each person sees their own news.
    private var seenItems: [UUID: Set<UUID>]
    private var profile: FamilyMember?
    private(set) var journalRevision = 0
    /// The latest deletion that «Отменить» can still put back; see `DeletionUndo.swift`.
    private(set) var pendingDeletion: Deletion?
    private(set) var data: FamilyData {
        didSet {
            guard !journalNeedsRecovery else { return }
            journalRevision += 1
            defaults.set(false, forKey: Self.demoKey)
            storage.save(data)
        }
    }
    @ObservationIgnored private var sortedEntriesCache: (revision: Int, all: [LedgerEntry], expenses: [LedgerEntry], income: [LedgerEntry])?
    @ObservationIgnored private var accountBalancesCache: (revision: Int, balances: AccountBalances)?
    @ObservationIgnored private var expenseCategoryReferencesCache: (revision: Int, ids: Set<String>)?

    @ObservationIgnored private var operationSearchIndex: (revision: Int, entries: [OperationSearch.IndexedEntry])?
    @ObservationIgnored private var reminderReconciliation: Task<Void, Never>?
    @ObservationIgnored private var pendingReminderReconciliation: Date?

    init(defaults: UserDefaults = .standard, storage: JournalStorage = JournalStorage(),
         enableStarterCategoriesOnFirstLaunch: Bool = false) {
        self.defaults = defaults
        self.storage = storage
        var loaded: FamilyData?
        var unreadable: Data?
        switch storage.load() {
        case .journal(let journal):
            loaded = journal
        case .unreadable(let bytes):
            unreadable = bytes
        case .missing:
            // Earlier builds kept the whole journal in UserDefaults. Move it to a file once.
            if let saved = defaults.object(forKey: Self.legacyKey) {
                let bytes = saved as? Data
                if let decoded = bytes.flatMap({ try? JSONDecoder().decode(FamilyData.self, from: $0) }) {
                    loaded = decoded
                    if storage.write(decoded) { defaults.removeObject(forKey: Self.legacyKey) }
                } else {
                    unreadable = bytes ?? (try? PropertyListSerialization.data(fromPropertyList: saved, format: .binary, options: 0)) ?? Data()
                }
            }
        }
        journalNeedsRecovery = unreadable != nil
        recoveryData = unreadable.flatMap { $0.isEmpty ? nil : $0 }
        let startsNewFamily = loaded == nil && unreadable == nil && enableStarterCategoriesOnFirstLaunch
        let initial = loaded.map(JournalMerge.normalized) ?? (startsNewFamily ? .newFamily : .empty)
        data = initial

        let history = defaults.stringArray(forKey: Self.shoppingHistoryKey)
            ?? defaults.string(forKey: "ryadom.selectedShoppingList").map { [$0] } ?? []
        openedListIDs = history.compactMap(UUID.init(uuidString:))
        if let saved = defaults.dictionary(forKey: Self.seenItemsKey) as? [String: [String]] {
            seenItems = Dictionary(saved.compactMap { key, ids in
                UUID(uuidString: key).map { ($0, Set(ids.compactMap(UUID.init(uuidString:)))) }
            }, uniquingKeysWith: { $0.union($1) })
        } else {
            // The first launch with this feature counts what is already there as seen.
            seenItems = Dictionary(initial.lists.map { ($0.id, Set($0.items.map(\.id))) }, uniquingKeysWith: { $0.union($1) })
            defaults.set(Dictionary(uniqueKeysWithValues: seenItems.map { ($0.key.uuidString, $0.value.map(\.uuidString)) }),
                         forKey: Self.seenItemsKey)
        }
        profile = defaults.data(forKey: Self.profileKey)
            .flatMap { try? JSONDecoder().decode(FamilyMember.self, from: $0) }
        if startsNewFamily, !storage.write(initial) { storage.save(initial) }
    }

    /// Writes pending journal changes to disk right away, e.g. when the app leaves the screen.
    @discardableResult
    func flush() -> Bool { storage.flush() }

    /// Every local change goes through here so it is dated for family sync.
    func update(_ change: (inout FamilyData) -> Void) {
        var updated = data
        change(&updated)
        commit(updated)
    }

    private func commit(_ updated: FamilyData, at now: Date = .now, recurringOccurrenceTimes: [String: Date] = [:]) {
        guard !journalNeedsRecovery, updated != data else { return }
        var updated = updated
        JournalMerge.stamp(&updated, comparedTo: data, at: now, recurringOccurrenceTimes: recurringOccurrenceTimes)
        data = updated
    }

    private var sortedEntries: (all: [LedgerEntry], expenses: [LedgerEntry], income: [LedgerEntry]) {
        let revision = journalRevision
        if let cache = sortedEntriesCache, cache.revision == revision { return (cache.all, cache.expenses, cache.income) }
        let all = data.entries.sorted { $0.date > $1.date }
        let expenses = all.filter { $0.kind == .expense }
        let income = all.filter { $0.kind == .income }
        sortedEntriesCache = (revision, all, expenses, income)
        return (all, expenses, income)
    }

    /// All ledger entries, newest first.
    var entries: [LedgerEntry] { sortedEntries.all }

    /// Every operation of the day that holds `date`, newest first: expenses, income and transfers.
    func operations(on date: Date) -> [LedgerEntry] {
        let day = ExpensePeriod.day.interval(containing: date)
        return entries.filter { day.contains($0.date) && $0.date < day.end }
    }

    /// The expenses among `entries` in the main currency; one still waiting for its rate counts once it has one.
    func spentInPrimaryCurrency(_ entries: [LedgerEntry]) -> Int64 {
        entries.lazy.filter { $0.kind == .expense }.compactMap { self.amountInPrimaryCurrency(for: $0) }.reduce(0, +)
    }
    var expenses: [LedgerEntry] { sortedEntries.expenses }
    func history(in interval: DateInterval?, categoryID: String?, accountID: UUID? = nil, kind: EntryKind? = nil,
                 matching search: OperationSearch) -> [LedgerEntry] {
        func matchesKind(_ entry: LedgerEntry) -> Bool { kind == nil || entry.kind == kind }

        func isInPeriod(_ entry: LedgerEntry) -> Bool {
            guard let interval else { return true }
            return entry.date >= interval.start && entry.date < interval.end
        }
        func isOnAccount(_ entry: LedgerEntry) -> Bool {
            guard let accountID else { return true }
            return entry.accountID == accountID || entry.transfer?.destinationID == accountID
        }

        if search.isEmpty {
            return entries.filter { entry in
                matchesKind(entry) && isInPeriod(entry)
                    && (categoryID == nil || category(for: entry).id == categoryID) && isOnAccount(entry)
            }
        }

        if operationSearchIndex?.revision != journalRevision {
            let byID = Dictionary(categories.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            let other = category(for: Category.other.rawValue)
            operationSearchIndex = (journalRevision, entries.map { entry in
                let resolved = entry.kind == .income ? category(for: entry) : byID[entry.categoryID] ?? other
                return OperationSearch.IndexedEntry(entry, category: resolved)
            })
        }

        return operationSearchIndex?.entries.compactMap { indexed in
            guard matchesKind(indexed.operation), isInPeriod(indexed.operation),
                  categoryID == nil || categoryID == indexed.categoryID, isOnAccount(indexed.operation),
                  search.matches(indexed) else { return nil }
            return indexed.operation
        } ?? []
    }

    /// Built-in categories first (with the family's renames and icons), then the family's own.
    var categories: [ExpenseCategory] {
        let saved = data.customCategories ?? []
        let defaults = data.expenseCategoryCatalog == .starter
            ? StarterExpenseCategory.allCases.map(\.rawValue) : Category.allCases.map(\.rawValue)
        // A family can receive operations from a different catalogue when joining with an existing journal.
        let referenced = expenseCategoryReferences().subtracting(defaults).sorted()
        var catalog = defaults + referenced.filter { defaultExpenseCategory(for: $0) != nil }
        var included = Set(catalog)
        catalog += saved.filter { !$0.isIncome }.map(\.id).filter { included.insert($0).inserted }
        return catalog.map(category(for:))
    }
    /// The built-in income categories (with the family's renames, icons and colours), then the family's own.
    var incomeCategories: [ExpenseCategory] {
        let saved = data.customCategories ?? []
        let builtIn = IncomeCategory.allCases.map { builtIn in
            saved.first { $0.id == builtIn.rawValue } ?? ExpenseCategory(income: builtIn)
        }
        return builtIn + saved.filter { $0.kind == .income && IncomeCategory(rawValue: $0.id) == nil }
    }
    var visibleIncomeCategories: [ExpenseCategory] { incomeCategories.filter { !isExpenseCategoryHidden($0.id) } }

    func isIncomeCategory(_ id: String) -> Bool {
        IncomeCategory(rawValue: id) != nil || (data.customCategories ?? []).contains { $0.id == id && $0.kind == .income }
    }
    var historyCategories: [ExpenseCategory] { includesIncome ? categories + incomeCategories : categories }
    var includesIncome: Bool { data.includesIncome ?? false }

    var inbox: [IncomingPayment] { data.inbox }
    var events: [FamilyEvent] { data.events.sorted { $0.date < $1.date } }
    var lists: [ShoppingList] { data.lists }
    var currency: Currency { data.currency ?? .byn }
    var usesMultipleCurrencies: Bool { data.multipleCurrencies ?? false }
    var canAdoptFamilyJournal: Bool {
        !journalNeedsRecovery && (data.isEmptyApartFromCategoryPreferences || defaults.bool(forKey: Self.demoKey))
    }

    var members: [FamilyMember] { data.members ?? [] }

    var myMember: FamilyMember? {
        guard let profile else { return nil }
        return members.first { $0.id == profile.id } ?? profile
    }

    var selectableMembers: [FamilyMember] {
        let registered = members
        guard let myMember, !registered.contains(where: { $0.id == myMember.id }) else { return registered }
        return registered + [myMember]
    }

    func selectMyMember(_ member: FamilyMember?) {
        profile = member
        if let member, let bytes = try? JSONEncoder().encode(member) {
            defaults.set(bytes, forKey: Self.profileKey)
        } else {
            defaults.removeObject(forKey: Self.profileKey)
        }
    }

    func setMyName(_ name: String) {
        let name = name.cleaned
        guard !name.isEmpty else { return }
        let matches = members.filter { $0.name.compare(name, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame }
        if matches.count == 1 {
            selectMyMember(matches[0])
        } else if myMember?.name != name {
            selectMyMember(FamilyMember(name: name))
        }
    }

    func authorName(_ id: UUID?) -> String? {
        id.flatMap(memberLabel)
    }

    private func registerCurrentAuthor(in journal: inout FamilyData) -> UUID? {
        guard let member = myMember else { return nil }
        var people = journal.members ?? []
        if !people.contains(where: { $0.id == member.id }) {
            people.append(member)
            journal.members = people
        }
        return member.id
    }

    func upcomingEvent(after date: Date) -> FamilyEvent? {
        events.first { $0.completedAt == nil && !$0.hasPassed(at: date) }
    }

    /// Reminders whose time has passed and nobody marked «Выполнено», oldest first: with «Отмечать выполнение» they
    /// stay in «Просрочено» and first on «Сегодня» until done or deleted, however long ago.
    func overdueEvents(before now: Date) -> [FamilyEvent] {
        events.filter { $0.completedAt == nil && $0.hasPassed(at: now) }.sorted { $0.date < $1.date }
    }

    /// Reminders whose time has passed, newest first: «Прошедшие» in «Напоминания». With «Отмечать выполнение» the
    /// overdue ones are in «Просрочено» instead, so only the done ones are left here.
    func pastEvents(before now: Date, tracksDone: Bool) -> [FamilyEvent] {
        events.filter { $0.hasPassed(at: now) && (!tracksDone || $0.completedAt != nil) }.sorted { $0.date > $1.date }
    }

    /// «Напоминания» on «Сегодня»: every reminder still ahead today and tomorrow, in time order; none there — the
    /// next one, whenever it is. With «Отмечать выполнение» (`tracksDone`) the overdue ones go first.
    func soonEvents(after now: Date, tracksDone: Bool = false, calendar: Calendar = .current) -> [FamilyEvent] {
        let ahead = events.filter { $0.completedAt == nil && !$0.hasPassed(at: now) }.sorted { $0.date < $1.date }
        let end = calendar.date(byAdding: .day, value: 2, to: calendar.startOfDay(for: now)) ?? now
        let soon = ahead.filter { $0.date < end }
        return (tracksDone ? overdueEvents(before: now) : []) + (soon.isEmpty ? Array(ahead.prefix(1)) : soon)
    }

    func personLabel(for event: FamilyEvent) -> String {
        if let memberID = event.memberID { return memberLabel(memberID) ?? event.person }
        switch event.person {
        case "Вся семья": return String(localized: "Вся семья")
        case "Я", "Партнёр": return String(localized: "Участник не указан")
        default: return event.person
        }
    }

    func memberLabel(_ id: UUID) -> String? {
        guard let member = members.first(where: { $0.id == id }) else { return nil }
        let matching = members.filter { $0.name.compare(member.name, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame }
        return matching.count > 1 ? "\(member.name) · \(id.uuidString.prefix(8))" : member.name
    }

    func addMember(named name: String) -> FamilyMember? {
        let name = name.cleaned
        guard !name.isEmpty else { return nil }
        if let existing = members.first(where: { $0.name.compare(name, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame }) {
            return existing
        }
        let member = myMember.flatMap { $0.name == name ? $0 : nil } ?? FamilyMember(name: name)
        update { $0.members = ($0.members ?? []) + [member] }
        return member
    }

    /// The list the family is on, on «Сегодня», «Списках», in the widget and the Live Activity. Until someone
    /// chooses one (or after it was deleted): the last opened list with something left, as before.
    var activeShoppingList: ShoppingList? {
        if let id = data.activeList?.id, let list = list(id) { return list }
        let active = lists.filter { $0.remaining > 0 }
        let candidates = active.isEmpty ? lists : active
        return openedListIDs.lazy.compactMap { id in candidates.first { $0.id == id } }.first ?? candidates.first
    }

    var dashboardShoppingList: ShoppingList? { activeShoppingList }

    var dashboardPendingShoppingLists: [ShoppingList] {
        lists.filter { $0.remaining > 0 }
            .map { (list: $0, activity: $0.purchaseActivity) }
            .sorted { $0.activity > $1.activity }
            .map(\.list)
    }

    /// Choosing a list makes it the family's active list on every phone.
    func chooseActiveList(_ id: UUID) {
        guard list(id) != nil else { return }
        markListOpened(id)
        guard data.activeList?.id != id else { return }
        update { $0.activeList = ActiveListChoice(id: id, updatedAt: .now) }
    }

    /// Unchecked items someone else added that this phone has not shown yet.
    func newItemCount(in list: ShoppingList) -> Int {
        let seen = seenItems[list.id] ?? []
        let me = myMember?.id
        return list.items.filter { !$0.isChecked && !seen.contains($0.id) && $0.authorID != nil && $0.authorID != me }.count
    }

    /// Lists other than the active one with news, for the quiet line on «Сегодня».
    var listsWithNews: [(list: ShoppingList, count: Int)] {
        let active = activeShoppingList?.id
        return lists.filter { $0.id != active }.compactMap { list in
            let count = newItemCount(in: list)
            return count > 0 ? (list, count) : nil
        }
    }

    /// Called while a list is on screen: everything in it counts as seen on this phone.
    func markListSeen(_ id: UUID) {
        guard let list = list(id) else { return }
        let ids = Set(list.items.map(\.id))
        guard seenItems[id] != ids else { return }
        seenItems[id] = ids
        let known = Set(lists.map(\.id))
        seenItems = seenItems.filter { known.contains($0.key) }
        defaults.set(Dictionary(uniqueKeysWithValues: seenItems.map { ($0.key.uuidString, $0.value.map(\.uuidString)) }),
                     forKey: Self.seenItemsKey)
    }

    func markListOpened(_ id: UUID) {
        guard list(id) != nil, openedListIDs.first != id else { return }
        openedListIDs.removeAll { $0 == id || list($0) == nil }
        openedListIDs.insert(id, at: 0)
        defaults.set(openedListIDs.map(\.uuidString), forKey: Self.shoppingHistoryKey)
        publishShoppingWidget()
    }

    func publishShoppingWidget() {
        guard !journalNeedsRecovery, !ProcessInfo.processInfo.arguments.contains("-ryadom-ui-testing") || PromoWidgets.on else { return }
        // The family's active list first, then this phone's recent ones.
        let recent = ([activeShoppingList?.id].compactMap { $0 } + openedListIDs.filter { $0 != activeShoppingList?.id })
        let opened = recent.compactMap(list)
        let ordered = opened + lists.filter { !recent.contains($0.id) }
        let snapshots = ordered.map { list in
            QuickJournal.Shopping(id: list.id, name: list.name, icon: list.icon,
                                 items: list.items.filter { !$0.isChecked }.map { .init(id: $0.id, name: $0.name) })
        }
        if (try? QuickJournal.publish(snapshots)) == true {
            WidgetCenter.shared.reloadTimelines(ofKind: QuickJournal.widgetKind)
        }
    }

    /// The extension publishes immutable commands. Only the app writes the journal.
    @MainActor
    func consumeQuickJournalEdits() -> Bool {
        guard !journalNeedsRecovery else { return false }
        if ProcessInfo.processInfo.arguments.contains("-ryadom-ui-testing") { return true }
        let commands = QuickJournal.commands()
        guard !commands.isEmpty else { return true }
        for (_, command) in commands { applyQuickJournalEdit(command) }
        guard flush() else { return false }
        publishShoppingWidget()
        for (url, _) in commands { try? FileManager.default.removeItem(at: url) }
        WidgetCenter.shared.reloadTimelines(ofKind: QuickJournal.widgetKind)
        // The reminders widget republishes with the journal (`RyadomApp`); its marks waiting here are gone now.
        WidgetCenter.shared.reloadTimelines(ofKind: RemindersWidgetSnapshot.kind)
        return true
    }

    func applyQuickJournalEdit(_ command: QuickJournal.Command) {
        switch command.edit {
        case .check(let listID, let itemID):
            guard let list = data.lists.firstIndex(where: { $0.id == listID }),
                  let item = data.lists[list].items.firstIndex(where: { $0.id == itemID }),
                  !data.lists[list].items[item].isChecked,
                  (data.lists[list].items[item].updatedAt ?? .distantPast) < command.date else { return }
            checkItem(at: command.date, list: list, item: item)
        case .payment(let merchant, let cents, let currency, let date):
            guard let currency = Currency(rawValue: currency) else { return }
            addWalletPayment(merchant: merchant, cents: cents, currency: currency, date: date)
        case .completeReminder(let event, let occurrence):
            completeFromWidget(event: event, occurrence: occurrence, at: command.date)
        }
    }

    func addWalletPayment(merchant: String, cents: Int64, currency: Currency, date: Date) {
        let merchant = merchant.cleaned
        guard !merchant.isEmpty, (1...999_999_999).contains(cents) else { return }
        let merchantID = merchant.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
        let key = "\(date.timeIntervalSinceReferenceDate)|\(currency.rawValue)|\(cents)|\(merchantID)"
        let bytes = Array(SHA256.hash(data: Data(key.utf8)))
        let id = UUID(uuid: (bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7],
                            bytes[8], bytes[9], bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]))
        guard !data.inbox.contains(where: { $0.id == id }), data.deletedRecords?[id.uuidString] == nil,
              !data.entries.contains(where: { $0.id == Self.confirmedPaymentID(id) }) else { return }
        let noteKey = Self.merchantKey(merchant)
        let remembered = noteKey.isEmpty ? nil : expenses.first { Self.merchantKey($0.note) == noteKey }
        let suggestedID = remembered.map { category(for: $0.categoryID).id }
        update {
            $0.inbox.append(IncomingPayment(id: id, merchant: merchant, cents: cents, date: date, source: "Apple Pay",
                                           suggestion: .other, paymentCurrency: currency, suggestedCategoryID: suggestedID))
        }
        // Per device: shows on the Apple Pay page that this phone's automation has worked.
        defaults.set(Date.now.timeIntervalSince1970, forKey: Self.lastWalletPaymentKey)
        defaults.removeObject(forKey: Self.lastWalletFailureKey)
    }

    static let lastWalletPaymentKey = "lastWalletPaymentAt"
    static let lastWalletFailureKey = "lastWalletFailure"
    static let lastWalletFailureAtKey = "lastWalletFailureAt"

    func expenses(in interval: DateInterval, currency: Currency? = nil) -> [LedgerEntry] {
        entries(expenses, in: interval)
            .filter { currency == nil || $0.displayCurrency == currency }
    }

    func incomeSummary(in interval: DateInterval) -> IncomePeriodSummary {
        IncomePeriodSummary(entries: entries(sortedEntries.income, in: interval), amount: amountInPrimaryCurrency,
                            category: { self.category(for: $0) })
    }

    func budgetTotals(in interval: DateInterval) -> BudgetTotals {
        let expenses = expenses(in: interval).map { ($0, amountInPrimaryCurrency(for: $0)) }
        let income = includesIncome ? entries(sortedEntries.income, in: interval) : ArraySlice<LedgerEntry>()
        return BudgetTotals(expenses: expenses, income: income.map { ($0, amountInPrimaryCurrency(for: $0)) })
    }

    private func entries(_ sorted: [LedgerEntry], in interval: DateInterval) -> ArraySlice<LedgerEntry> {
        // Entries are newest first, so the period is one contiguous run.
        var low = 0, high = sorted.count
        while low < high {
            let middle = (low + high) / 2
            if sorted[middle].date >= interval.end { low = middle + 1 } else { high = middle }
        }
        return sorted[low...].prefix { $0.date >= interval.start }
    }

    func exchangeRates(for day: String) -> ExchangeRateTable? {
        data.exchangeRates?[day]
    }

    func accountBalances() -> AccountBalances {
        let revision = journalRevision
        if let cache = accountBalancesCache, cache.revision == revision { return cache.balances }
        let balances = calculateAccountBalances()
        accountBalancesCache = (revision, balances)
        return balances
    }

    func amountInPrimaryCurrency(for entry: LedgerEntry) -> Int64? {
        amount(entry.cents, in: entry.displayCurrency, for: entry, convertedTo: currency)
    }

    func amount(_ cents: Int64, in source: Currency, for entry: LedgerEntry, convertedTo target: Currency) -> Int64? {
        if source == target { return cents }
        let day = entry.exchangeDay
        guard let rates = data.exchangeRates?[day] ?? entry.exchangeRates.flatMap({ $0.day == day ? $0 : nil }) else { return nil }
        return rates.convert(cents, from: source, to: target)
    }

    @MainActor func fetchMissingRates(for days: [String]) async {
        for day in days {
            guard !Task.isCancelled else { return }
            do {
                guard let table = try await ExchangeRateService.shared.table(for: day) else { continue }
                guard !Task.isCancelled else { return }
                let current = data.exchangeRates?[day]
                let combined = current?.fillingMissingQuotes(from: table) ?? table
                guard combined != current else { continue }
                update { $0.exchangeRates = ($0.exchangeRates ?? [:]).merging([day: combined]) { _, new in new } }
            } catch {
                return
            }
        }
    }

    private func expenseCategoryReferences() -> Set<String> {
        let revision = journalRevision
        if let cache = expenseCategoryReferencesCache, cache.revision == revision { return cache.ids }
        let ids = data.referencedExpenseCategoryIDs
        expenseCategoryReferencesCache = (revision, ids)
        return ids
    }

    private func defaultExpenseCategory(for id: String) -> ExpenseCategory? {
        if let legacy = Category(rawValue: id) { return ExpenseCategory(legacy) }
        return StarterExpenseCategory(rawValue: id)?.category
    }

    private func expenseCategoryTitleOverride(for id: String) -> String? {
        if data.expenseCategoryCatalog == .starter, id == Category.home.rawValue { return StarterExpenseCategory.home.title }
        return nil
    }

    func category(for id: String) -> ExpenseCategory {
        if var category = data.customCategories?.first(where: { $0.id == id }) ?? defaultExpenseCategory(for: id) {
            if category.name.isEmpty, let title = expenseCategoryTitleOverride(for: id) { category.name = title }
            return category
        }
        if let category = IncomeCategory(rawValue: id) { return ExpenseCategory(income: category) }
        return category(for: Category.other.rawValue)
    }

    func category(for entry: LedgerEntry) -> ExpenseCategory {
        let category = category(for: entry.categoryID)
        if entry.kind == .income, !category.isIncome { return self.category(for: IncomeCategory.other.rawValue) }
        return category
    }

    /// Names are unique among the categories of one form: «Подарок» can be an expense and an income.
    func categoryNameExists(_ name: String, excluding id: String? = nil, income: Bool = false) -> Bool {
        (income ? incomeCategories : categories).contains {
            $0.id != id && $0.title.localizedCaseInsensitiveCompare(name.cleaned) == .orderedSame
        }
    }

    /// Number of ledger entries in each category, for the category list.
    var entryCountsByCategory: [String: Int] {
        entries.reduce(into: [:]) { counts, entry in counts[entry.categoryID, default: 0] += 1 }
    }

    /// Renames a category or changes its icon. Built-in categories are saved as family overrides.
    @discardableResult
    func updateCategory(_ id: String, name: String, icon: String, style: Category? = nil) -> Bool {
        let name = name.cleaned
        var category = category(for: id)
        guard category.id == id, !name.isEmpty, !categoryNameExists(name, excluding: id, income: category.isIncome) else { return false }
        if let builtIn = defaultExpenseCategory(for: id) ?? IncomeCategory(rawValue: id).map(ExpenseCategory.init(income:)) {
            // Keep the localized title while the family has not renamed it.
            category.name = name == (expenseCategoryTitleOverride(for: id) ?? builtIn.title) ? "" : name
        } else {
            category.name = name
        }
        category.icon = icon
        if let style { category.style = style }
        update { journal in
            var saved = journal.customCategories ?? []
            if let index = saved.firstIndex(where: { $0.id == id }) {
                saved[index] = category
            } else {
                saved.append(category)
            }
            journal.customCategories = saved
        }
        return true
    }

    /// The colour a new category gets unless the family picks another: the tones go round in turn.
    var nextCategoryStyle: Category {
        let styles = Category.allCases
        return styles[(data.customCategories ?? []).filter { !$0.isBuiltIn }.count % styles.count]
    }

    func addCategory(name: String, icon: String, style: Category? = nil, kind: EntryKind = .expense) -> String? {
        let name = name.cleaned
        guard !name.isEmpty, !categoryNameExists(name, income: kind == .income) else { return nil }
        let custom = data.customCategories ?? []
        let category = ExpenseCategory(name: name, icon: icon, style: style ?? nextCategoryStyle, kind: kind)
        update { $0.customCategories = custom + [category] }
        return category.id
    }

    func budget(for month: Date) -> Int64? {
        data.monthlyBudgets?[budgetKey(for: month)]
    }

    func setCurrency(_ currency: Currency) {
        guard self.currency != currency else { return }
        update { $0.currency = currency }
    }

    func setMultipleCurrencies(_ enabled: Bool) {
        guard usesMultipleCurrencies != enabled else { return }
        update { $0.multipleCurrencies = enabled }
    }

    func setIncludesIncome(_ enabled: Bool) {
        guard includesIncome != enabled else { return }
        update { $0.includesIncome = enabled }
    }

    /// Takes the journal received from the family folder. Its records are already dated.
    @MainActor func applySyncedData(_ synced: FamilyData) async {
        data = JournalMerge.normalized(synced)
        generateRecurringPayments()
        await reconcileReminders()
    }

    /// Keeps iOS reminders in line with the journal: the nearest ones are scheduled,
    /// moved or deleted events lose theirs. iOS keeps at most 64 pending notifications.
    @MainActor func reconcileReminders(now: Date = .now) async {
        pendingReminderReconciliation = now
        if reminderReconciliation == nil {
            reminderReconciliation = Task { @MainActor in
                while let date = pendingReminderReconciliation {
                    pendingReminderReconciliation = nil
                    await applyReminders(now: date)
                }
                reminderReconciliation = nil
            }
        }
        await reminderReconciliation?.value
    }

    @MainActor private func applyReminders(now: Date) async {
        let center = UNUserNotificationCenter.current()
        let authorization = await center.notificationSettings().authorizationStatus
        guard authorization == .authorized || authorization == .provisional else { return }
        let pending = await center.pendingNotificationRequests()
        // Each reminder's own notification and the regular payments first; repeats until «Выполнено» fill what is
        // left of the 60 places, nearest first, so a repeat never pushes out next week's reminder.
        let settings = ReminderRepeat.settings()
        let active = data.events.filter { $0.completedAt == nil }
        ReminderRepeat.forgetSnoozes(except: Set(active.map(\.id)), now: now)
        let snoozes = ReminderRepeat.snoozes()
        // A repeating one also has the notifications of its next times, so they come without opening the app.
        let plans = active.map { ReminderRepeat.plan(for: $0, now: now, settings: settings, snoozedUntil: snoozes[$0.id]) }
            + active.map { $0.nextOccurrenceNotifications(after: now) }
        let firsts = (plans.compactMap { $0.first { !$0.id.contains("#") } } + recurringReminders(after: now))
            .filter { $0.date.timeIntervalSince(now) > 1 }
            .sorted { $0.date < $1.date }
            .prefix(60)
        let repeats = plans.flatMap { $0.filter { $0.id.contains("#") } }
            .sorted { $0.date < $1.date }
            .prefix(60 - firsts.count)
        let wanted = (Array(firsts) + Array(repeats)).sorted { $0.date < $1.date }
        let wantedIDs = Dictionary(wanted.map { ($0.id, $0.fingerprint) }, uniquingKeysWith: { first, _ in first })
        var scheduled: [String: String] = [:]
        for request in pending {
            scheduled[request.identifier] = request.content.userInfo[JournalReminder.fingerprintKey] as? String ?? ""
        }
        var stale = scheduled.filter { wantedIDs[$0.key] != $0.value }.map(\.key)
        #if DEBUG
        stale.removeAll { $0.hasPrefix(PromoDemo.soonPrefix) }
        #endif
        if !stale.isEmpty { center.removePendingNotificationRequests(withIdentifiers: stale) }
        for reminder in wanted where scheduled[reminder.id] != reminder.fingerprint {
            _ = try? await reminder.schedule(using: center)
        }
        // Done here or on another phone, or deleted: its notification and every repeat already shown go too.
        let open = Set(active.map(\.id))
        var finished = await center.deliveredNotifications().map(\.request.identifier).filter {
            !$0.hasPrefix(JournalReminder.recurringPrefix) && !(ReminderRepeat.eventID(ofRequest: $0).map(open.contains) ?? false)
        }
        #if DEBUG
        finished.removeAll { $0.hasPrefix(PromoDemo.soonPrefix) }
        #endif
        if !finished.isEmpty { center.removeDeliveredNotifications(withIdentifiers: finished) }
    }

    /// The reminder's notification and its repeats, pending and shown.
    @MainActor func removeNotifications(of id: UUID) async {
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests().map(\.identifier)
            .filter { ReminderRepeat.eventID(ofRequest: $0) == id }
        center.removePendingNotificationRequests(withIdentifiers: pending + [id.uuidString])
        await removeDeliveredNotifications(of: id)
    }

    /// What iOS already shows of the reminder, its repeats included.
    @MainActor func removeDeliveredNotifications(of id: UUID) async {
        let center = UNUserNotificationCenter.current()
        let shown = await center.deliveredNotifications().map(\.request.identifier)
            .filter { ReminderRepeat.eventID(ofRequest: $0) == id }
        center.removeDeliveredNotifications(withIdentifiers: shown + [id.uuidString])
    }

    func setBudget(_ cents: Int64?, for month: Date) {
        let key = budgetKey(for: month)
        update { journal in
            var budgets = journal.monthlyBudgets ?? [:]
            budgets[key] = cents
            journal.monthlyBudgets = budgets
        }
    }

    // MARK: Category limits («Бюджет по категориям»). Reading them and the screens are in CategoryBudget.swift.

    /// Sets or removes (`nil`) monthly category limits in the main currency, as one change. A limit applies to every month.
    func setCategoryLimits(_ changes: [String: Int64?]) {
        let currency = currency.rawValue
        update { journal in
            var limits = journal.categoryLimits ?? []
            for (categoryID, cents) in changes.sorted(by: { $0.key < $1.key }) {
                let limit = CategoryLimit(categoryID: categoryID, currency: currency, cents: cents ?? 0)
                let index = limits.firstIndex { $0.id == limit.id }
                switch (index, cents) {
                case let (index?, cents?): limits[index].cents = cents
                case (nil, _?): limits.append(limit)
                case let (index?, nil): limits.remove(at: index)
                case (nil, nil): break
                }
            }
            journal.categoryLimits = limits.isEmpty ? nil : limits
        }
    }

    private func budgetKey(for month: Date) -> String {
        budgetCurrencyPrefix + BudgetWidgetSnapshot.monthKey(for: month)
    }

    private var budgetCurrencyPrefix: String { currency == .byn ? "" : "\(currency.rawValue)-" }

    /// The widget shows the same number as the basic card on «Сегодня» (`headline` is this phone's choice).
    func budgetWidgetSnapshot(appearance: BudgetWidgetSnapshot.Appearance, headline: FinanceCardHeadline = .automatic,
                              now: Date = .now) -> BudgetWidgetSnapshot {
        let calendar = ExpensePeriod.month.calendar
        let current = ExpensePeriod.month.interval(containing: now)
        var months = Set([current.start])
        for entry in entries.prefix(while: { $0.date >= current.end }) {
            months.insert(ExpensePeriod.month.interval(containing: entry.date).start)
        }
        let prefix = budgetCurrencyPrefix
        for key in (data.monthlyBudgets ?? [:]).keys where key.hasPrefix(prefix) {
            let parts = key.dropFirst(prefix.count).split(separator: "-")
            guard parts.count == 2, let year = Int(parts[0]), let month = Int(parts[1]),
                  (1...12).contains(month),
                  let date = calendar.date(from: DateComponents(year: year, month: month)),
                  date >= current.end else { continue }
            months.insert(ExpensePeriod.month.interval(containing: date).start)
        }
        let summaries = months.map { date in
            let totals = budgetTotals(in: ExpensePeriod.month.interval(containing: date))
            let budget = budget(for: date)
            let progress = budget.map { min(Double(max(totals.spent, 0)) / Double(max($0, 1)), 1) }
            let summary: BudgetWidgetSnapshot.Month
            switch headline.shown(budget: budget, includesIncome: includesIncome) {
            case .remaining(let budget):
                if let remaining = totals.remaining(budget: budget) {
                    summary = .init(title: remaining < 0 ? .overBudget : .remaining, cents: remaining, progress: progress)
                } else {
                    summary = .init(title: .remaining)
                }
            case .spent where headline != .spent:
                // «Авто» without a budget or income: the widget asks for a budget, as before.
                summary = .init(title: .setBudget)
            case .spent:
                summary = .init(title: .spent, cents: totals.pendingExpenses.isEmpty ? totals.spent : nil,
                                progress: totals.pendingExpenses.isEmpty ? progress : nil)
            case .balance:
                summary = .init(title: .balance, cents: totals.balance)
            case .income:
                summary = .init(title: .income, cents: totals.pendingIncome.isEmpty ? totals.received : nil)
            }
            return (BudgetWidgetSnapshot.monthKey(for: date, calendar: calendar), summary)
        }
        return BudgetWidgetSnapshot(currencyCode: currency.rawValue, includesIncome: includesIncome,
                                    months: Dictionary(uniqueKeysWithValues: summaries), appearance: appearance,
                                    emptyMonth: headline == .spent ? .init(title: .spent, cents: 0) : nil)
    }

    /// What adding these operations would do: the ones already imported and, if asked, the ones
    /// that look like entries the family made by hand (same day, amount, kind and currency) are left out.
    func importPreview(_ operations: [StatementOperation], skippingSimilar: Bool,
                       accountChoices: [UUID: UUID] = [:]) -> StatementImportPreview {
        var known = Set(data.entries.map(\.id))
        let legacy = Dictionary(data.entries.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var directory = AccountDirectory(data.accounts ?? [], reservedIDs: data.removedAccountIDs)
        let calendar = Calendar.current
        func key(_ day: Date, _ cents: Int64, _ kind: EntryKind, _ currency: Currency, _ account: UUID?) -> String {
            "\(calendar.startOfDay(for: day).timeIntervalSinceReferenceDate)|\(cents)|\(kind.rawValue)|\(currency.rawValue)|\(account?.uuidString ?? "")"
        }
        var existing: [String: Int] = [:]
        if skippingSimilar {
            for entry in data.entries where !usesAccounts || entry.kind != .transfer {
                let id = usesAccounts ? entry.accountID : nil
                existing[key(entry.date, entry.cents, entry.kind, entry.displayCurrency, id), default: 0] += 1
            }
        }
        var preview = StatementImportPreview()
        for operation in operations {
            let source = operation.details.sourceAccount(in: operation.currency)
            let previous = operation.legacyID.flatMap { legacy[$0] }
            let previousSource = previous?.importedDetails?.sourceAccount(in: operation.currency)
            let wasImportedBeforeAccounts = previous != nil && (previousSource == nil || previousSource?.id == source?.id)
            if !known.insert(operation.id).inserted || wasImportedBeforeAccounts {
                preview.alreadyAdded += 1
                continue
            }
            let id = usesAccounts ? source.map {
                directory.selection(accountChoices[$0.id], for: $0) ?? directory.match($0) ?? directory.availableID(for: $0)
            } : nil
            let similar = key(operation.date, operation.cents, operation.kind, operation.currency, id)
            if let count = existing[similar], count > 0 {
                existing[similar] = count - 1
                preview.similar += 1
            } else {
                preview.new.append(operation)
                if usesAccounts {
                    let posting = directory.resolve(operation, choosing: accountChoices)
                    if operation.kind == .transfer, posting.transfer == nil { preview.unresolvedTransfers += 1 }
                }
            }
        }
        return preview
    }

    /// Adds statement operations to the journal. Income uses the built-in income categories.
    /// Other operations can create a named category or use the selected fallback.
    func importOperations(_ operations: [StatementOperation], fallbackCategoryID: String, skippingSimilar: Bool,
                          accountChoices: [UUID: UUID] = [:]) throws -> Int {
        let newOperations = importPreview(operations, skippingSimilar: skippingSimilar, accountChoices: accountChoices).new
        guard !newOperations.isEmpty else { return 0 }

        var updated = data
        let locale = appLocale
        func categoryKey(_ name: String) -> String {
            name.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: locale)
        }
        var categoryIDs: [String: String] = [:]
        for category in categories {
            let key = categoryKey(category.title)
            if categoryIDs[key] == nil { categoryIDs[key] = category.id }
        }
        var incomeIDs: [String: String] = [:]
        if newOperations.contains(where: { $0.kind == .income }) {
            // An exported category can use a different app language from this device.
            let localizedBundles = Bundle.main.localizations.compactMap {
                Bundle.main.url(forResource: $0, withExtension: "lproj").flatMap(Bundle.init(url:))
            }
            for bundle in [Bundle.main] + localizedBundles {
                for category in IncomeCategory.allCases {
                    let key = categoryKey(category.title(in: bundle))
                    if incomeIDs[key] == nil { incomeIDs[key] = category.rawValue }
                }
            }
        }
        var byNote: [String: String] = [:]
        for entry in entries where !entry.note.isEmpty {
            let key = "\(entry.kind.rawValue)|\(Self.merchantKey(entry.note))"
            if byNote[key] == nil { byNote[key] = entry.categoryID }
        }
        let fallback = category(for: fallbackCategoryID).id
        var custom = updated.customCategories ?? []
        let ownCount = custom.filter { !$0.isBuiltIn }.count
        var created = 0
        var directory = AccountDirectory(data.accounts ?? [], reservedIDs: data.removedAccountIDs)
        for operation in newOperations {
            let categoryID: String
            let name = operation.category?.cleaned ?? ""
            let remembered = operation.note.isEmpty ? nil : byNote["\(operation.kind.rawValue)|\(Self.merchantKey(operation.note))"]
            if usesAccounts && operation.kind == .transfer {
                categoryID = Category.other.rawValue
            } else if operation.kind == .income {
                let recorded = remembered.flatMap(IncomeCategory.init(rawValue:))
                let named = name.isEmpty ? recorded?.rawValue : incomeIDs[categoryKey(name)]
                categoryID = named ?? IncomeCategory.other.rawValue
            } else if !name.isEmpty {
                let key = categoryKey(name)
                if let existing = categoryIDs[key] {
                    categoryID = existing
                } else {
                    let styles = Category.allCases
                    let category = ExpenseCategory(name: name, icon: "tag", style: styles[(ownCount + created) % styles.count])
                    created += 1
                    custom.append(category)
                    categoryIDs[key] = category.id
                    categoryID = category.id
                }
            } else if let remembered {
                categoryID = remembered
            } else {
                categoryID = fallback
            }
            var entry = LedgerEntry(
                id: operation.id, cents: operation.cents, kind: operation.kind, categoryID: categoryID,
                date: operation.date, note: operation.note, currency: operation.currency,
                importedDetails: operation.details
            )
            if usesAccounts {
                let posting = directory.resolve(operation, choosing: accountChoices)
                entry.accountID = posting.sourceID
                entry.transfer = posting.transfer
            }
            updated.entries.append(entry)
        }
        if !directory.added.isEmpty { updated.accounts = (updated.accounts ?? []) + directory.added }
        if custom != (updated.customCategories ?? []) { updated.customCategories = custom }
        guard try FolderSync.journalFits(updated) else { throw FinanceHistoryArchive.Failure.journalTooLarge }
        commit(updated)
        return newOperations.count
    }

    /// Bank descriptions of one shop differ in card numbers, dates and receipt numbers; letters stay.
    static func merchantKey(_ note: String) -> String {
        note.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: appLocale)
            .split { !$0.isLetter }
            .joined(separator: " ")
    }

    // The inbox tombstone and the confirmed entry must use different IDs for family merging.
    private static func confirmedPaymentID(_ id: UUID) -> UUID {
        let bytes = id.uuid
        return UUID(uuid: (bytes.0 ^ 0x80, bytes.1, bytes.2, bytes.3, bytes.4, bytes.5, bytes.6, bytes.7,
                           bytes.8, bytes.9, bytes.10, bytes.11, bytes.12, bytes.13, bytes.14, bytes.15))
    }

    @discardableResult
    func save(_ entry: LedgerEntry, confirming paymentID: UUID? = nil) -> Bool {
        guard !journalNeedsRecovery else { return false }
        var entry = entry
        var updated = data
        var recurring: RecurringPaymentReview?
        if let paymentID {
            guard let index = updated.inbox.firstIndex(where: { $0.id == paymentID }) else { return false }
            recurring = updated.inbox[index].recurring
            if let recurring {
                entry.id = recurring.entryID
                entry.kind = recurring.kind
            } else if updated.inbox[index].source == "Apple Pay" {
                entry.id = Self.confirmedPaymentID(paymentID)
            }
            updated.inbox.remove(at: index)
        }
        if let table = entry.exchangeRates {
            var shared = updated.exchangeRates ?? [:]
            shared[table.day] = shared[table.day]?.fillingMissingQuotes(from: table) ?? table
            updated.exchangeRates = shared
            entry.exchangeRates = nil
        }
        let index = updated.entries.firstIndex(where: { $0.id == entry.id })
        let previous = index.map { updated.entries[$0] }
        if usesAccounts && entry.kind != .transfer {
            if let id = entry.accountID, !activeAccounts.contains(where: { $0.id == id }),
               previous?.accountID != id { return false }
            entry.accountID = entry.accountID ?? previous?.accountID
                ?? (previous == nil && entry.importedDetails == nil ? primaryAccount?.id : nil)
        } else if !usesAccounts {
            if entry.transfer != nil && previous?.transfer == nil { return false }
            entry.accountID = previous?.accountID
            entry.transfer = previous?.transfer
        }
        if usesAccounts, entry.kind == .transfer, let transfer = entry.transfer {
            let active = activeAccounts
            let directory = AccountDirectory(accounts)
            let previousSource = previous?.accountID
            let previousDestination = previous.flatMap { prior in
                prior.transfer?.destinationID ?? importedReceivingAccountID(for: prior, in: directory)
            }
            let previousReceivingCurrency = previous?.transfer?.currency
                ?? previous?.importedDetails?.destinationCurrency ?? previous?.displayCurrency
            guard entry.accountID == previousSource && entry.displayCurrency == previous?.displayCurrency
                    || active.contains(where: { $0.id == entry.accountID && $0.currency == entry.displayCurrency }),
                  transfer.destinationID == previousDestination && transfer.currency == previousReceivingCurrency
                    || active.contains(where: { $0.id == transfer.destinationID && $0.currency == transfer.currency })
            else { return false }
        }
        if let previous {
            entry.importedDetails = previous.importedDetails
            entry.accountBalanceExcluded = previous.accountBalanceExcluded
        }
        guard entry.hasValidAccountTransfer else { return false }
        if let index, let previous {
            entry.authorID = previous.authorID
            entry.updatedAt = previous.updatedAt
            updated.entries[index] = entry
        } else {
            entry.authorID = recurring == nil ? registerCurrentAuthor(in: &updated) : recurring?.authorID
            updated.entries.append(entry)
        }
        commit(updated)
        return true
    }
    @discardableResult
    func deleteEntry(_ id: UUID) -> Deletion? {
        guard let entry = data.entries.first(where: { $0.id == id }) else { return nil }
        update { $0.entries.removeAll { $0.id == id } }
        return Deletion(record: .entry(entry))
    }
    func ignore(_ id: UUID) { update { $0.inbox.removeAll { $0.id == id } } }

    func save(_ event: FamilyEvent) {
        var event = event
        var updated = data
        if let index = updated.events.firstIndex(where: { $0.id == event.id }) {
            let current = updated.events[index]
            event.authorID = current.authorID
            event.updatedAt = current.updatedAt
            // Editing a reminder can stay open while the other phone completes it.
            event.completedAt = current.completedAt
            event.completedByID = current.completedByID
            if event.completedAt != nil {
                event.reminderMinutes = current.reminderMinutes
                event.notificationAt = current.notificationAt
            }
            updated.events[index] = event
        } else {
            event.authorID = registerCurrentAuthor(in: &updated)
            updated.events.append(event)
        }
        commit(updated)
        // A repeating one whose first time has already passed moves on to its next at once.
        rollEventSeries()
        // The new time takes the notification and its repeats with it at once, not at the next launch.
        Task { @MainActor in await reconcileReminders() }
    }
    @discardableResult
    func deleteEvent(_ id: UUID) -> Deletion? {
        guard let index = data.events.firstIndex(where: { $0.id == id }) else { return nil }
        let event = data.events[index]
        update { $0.events.removeAll { $0.id == id } }
        Task { @MainActor in await removeNotifications(of: id) }
        return Deletion(record: .event(event, index: index))
    }
    func completeEvent(_ id: UUID, at now: Date = .now) {
        guard let index = data.events.firstIndex(where: { $0.id == id && $0.completedAt == nil }) else { return }
        if data.events[index].recurrence != nil {
            // This time goes to «Прошедшие» done (a done one has no notification), the series moves on to the next
            // with its notification.
            update { journal in
                let memberID = registerCurrentAuthor(in: &journal)
                journal.events[index].setCompletion(at: now, by: memberID)
            }
            rollEventSeries(now: now)
            Task { @MainActor in
                await removeDeliveredNotifications(of: id)
                await reconcileReminders()
            }
            return
        }
        update { journal in
            let memberID = registerCurrentAuthor(in: &journal)
            journal.events[index].setCompletion(at: now, by: memberID)
            journal.events[index].reminderMinutes = nil
            journal.events[index].notificationAt = nil
        }
        // The reminder and every repeat until «Выполнено», pending and already shown.
        Task { @MainActor in await removeNotifications(of: id) }
    }
    /// The circle of a done reminder tapped again: not done; its notification was dropped with «Выполнено».
    func reopenEvent(_ id: UUID) {
        guard let index = data.events.firstIndex(where: { $0.id == id && $0.completedAt != nil }) else { return }
        update { $0.events[index].setCompletion(at: nil) }
    }

    enum Postponement: Equatable { case hour, day }

    /// «Отложить» in «Напоминания»: the reminder itself moves an hour or a day later — from its own time while that is
    /// ahead, from now once it has passed — and is not done any more. Its notification goes with it, the same time
    /// before; one without a notification gets one at the new time, since putting off is asking to be reminded.
    func postponeEvent(_ id: UUID, _ postponement: Postponement, now: Date = .now, calendar: Calendar = .current) {
        guard let index = data.events.firstIndex(where: { $0.id == id }) else { return }
        let event = data.events[index]
        // An all-day one moves by days, from its own day or from today.
        let postponement = event.isAllDay ? .day : postponement
        let start = event.isAllDay ? max(calendar.startOfDay(for: event.date), calendar.startOfDay(for: now))
            : event.date > now ? event.date : Date(timeIntervalSinceReferenceDate: (now.timeIntervalSinceReferenceDate / 60).rounded(.down) * 60)
        let date = switch postponement {
        case .hour: start.addingTimeInterval(3_600)
        case .day: calendar.date(byAdding: .day, value: 1, to: start) ?? start.addingTimeInterval(86_400)
        }
        update { journal in
            var moved = journal.events[index]
            let lead = moved.reminderDate.map { moved.date.timeIntervalSince($0) }
            moved.date = date
            moved.setCompletion(at: nil)
            if let lead, moved.notificationAt != nil {
                moved.notificationAt = date.addingTimeInterval(-lead)
            } else if lead == nil {
                moved.notificationAt = nil
                moved.reminderMinutes = 0
            }
            journal.events[index] = moved
        }
        Task { @MainActor in await reconcileReminders() }
    }

    func list(_ id: UUID) -> ShoppingList? { lists.first { $0.id == id } }
    func addList(_ name: String, icon: String = ShoppingList.defaultIcon, color: ListColor? = nil) -> UUID {
        var updated = data
        let authorID = registerCurrentAuthor(in: &updated)
        let list = ShoppingList(name: name, icon: icon, color: color?.rawValue, authorID: authorID)
        updated.lists.append(list)
        commit(updated)
        return list.id
    }

    private func updateList(_ id: UUID, _ change: (inout ShoppingList) -> Void) {
        guard let index = data.lists.firstIndex(where: { $0.id == id }) else { return }
        update { change(&$0.lists[index]) }
    }

    func editList(_ id: UUID, name: String, icon: String, color: ListColor? = nil) {
        updateList(id) { list in
            list.name = name
            list.icon = icon
            // An untouched colour stays as it was, so an old list keeps having none.
            if let color, color != list.displayColor || list.color != nil { list.color = color.rawValue }
        }
    }

    @discardableResult
    func deleteList(_ id: UUID) -> Deletion? {
        guard let index = data.lists.firstIndex(where: { $0.id == id }) else { return nil }
        let list = data.lists[index]
        update { $0.lists.removeAll { $0.id == id } }
        return Deletion(record: .list(list, index: index))
    }

    func saveNote(_ text: String, replacing original: ShoppingNote?, in listID: UUID) -> Bool {
        let text = text.cleaned
        guard !text.isEmpty,
              let index = data.lists.firstIndex(where: { $0.id == listID }) else { return false }
        var updated = data
        var list = updated.lists[index]
        if let original {
            guard list.notes.contains(original) else { return false }
            if original.id == listID {
                list.note = text
            } else if let noteIndex = list.additionalNotes?.firstIndex(where: { $0.id == original.id }) {
                list.additionalNotes?[noteIndex].text = text
            }
        } else {
            let authorID = registerCurrentAuthor(in: &updated)
            list.additionalNotes = (list.additionalNotes ?? []) + [ShoppingNote(text: text, authorID: authorID)]
        }
        updated.lists[index] = list
        commit(updated)
        return true
    }

    @discardableResult
    func deleteNote(_ id: UUID, from listID: UUID) -> Deletion? {
        guard let original = self.list(listID), let note = original.notes.first(where: { $0.id == id }) else { return nil }
        let index = original.additionalNotes?.firstIndex(where: { $0.id == id }) ?? 0
        updateList(listID) { list in
            if id == listID {
                list.note = nil
            } else {
                let remaining = (list.additionalNotes ?? []).filter { $0.id != id }
                list.additionalNotes = remaining.isEmpty ? nil : remaining
            }
        }
        return Deletion(record: .note(note, listID: listID, index: index))
    }

    @discardableResult
    func addItem(_ name: String, to listID: UUID, recognizeQuantity: Bool = true) -> Bool {
        addItems([name], to: listID, recognizeQuantity: recognizeQuantity)
    }

    /// Returns true if any name was already in the unchecked part of the list.
    @discardableResult
    func addItems(_ names: [String], to listID: UUID, recognizeQuantity: Bool = true) -> Bool {
        guard !journalNeedsRecovery, let index = data.lists.firstIndex(where: { $0.id == listID }) else { return false }
        var list = data.lists[index]
        let device = defaults.string(forKey: ShoppingQuickEntry.deviceKey) ?? UUID().uuidString
        var updated = data
        let now = Date.now
        var pending: Set<String> = []
        var checked: [String: Int] = [:]
        for (index, item) in list.items.enumerated() {
            let key = ShoppingQuickEntry.key(item.name)
            if item.isChecked {
                if checked[key] == nil { checked[key] = index }
            } else {
                pending.insert(key)
            }
        }
        var containedDuplicate = false
        for name in names {
            let parts = ShoppingQuantity.split(name, enabled: recognizeQuantity)
            let key = ShoppingQuickEntry.key(parts.name)
            guard !key.isEmpty else { continue }
            guard pending.insert(key).inserted else {
                containedDuplicate = true
                continue
            }
            let savedName: String
            if let index = checked[key] {
                list.items[index].setChecked(at: nil)
                if let quantity = parts.quantity { list.items[index].quantity = quantity }
                savedName = list.items[index].name
            } else {
                let authorID = registerCurrentAuthor(in: &updated)
                list.items.append(.init(name: parts.name, authorID: authorID, quantity: parts.quantity, createdAt: now))
                savedName = parts.name
            }
            if list.purchaseFrequency == nil { list.purchaseFrequency = [:] }
            list.purchaseFrequency?[key, default: ShoppingFrequency(name: savedName)].record(on: device)
        }
        guard list != data.lists[index] else { return containedDuplicate }
        defaults.set(device, forKey: ShoppingQuickEntry.deviceKey)
        list.lastPurchaseActivity = max(list.purchaseActivity, now)
        updated.lists[index] = list
        commit(updated, at: now)
        return containedDuplicate
    }
    func toggleItem(_ id: UUID, in listID: UUID) {
        guard let list = data.lists.firstIndex(where: { $0.id == listID }),
              let item = data.lists[list].items.firstIndex(where: { $0.id == id }) else { return }
        if data.lists[list].items[item].isChecked {
            update { $0.lists[list].items[item].setChecked(at: nil) }
        } else {
            checkItem(at: .now, list: list, item: item)
        }
    }

    private func checkItem(at date: Date, list: Int, item: Int) {
        var updated = data
        let memberID = registerCurrentAuthor(in: &updated)
        updated.lists[list].items[item].setChecked(at: date, by: memberID)
        updated.lists[list].lastPurchaseActivity = max(data.lists[list].purchaseActivity, date)
        commit(updated, at: date)
    }

    func renameItem(_ id: UUID, in listID: UUID, to name: String, recognizeQuantity: Bool = true) {
        updateList(listID) { list in
            guard let item = list.items.firstIndex(where: { $0.id == id }) else { return }
            let parts = ShoppingQuantity.split(name, enabled: recognizeQuantity)
            list.items[item].name = parts.name
            if recognizeQuantity { list.items[item].quantity = parts.quantity }
        }
    }

    func resetCheckedItems(in listID: UUID) {
        updateList(listID) { list in
            for index in list.items.indices { list.items[index].setChecked(at: nil) }
        }
    }

    @discardableResult
    func deleteItem(_ id: UUID, from listID: UUID) -> Deletion? {
        deleteItems(from: listID) { $0.id == id }
    }

    func deleteCheckedItems(in listID: UUID) -> Deletion? {
        deleteItems(from: listID) { $0.isChecked }
    }

    private func deleteItems(from listID: UUID, matching matches: (ShoppingItem) -> Bool) -> Deletion? {
        guard let list = list(listID) else { return nil }
        let removed = list.items.enumerated().compactMap { index, item in
            matches(item) ? Deletion.RemovedItem(item: item, index: index) : nil
        }
        guard !removed.isEmpty else { return nil }
        let activity = list.purchaseActivity
        updateList(listID) {
            $0.items.removeAll(where: matches)
            if activity > ($0.lastPurchaseActivity ?? .distantPast) { $0.lastPurchaseActivity = activity }
        }
        return Deletion(record: .items(removed, listID: listID))
    }

    // MARK: Undoing a deletion

    /// Shows «Удалено: … · Отменить» for this deletion, replacing an older one.
    func offerUndo(_ deletion: Deletion?) {
        guard let deletion else { return }
        pendingDeletion = deletion
        DeletionUndo.announce(deletion)
        // One light tap for the deletion; every open tab draws the banner, so it is not played from there.
        Task { @MainActor in Haptics.play(.impact) }
    }

    /// Hides the banner unless a newer deletion has replaced it.
    func dismissUndo(_ id: Deletion.ID) {
        if pendingDeletion?.id == id { pendingDeletion = nil }
    }

    /// Puts a deleted record back with its ID and content: ticks, order, items and notes of a list,
    /// the reminder of an event. The restored record is dated now, so family sync treats it as newer
    /// than the deletion and no copy turns up twice. Returns false when it is already back or its list is gone.
    @discardableResult
    func restore(_ deletion: Deletion) -> Bool {
        dismissUndo(deletion.id)
        guard !journalNeedsRecovery else { return false }
        var updated = data
        switch deletion.record {
        case .entry(let entry):
            guard !updated.entries.contains(where: { $0.id == entry.id }) else { return false }
            updated.entries.append(entry)
        case .event(let event, let index):
            guard !updated.events.contains(where: { $0.id == event.id }) else { return false }
            updated.events.insert(event, at: min(index, updated.events.count))
        case .occurrence(let before):
            guard let index = updated.events.firstIndex(where: { $0.id == before.id }) else { return false }
            updated.events[index] = before
        case .series(let removed):
            var restored = false
            for entry in removed.sorted(by: { $0.index < $1.index }) where !updated.events.contains(where: { $0.id == entry.event.id }) {
                updated.events.insert(entry.event, at: min(entry.index, updated.events.count))
                updated.deletedRecords?.removeValue(forKey: entry.event.journalKey)
                restored = true
            }
            guard restored else { return false }
        case .recurring(let payment, let index):
            var payments = updated.recurringPayments ?? []
            guard !payments.contains(where: { $0.id == payment.id }) else { return false }
            payments.insert(payment, at: min(index, payments.count))
            updated.recurringPayments = payments
        case .account(let account, let index):
            var accounts = updated.accounts ?? []
            guard !accounts.contains(where: { $0.id == account.id }),
                  let removal = updated.accountRemovals?[account.id.uuidString], !removal.isRestored else { return false }
            accounts.insert(account, at: min(index, accounts.count))
            updated.accounts = accounts
            updated.accountRemovals?[account.id.uuidString] = removal.restored()
        case .list(let list, let index):
            guard !updated.lists.contains(where: { $0.id == list.id }) else { return false }
            updated.lists.insert(list, at: min(index, updated.lists.count))
        case .items(let removed, let listID):
            guard let position = updated.lists.firstIndex(where: { $0.id == listID }) else { return false }
            var items = updated.lists[position].items
            let existing = Set(items.map(\.id))
            for entry in removed where !existing.contains(entry.item.id) {
                items.insert(entry.item, at: min(entry.index, items.count))
                updated.deletedRecords?.removeValue(forKey: entry.item.journalKey)
            }
            guard items.count > existing.count else { return false }
            updated.lists[position].items = items
        case .note(let note, let listID, let index):
            guard let position = updated.lists.firstIndex(where: { $0.id == listID }) else { return false }
            if note.id == listID {
                // The list's original note lives in its own field.
                guard updated.lists[position].note == nil else { return false }
                updated.lists[position].note = note.text
            } else {
                var notes = updated.lists[position].additionalNotes ?? []
                guard !notes.contains(where: { $0.id == note.id }) else { return false }
                notes.insert(note, at: min(index, notes.count))
                updated.lists[position].additionalNotes = notes
            }
        }
        // Undone here, so the marker goes. A copy that already synced keeps it, and the newer record outweighs it.
        if let key = deletion.journalKey { updated.deletedRecords?.removeValue(forKey: key) }
        if updated.deletedRecords?.isEmpty == true { updated.deletedRecords = nil }
        commit(updated)
        switch deletion.record {
        case .event, .occurrence, .series: Task { @MainActor in await reconcileReminders() }
        default: break
        }
        return true
    }
}

extension FamilyStore {
    var recurringPayments: [RecurringPayment] { data.recurringPayments ?? [] }

    @discardableResult
    func saveRecurringPayment(_ payment: RecurringPayment) -> Bool {
        guard !journalNeedsRecovery, payment.isValid else { return false }
        var updated = data
        if let author = payment.authorID, author == myMember?.id {
            _ = registerCurrentAuthor(in: &updated)
        }
        var payments = updated.recurringPayments ?? []
        if let index = payments.firstIndex(where: { $0.id == payment.id }) {
            payments[index] = payment
        } else {
            payments.append(payment)
        }
        updated.recurringPayments = payments
        guard (try? FolderSync.journalFits(updated)) == true else { return false }
        commit(updated)
        return true
    }

    func setRecurringPaused(_ id: UUID, _ paused: Bool, now: Date = .now) {
        guard let index = recurringPayments.firstIndex(where: { $0.id == id }), recurringPayments[index].paused != paused else { return }
        let calendar = recurringPayments[index].calendar
        update { journal in
            journal.recurringPayments?[index].paused = paused
            if !paused { journal.recurringPayments?[index].resumedOn = PaymentDay(now, in: calendar) }
        }
    }

    func deleteRecurringPayment(_ id: UUID) -> Deletion? {
        let payments = recurringPayments
        guard let index = payments.firstIndex(where: { $0.id == id }) else { return nil }
        update { $0.recurringPayments?.remove(at: index) }
        return Deletion(record: .recurring(payments[index], index: index))
    }

    /// Generates both destinations in one write. The watermark also remembers
    /// occurrences whose resulting entry or review has since been deleted.
    @discardableResult
    func generateRecurringPayments(now: Date = .now) -> Bool {
        // Repeating reminders move on at the same moments as the regular payments (`rollEventSeries`).
        let rolled = rollEventSeries(now: now)
        guard !journalNeedsRecovery, !recurringPayments.isEmpty else { return rolled }
        var through = data.recurringThrough ?? [:]
        let due = recurringPayments.compactMap { payment -> (RecurringPayment, [PaymentDay])? in
            guard includesIncome || payment.kind != .income else { return nil }
            let days = payment.dueDays(at: now, after: through[payment.journalKey])
            return days.isEmpty ? nil : (payment, days)
        }
        guard !due.isEmpty else { return rolled }
        var updated = data
        var known = Set(updated.entries.map(\.id)).union(updated.inbox.map(\.id))
        let deleted = updated.deletedRecords ?? [:]
        var occurrenceTimes: [String: Date] = [:]
        let accountID = usesAccounts ? primaryAccount?.id : nil
        for (payment, days) in due {
            for day in days {
                guard let date = day.date(in: payment.calendar) else { continue }
                through[payment.journalKey] = day
                let entryID = payment.occurrenceID(on: day)
                let reviewID = payment.occurrenceID(on: day, forReview: true)
                guard !known.contains(entryID), !known.contains(reviewID),
                      deleted[entryID.uuidString] == nil, deleted[reviewID.uuidString] == nil else { continue }
                if payment.mode == .automatic {
                    updated.entries.append(LedgerEntry(id: entryID, cents: payment.cents, kind: payment.kind,
                        categoryID: payment.categoryID, date: date, note: payment.note, currency: payment.currency,
                        authorID: payment.authorID, accountID: accountID))
                    known.insert(entryID)
                    occurrenceTimes[entryID.uuidString] = date
                } else {
                    let category = category(for: payment.categoryID)
                    updated.inbox.append(IncomingPayment(id: reviewID, merchant: payment.note.isEmpty ? category.title : payment.note,
                        cents: payment.cents, date: date, source: "Recurring", suggestion: category.style,
                        paymentCurrency: payment.currency, suggestedCategoryID: payment.categoryID,
                        recurring: RecurringPaymentReview(entryID: entryID, kind: payment.kind, authorID: payment.authorID, note: payment.note)))
                    known.insert(reviewID)
                    occurrenceTimes[reviewID.uuidString] = date
                }
            }
        }
        updated.recurringThrough = through
        guard (try? FolderSync.journalFits(updated)) == true else { return rolled }
        commit(updated, recurringOccurrenceTimes: occurrenceTimes)
        return true
    }

    func upcomingRecurringDays(for payment: RecurringPayment, now: Date, limit: Int = 1) -> [PaymentDay] {
        let calendar = payment.calendar
        let today = PaymentDay(now, in: calendar)
        let latest = data.recurringThrough?[payment.journalKey]?.date(in: calendar)
        let following = latest.flatMap { calendar.date(byAdding: .day, value: 1, to: $0) }
        let first = following.map { max(today, PaymentDay($0, in: calendar)) } ?? today
        return payment.upcomingDays(from: first, limit: limit)
    }

    func recurringReminders(after now: Date) -> [JournalReminder] {
        recurringPayments.flatMap { payment -> [JournalReminder] in
            guard payment.reminds, includesIncome || payment.kind != .income else { return [] }
            let calendar = payment.calendar
            return upcomingRecurringDays(for: payment, now: now, limit: 5).compactMap { day in
                guard let charge = day.date(in: calendar),
                      let previousDay = calendar.date(byAdding: .day, value: -1, to: charge),
                      let reminder = calendar.date(bySettingHour: 9, minute: 0, second: 0, of: previousDay),
                      reminder > now else { return nil }
                let title = payment.note.isEmpty ? category(for: payment.categoryID).title : payment.note
                let amount = money(payment.cents, in: payment.currency)
                let body = payment.kind == .income
                    ? String(localized: "Завтра ожидается доход \(amount).")
                    : String(localized: "Завтра ожидается расход \(amount).")
                return JournalReminder(id: JournalReminder.recurringPrefix + payment.occurrenceID(on: day).uuidString,
                                       date: reminder, title: title, body: body)
            }.prefix(3).map { $0 }
        }
    }
}

var appLocale: Locale {
    let language = Bundle.main.preferredLocalizations.first ?? "ru"
    let region = Locale.current.region?.identifier ?? "BY"
    return Locale(identifier: "\(language)_\(region)")
}

func money(_ cents: Int64, grouped: Bool = true, locale: Locale = appLocale) -> String {
    let format = Decimal.FormatStyle.number.precision(.fractionLength(2)).locale(locale)
    return (Decimal(cents) / 100).formatted(grouped ? format : format.grouping(.never))
}

func moneyInput(_ cents: Int64 = 0) -> String {
    money(cents, grouped: false, locale: .autoupdatingCurrent)
}

func money(_ cents: Int64, in currency: Currency) -> String {
    "\(money(cents)) \(currency.rawValue)"
}

func parseMoney(_ text: String, maximumCents: Int64 = 999_999_999) -> Int64? {
    let normalized = text.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: ",", with: ".")
    let digits = String(maximumCents / 100).count
    let pattern = #"^[0-9]{1,\#(digits)}(\.[0-9]{1,2})?$"#
    guard normalized.range(of: pattern, options: .regularExpression) != nil,
          let decimal = Decimal(string: normalized, locale: Locale(identifier: "en_US_POSIX")),
          decimal > 0, decimal * 100 <= Decimal(maximumCents) else { return nil }
    return NSDecimalNumber(decimal: decimal * 100).int64Value
}

func longDate(_ date: Date) -> String {
    date.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(appLocale))
}

func clock(_ date: Date) -> String { date.formatted(.dateTime.hour().minute().locale(appLocale)) }

extension String {
    var cleaned: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}
