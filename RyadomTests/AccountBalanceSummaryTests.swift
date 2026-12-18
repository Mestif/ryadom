import Foundation
import Testing
@testable import Ryadom

struct AccountBalanceSummaryTests {
    @Test func valuesNegativeAndPositivePositionsAtTheLatestCompleteQuote() throws {
        let now = Date()
        let yesterday = try #require(Calendar.current.date(byAdding: .day, value: -1, to: now))
        let todayKey = ExchangeRateTable.dayKey(for: now)
        let yesterdayKey = ExchangeRateTable.dayKey(for: yesterday)
        let accounts = [account(.byn), account(.eur), account(.usd)]
        let amounts = [accounts[0].id: Int64(95_000), accounts[1].id: 9_000, accounts[2].id: -1_100]
        var quotes = [
            todayKey: ExchangeRateTable(day: todayKey, quotes: ["BYN": 4]),
            yesterdayKey: ExchangeRateTable(day: yesterdayKey, quotes: ["BYN": 3.5, "USD": 1.1])
        ]
        let fallback = AccountBalanceSummary(accounts: accounts, amounts: amounts, currency: .byn, now: now) { quotes[$0] }
        #expect(fallback.cents == 123_000)
        #expect(fallback.rateDate.map(ExchangeRateTable.dayKey(for:)) == yesterdayKey)

        quotes[todayKey] = ExchangeRateTable(day: todayKey, quotes: ["BYN": 4, "USD": 1.1])
        let latest = AccountBalanceSummary(accounts: accounts, amounts: amounts, currency: .byn, now: now) { quotes[$0] }
        #expect(latest.cents == 127_000)
        #expect(latest.rateDate.map(ExchangeRateTable.dayKey(for:)) == todayKey)
    }

    @Test func waitsForRatesAndNeverShowsAPartialTotal() {
        let domestic = account(.byn)
        let foreign = account(.eur)
        let accounts = [domestic, foreign]
        let missingAccount = AccountBalanceSummary(accounts: accounts, amounts: [domestic.id: 25], currency: .byn, now: .now) { _ in nil }
        #expect(missingAccount.cents == nil)
        #expect(missingAccount.request == nil)
        let missingQuote = AccountBalanceSummary(accounts: accounts, amounts: [domestic.id: 25, foreign.id: 35], currency: .byn, now: .now) { _ in nil }
        #expect(missingQuote.cents == nil)
        #expect(missingQuote.request?.currencies == [.eur])
        let zero = AccountBalanceSummary(accounts: accounts, amounts: [domestic.id: -25, foreign.id: 0], currency: .byn, now: .now) { _ in nil }
        #expect(zero.cents == -25)
        #expect(zero.request == nil)
    }

    @Test func historyFiltersEitherSideOfATransferAndStillSupportsDatesCategoriesAndSearch() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("account-balances-\(UUID())")
        let store = FamilyStore(defaults: UserDefaults(suiteName: UUID().uuidString)!,
                                storage: JournalStorage(url: directory.appendingPathComponent("journal.json")))
        defer { _ = store.flush(); try? FileManager.default.removeItem(at: directory) }
        let now = Date()
        store.addAccountBalanceSamples(now: now)
        let primary = try #require(store.primaryAccount)
        let deposit = try #require(store.activeAccounts.first { $0.currency == .eur })
        let archive = try #require(store.accounts.first { $0.isArchived })
        let month = ExpensePeriod.month.interval(containing: now)
        func notes(_ id: UUID, _ interval: DateInterval? = nil, category: String? = nil, search: OperationSearch = OperationSearch("")) -> Set<String> {
            Set(store.history(in: interval, categoryID: category, accountID: id, matching: search).map(\.note))
        }
        #expect(notes(primary.id) == ["Покупка с карты", "Перевод на вклад"])
        #expect(notes(deposit.id) == ["Расход с вклада", "Перевод на вклад"])
        #expect(notes(deposit.id, month) == ["Перевод на вклад"])
        #expect(notes(deposit.id, search: OperationSearch("10")) == ["Перевод на вклад"])
        #expect(notes(deposit.id, category: Category.home.rawValue, search: OperationSearch("вклада")) == ["Расход с вклада"])
        #expect(notes(archive.id).isEmpty)

        let summary = AccountBalanceSummary(accounts: store.activeAccounts, amounts: store.accountBalances().amounts,
                                            currency: store.currency, now: now, rates: store.exchangeRates)
        #expect(summary.cents == 126_500)
    }

    private func account(_ currency: Currency) -> FinanceAccount {
        FinanceAccount(id: UUID(), name: currency.rawValue, kind: .card, currency: currency, openingCents: 0)
    }
}
