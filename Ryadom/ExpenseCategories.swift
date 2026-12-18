import Foundation

enum ExpenseCategoryCatalog: String, Codable {
    case starter
}

/// Existing category IDs and their six colour tones remain part of the journal format.
enum StarterExpenseCategory: String, CaseIterable {
    case groceries, dining, transport, car, home, subscriptions, health, clothing, children, entertainment, gifts, other

    static let newIDs = Set(allCases.map(\.rawValue)).subtracting(Category.allCases.map(\.rawValue))

    var title: String {
        switch self {
        case .groceries: Category.groceries.title
        case .dining: String(localized: "Кафе и рестораны")
        case .transport: Category.transport.title
        case .car: String(localized: "expense-category-car", defaultValue: "Авто")
        case .home: String(localized: "Дом и коммуналка")
        case .subscriptions: String(localized: "Связь и подписки")
        case .health: Category.health.title
        case .clothing: String(localized: "Одежда")
        case .children: String(localized: "Дети")
        case .entertainment: String(localized: "Развлечения")
        case .gifts: String(localized: "Подарки")
        case .other: Category.other.title
        }
    }

    var icon: String {
        switch self {
        case .groceries: Category.groceries.icon
        case .dining: "fork.knife"
        case .transport: Category.transport.icon
        case .car: "car"
        case .home: Category.home.icon
        case .subscriptions: "wifi"
        case .health: Category.health.icon
        case .clothing: "tshirt"
        case .children: "teddybear"
        case .entertainment: "film"
        case .gifts: "gift"
        case .other: Category.other.icon
        }
    }

    var style: Category {
        switch self {
        case .groceries, .children: .groceries
        case .dining, .home: .home
        case .transport, .subscriptions: .transport
        case .car, .other: .other
        case .health, .gifts: .health
        case .clothing, .entertainment: .family
        }
    }

    var category: ExpenseCategory { ExpenseCategory(id: rawValue, icon: icon, style: style) }
}

struct ExpenseCategoryVisibility: Codable, Equatable {
    var hidden: Bool
    var updatedAt: Date

    static func latest(_ first: Self, _ second: Self) -> Self {
        if first.updatedAt == second.updatedAt { return first.hidden ? first : second }
        return first.updatedAt > second.updatedAt ? first : second
    }
}

/// A new entry keeps the ranks it had on opening. It still shows live changes to category names and visibility.
struct EntryCategoryOrder {
    static let preferenceKey = "ryadom.entryCategoriesByFrequency"
    private let positions: [String: Int]
    private let otherID: String

    init(categories: [ExpenseCategory], entries: [LedgerEntry], kind: EntryKind, byFrequency: Bool,
         now: Date = .now, calendar: Calendar = .current) {
        otherID = kind == .income ? IncomeCategory.other.rawValue : Category.other.rawValue
        var counts: [String: Int] = [:]
        if byFrequency, let start = calendar.date(byAdding: .day, value: -90, to: now) {
            for entry in entries where entry.kind == kind && entry.date >= start && entry.date <= now {
                counts[entry.categoryID, default: 0] += 1
            }
        }
        // Swift's stable sort keeps the catalogue order when counts are equal.
        let ranked = categories.sorted { counts[$0.id, default: 0] > counts[$1.id, default: 0] }
        positions = Dictionary(uniqueKeysWithValues: ranked.enumerated().map { ($0.element.id, $0.offset) })
    }

    func applying(to categories: [ExpenseCategory]) -> [ExpenseCategory] {
        categories.sorted {
            if $0.id == otherID { return false }
            if $1.id == otherID { return true }
            // A category added while the sheet is open follows the original ranks.
            return positions[$0.id, default: .max] < positions[$1.id, default: .max]
        }
    }
}

extension FamilyData {
    static let newFamily = FamilyData(entries: [], inbox: [], events: [], lists: [], expenseCategoryCatalog: .starter)

    /// Choices made before joining a family don't turn a fresh device into a journal to merge.
    var isEmptyApartFromCategoryPreferences: Bool {
        var journal = self
        journal.expenseCategoryCatalog = nil
        journal.expenseCategoryVisibility = nil
        return journal == .empty
    }

    var referencedExpenseCategoryIDs: Set<String> {
        var ids = Set(entries.lazy.filter { $0.kind == .expense }.map(\.categoryID))
        ids.formUnion((recurringPayments ?? []).lazy.filter { $0.kind == .expense }.map(\.categoryID))
        ids.formUnion(inbox.compactMap(\.suggestedCategoryID))
        ids.formUnion((categoryLimits ?? []).map(\.categoryID))
        return ids
    }

    /// The family's own income categories, or a built-in one renamed or hidden: a reader before version 14 would
    /// take them for expense categories or drop them on its next write.
    var requiresIncomeCategoryJournalVersion: Bool {
        (customCategories ?? []).contains(where: \.isIncome)
            || (expenseCategoryVisibility ?? [:]).keys.contains { IncomeCategory(rawValue: $0) != nil }
    }

    var requiresCategoryJournalVersion: Bool {
        if expenseCategoryCatalog != nil || expenseCategoryVisibility != nil { return true }
        let newIDs = StarterExpenseCategory.newIDs
        return (customCategories ?? []).contains { newIDs.contains($0.id) }
            || !newIDs.isDisjoint(with: referencedExpenseCategoryIDs)
    }

    /// A device joining an existing folder keeps its records and takes the family's catalogue.
    func matchingExpenseCategoryCatalog(of family: FamilyData) -> FamilyData {
        guard expenseCategoryCatalog != family.expenseCategoryCatalog else { return self }
        var journal = self
        journal.expenseCategoryCatalog = family.expenseCategoryCatalog
        journal.expenseCategoryVisibility = nil
        return journal
    }
}

extension FamilyStore {
    var visibleExpenseCategories: [ExpenseCategory] { categories.filter { !isExpenseCategoryHidden($0.id) } }

    func isExpenseCategoryHidden(_ id: String) -> Bool {
        data.expenseCategoryVisibility?[id]?.hidden ?? false
    }

    /// Only a new folder for an empty journal starts a new catalogue.
    func prepareNewFamilyCategories() {
        guard data.isEmptyApartFromCategoryPreferences else { return }
        update { $0.expenseCategoryCatalog = .starter }
    }

    func setExpenseCategoryVisibility(_ shown: [String: Bool], at now: Date = .now) {
        let builtIns = Set((categories + incomeCategories).filter(\.isBuiltIn).map(\.id))
        var visibility = data.expenseCategoryVisibility ?? [:]
        for (id, show) in shown where builtIns.contains(id) {
            let hidden = !show
            guard isExpenseCategoryHidden(id) != hidden else { continue }
            let previous = visibility[id]?.updatedAt ?? .distantPast
            let next = Date(timeIntervalSinceReferenceDate: previous.timeIntervalSinceReferenceDate.nextUp)
            visibility[id] = ExpenseCategoryVisibility(hidden: hidden, updatedAt: max(now, next))
        }
        if !visibility.isEmpty { update { $0.expenseCategoryVisibility = visibility } }
    }

    /// «Другое» and «Прочие доходы» catch the operations of a deleted category, so they cannot be deleted themselves.
    func canDeleteCategory(_ id: String) -> Bool {
        id != Category.other.rawValue && id != IncomeCategory.other.rawValue
            && (categories + incomeCategories).contains { $0.id == id }
    }

    /// Operations a deletion would move: the expenses, or for an income category the income, filed under it.
    func operationCount(inCategory id: String) -> Int {
        let kind: EntryKind = isIncomeCategory(id) ? .income : .expense
        return data.entries.lazy.filter { $0.kind == kind && $0.categoryID == id }.count
    }

    /// «Удалить категорию». The family's own category goes for good: its operations and regular payments move to
    /// «Другое», a payment waiting for review loses the suggestion, and its limit goes. A built-in category is only
    /// hidden in the forms, as the eye in «Категории расходов» does; its operations stay where they are.
    /// Every change is a dated record, so the family's phones take it from the journal; the removed category leaves
    /// a deletion record like any other, which older builds already merge.
    func deleteCategory(_ id: String) {
        guard canDeleteCategory(id) else { return }
        if isIncomeCategory(id) { return deleteIncomeCategory(id) }
        let hasLimit = (data.categoryLimits ?? []).contains { $0.categoryID == id }
        if category(for: id).isBuiltIn {
            if hasLimit { removeCategoryLimits(of: id) }
            setExpenseCategoryVisibility([id: false])
            return
        }
        let other = Category.other.rawValue
        update { journal in
            for index in journal.entries.indices
            where journal.entries[index].kind == .expense && journal.entries[index].categoryID == id {
                journal.entries[index].categoryID = other
            }
            if var payments = journal.recurringPayments {
                for index in payments.indices where payments[index].kind == .expense && payments[index].categoryID == id {
                    payments[index].categoryID = other
                }
                journal.recurringPayments = payments
            }
            for index in journal.inbox.indices where journal.inbox[index].suggestedCategoryID == id {
                journal.inbox[index].suggestedCategoryID = nil
            }
            if hasLimit {
                let limits = (journal.categoryLimits ?? []).filter { $0.categoryID != id }
                journal.categoryLimits = limits.isEmpty ? nil : limits
            }
            journal.customCategories = (journal.customCategories ?? []).filter { $0.id != id }
        }
    }

    /// An income category: the family's own goes and its income and regular income move to «Прочие доходы»;
    /// a built-in one is only hidden in the income form.
    private func deleteIncomeCategory(_ id: String) {
        if IncomeCategory(rawValue: id) != nil {
            setExpenseCategoryVisibility([id: false])
            return
        }
        let other = IncomeCategory.other.rawValue
        update { journal in
            for index in journal.entries.indices
            where journal.entries[index].kind == .income && journal.entries[index].categoryID == id {
                journal.entries[index].categoryID = other
            }
            if var payments = journal.recurringPayments {
                for index in payments.indices where payments[index].kind == .income && payments[index].categoryID == id {
                    payments[index].categoryID = other
                }
                journal.recurringPayments = payments
            }
            journal.customCategories = (journal.customCategories ?? []).filter { $0.id != id }
        }
    }

    /// Every currency's limit of the category.
    private func removeCategoryLimits(of id: String) {
        update { journal in
            let limits = (journal.categoryLimits ?? []).filter { $0.categoryID != id }
            journal.categoryLimits = limits.isEmpty ? nil : limits
        }
    }
}
