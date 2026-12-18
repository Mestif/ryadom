import Foundation
import Testing
@testable import Ryadom

struct IncomeBudgetTests {
    private let file = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID()).json")
    private let suite = "income-budget-\(UUID())"

    @Test func includesIncomeOnlyWhenEnabledAndExcludesTransfers() {
        let storage = JournalStorage(url: file)
        let defaults = UserDefaults(suiteName: suite)!
        defer {
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: file)
        }
        let store = FamilyStore(defaults: defaults, storage: storage)
        let period = DateInterval(start: t0, end: at(10))
        store.save(LedgerEntry(cents: 2_500, categoryID: "groceries", date: at(1)))
        store.save(LedgerEntry(cents: 8_000, kind: .income, categoryID: IncomeCategory.salary.rawValue, date: at(2)))
        store.save(LedgerEntry(cents: 4_000, kind: .transfer, categoryID: "other", date: at(3)))
        store.save(LedgerEntry(cents: 3_000, kind: .income, categoryID: IncomeCategory.sideJob.rawValue, date: at(10)))
        #expect(!store.includesIncome)
        #expect(store.budgetTotals(in: period).remaining(budget: 10_000) == 7_500)
        #expect(store.budgetTotals(in: period).spent == 2_500)

        store.setIncludesIncome(true)
        let totals = store.budgetTotals(in: period)
        #expect(totals.received == 8_000)
        #expect(totals.balance == 5_500)
        #expect(totals.remaining(budget: 10_000) == 7_500)
        #expect(totals.remaining(budget: 2_000) == -500)
        store.setIncludesIncome(false)
        #expect(store.budgetTotals(in: period).received == 0)
        #expect(store.entries.filter { $0.kind == .income }.count == 2)
        #expect(store.flush())
        #expect(FamilyStore(defaults: defaults, storage: storage).data.includesIncome == false)
    }

    @Test func importedIncomeCountsAndWaitsForExchangeRate() throws {
        let store = FamilyStore(defaults: UserDefaults(suiteName: suite)!, storage: JournalStorage(url: file))
        defer {
            _ = store.flush()
            try? FileManager.default.removeItem(at: file)
        }
        let table = StatementTable(source: .csv, headers: ["Date", "Amount", "Type", "Currency", "Description"],
                                   rows: [["2026-12-01", "40.00", "income", "USD", "Salary"]])
        let preview = StatementParser.operations(in: table, mapping: StatementParser.guessMapping(table), rule: .minusIsExpense, currency: .byn)
        #expect(try store.importOperations(preview.operations, fallbackCategoryID: "other", skippingSimilar: false) == 1)
        let income = try #require(store.entries.first)
        #expect(income.kind == .income)
        let period = ExpensePeriod.month.interval(containing: income.date)
        #expect(store.budgetTotals(in: period).pending.isEmpty)

        store.setIncludesIncome(true)
        #expect(store.budgetTotals(in: period).pendingIncome.map(\.id) == [income.id])
        #expect(store.budgetTotals(in: period).balance == nil)
        #expect(store.budgetTotals(in: period).remaining(budget: 10_000) == 10_000)
        var withRate = income
        withRate.exchangeRates = ExchangeRateTable(day: income.exchangeDay, quotes: ["USD": 2, "BYN": 3])
        store.save(withRate)
        #expect(store.budgetTotals(in: period).balance == 6_000)
        #expect(store.history(in: period, categoryID: nil, matching: OperationSearch("salary")).map(\.id) == [income.id])
    }

    @Test func expensesWithoutARateLeaveBudgetAndCashBalancePending() {
        let expense = LedgerEntry(cents: 2_500, categoryID: "groceries", date: t0)
        let income = LedgerEntry(cents: 8_000, kind: .income, categoryID: IncomeCategory.salary.rawValue, date: t0)
        let totals = BudgetTotals(expenses: [(expense, nil)], income: [(income, 8_000)])
        #expect(totals.remaining(budget: 10_000) == nil)
        #expect(totals.balance == nil)
    }

    @Test func incomeSectionGroupsOnePeriodAndHistoryFiltersOperationsWithoutLosingImportedDetails() throws {
        let store = FamilyStore(defaults: UserDefaults(suiteName: suite)!, storage: JournalStorage(url: file))
        defer { _ = store.flush(); try? FileManager.default.removeItem(at: file) }
        store.setIncludesIncome(true)
        let period = DateInterval(start: t0, end: at(10))
        let details = ImportedFinanceDetails(account: "Statement", destinationAccount: nil, destinationCents: nil,
                                              destinationCurrency: nil, fields: ["Ref": "123"], dateOnly: nil)
        let imported = StatementOperation(id: UUID(), kind: .income, cents: 6_000, currency: .byn,
                                          date: at(1), note: "January contract", category: IncomeCategory.sideJob.title, details: details)
        #expect(try store.importOperations([imported], fallbackCategoryID: "other", skippingSimilar: false) == 1)
        let salary = LedgerEntry(cents: 8_000, kind: .income, categoryID: IncomeCategory.salary.rawValue, date: at(2))
        let pending = LedgerEntry(cents: 3_000, kind: .income, categoryID: IncomeCategory.salary.rawValue, date: at(3), currency: .eur)
        let older = LedgerEntry(cents: 3_000, kind: .income, categoryID: "other", date: at(-1))
        let expense = LedgerEntry(cents: 2_000, categoryID: "home", date: at(4), note: "January expense")
        for entry in [salary, pending, older, expense] { #expect(store.save(entry)) }

        let summary = store.incomeSummary(in: period)
        #expect(summary.entries.count == 3)
        #expect(summary.groups.map(\.id) == [IncomeCategory.salary.rawValue, IncomeCategory.sideJob.rawValue])
        #expect(summary.groups.map(\.cents) == [8_000, 6_000])
        #expect(summary.groups.map(\.pending) == [true, false])
        #expect(summary.received == 14_000)
        let search = OperationSearch("January")
        #expect(store.history(in: period, categoryID: nil, kind: .income, matching: search).map(\.id) == [imported.id])
        #expect(store.history(in: period, categoryID: nil, kind: .expense, matching: search).map(\.id) == [expense.id])
        #expect(store.history(in: period, categoryID: nil, matching: search).count == 2)

        var edit = try #require(store.entries.first { $0.id == imported.id })
        edit.cents = 9_000
        edit.categoryID = IncomeCategory.refund.rawValue
        edit.importedDetails = nil // The editor supplies editable fields only.
        #expect(store.save(edit))
        #expect(store.entries.first { $0.id == imported.id }?.importedDetails == details)
        #expect(store.incomeSummary(in: period).received == 17_000)
        let deleted = try #require(store.deleteEntry(imported.id))
        #expect(store.incomeSummary(in: period).received == 8_000)
        #expect(store.restore(deleted))
        #expect(store.incomeSummary(in: period).received == 17_000)
    }
}
