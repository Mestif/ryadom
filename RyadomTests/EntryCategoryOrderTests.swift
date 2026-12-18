import Foundation
import Testing
@testable import Ryadom

@Suite("Порядок категорий в форме операции")
struct EntryCategoryOrderTests {
    private let now = Date(timeIntervalSinceReferenceDate: 820_000_000)
    private let categories = Category.allCases.map(ExpenseCategory.init)

    @Test func ranksFamilyExpensesFromTheLastNinetyDaysAndKeepsOtherLast() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let boundary = now.addingTimeInterval(-90 * 86_400)
        let entries = [
            LedgerEntry(cents: 100, categoryID: "transport", date: now),
            LedgerEntry(cents: 100, categoryID: "groceries", date: now),
            LedgerEntry(cents: 100, categoryID: "home", date: now, authorID: UUID()),
            LedgerEntry(cents: 100, categoryID: "home", date: boundary, authorID: UUID()),
            LedgerEntry(cents: 100, categoryID: "health", date: boundary.addingTimeInterval(-1)),
            LedgerEntry(cents: 100, categoryID: "health", date: now.addingTimeInterval(1)),
            LedgerEntry(cents: 100, kind: .income, categoryID: "health", date: now),
            LedgerEntry(cents: 100, kind: .transfer, categoryID: "health", date: now)
        ] + (0..<4).map { _ in LedgerEntry(cents: 100, categoryID: "other", date: now) }
        let order = EntryCategoryOrder(categories: categories, entries: entries, kind: .expense,
                                       byFrequency: true, now: now, calendar: calendar)
        #expect(order.applying(to: categories).map(\.id) == ["home", "groceries", "transport", "family", "health", "other"])
    }

    @Test func keepsRanksWhileCategoryDetailsChange() {
        let order = EntryCategoryOrder(categories: categories, entries: [LedgerEntry(cents: 100, categoryID: "home", date: now)],
                                       kind: .expense, byFrequency: true, now: now)
        var renamed = ExpenseCategory(.home)
        renamed.name = "Дом семьи"
        let updated = categories.reversed().filter { $0.id != "transport" }.map { $0.id == renamed.id ? renamed : $0 }
        let added = ExpenseCategory(name: "Кафе", icon: "fork.knife", style: .home)
        let result = order.applying(to: [added] + updated)
        #expect(result.map(\.id) == ["home", "groceries", "family", "health", added.id, "other"])
        #expect(result.first?.name == "Дом семьи")
    }

    @Test func usesCatalogueOrderWithoutHistoryOrWhenTurnedOff() {
        let starter = StarterExpenseCategory.allCases.map(\.category)
        let fresh = EntryCategoryOrder(categories: starter, entries: [], kind: .expense, byFrequency: true, now: now)
        #expect(fresh.applying(to: starter) == starter)
        let entries = [LedgerEntry(cents: 100, categoryID: "home", date: now)]
        let disabled = EntryCategoryOrder(categories: categories, entries: entries, kind: .expense, byFrequency: false, now: now)
        #expect(disabled.applying(to: categories) == categories)
    }

    @Test func ranksIncomeSeparately() {
        let categories = IncomeCategory.allCases.map(ExpenseCategory.init(income:))
        let entries = [LedgerEntry(cents: 100, kind: .income, categoryID: "income-gift", date: now),
                       LedgerEntry(cents: 100, categoryID: "income-salary", date: now)]
        let order = EntryCategoryOrder(categories: categories, entries: entries, kind: .income, byFrequency: true, now: now)
        #expect(order.applying(to: categories).map(\.id) == ["income-gift", "income-salary", "income-side-job", "income-refund", "income-other"])
    }
}
