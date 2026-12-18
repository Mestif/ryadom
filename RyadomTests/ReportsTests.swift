import Foundation
import Testing
@testable import Ryadom

/// п.7 «Отчёты»: a year by month and one month against the month before, counted like the finance card.
@Suite("Отчёты")
struct ReportsTests {
    private let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)

    private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        ExpensePeriod.month.calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
    }

    private func expense(_ cents: Int64, _ category: Ryadom.Category, _ date: Date, currency: Currency? = nil) -> LedgerEntry {
        LedgerEntry(cents: cents, categoryID: category.rawValue, date: date, currency: currency)
    }

    private func store(_ entries: [LedgerEntry], income: Bool = false) -> FamilyStore {
        let store = FamilyStore(defaults: UserDefaults(suiteName: folder.lastPathComponent)!,
                                storage: JournalStorage(url: folder.appendingPathComponent("journal.json"), delay: 0))
        store.update { $0.entries = entries }
        if income { store.setIncludesIncome(true) }
        return store
    }

    @Test func monthsCountSpendingButNeverTransfers() {
        let entries = [
            expense(10_000, .groceries, date(2027, 3, 4)),
            expense(2_500, .transport, date(2027, 3, 20)),
            expense(7_000, .home, date(2027, 4, 2)),
            LedgerEntry(cents: 90_000, kind: .transfer, categoryID: Ryadom.Category.other.rawValue, date: date(2027, 3, 5)),
            LedgerEntry(cents: 150_000, kind: .income, categoryID: IncomeCategory.salary.rawValue, date: date(2027, 3, 1))
        ]
        let report = store(entries).yearReport(2027, now: date(2027, 6, 15))
        #expect(report.months.count == 12)
        #expect(report.months[2].spent == 12_500)
        #expect(report.months[3].spent == 7_000)
        #expect(report.months[2].received == 0, "Income counts only with «Учитывать доходы»")
        #expect(report.spent == 19_500)

        let withIncome = store(entries, income: true).yearReport(2027, now: date(2027, 6, 15))
        #expect(withIncome.months[2].received == 150_000)
        #expect(withIncome.received == 150_000)
        #expect(withIncome.spent == 19_500, "A transfer is never spending")
    }

    @Test func otherCurrenciesUseTheRateOfTheirDay() {
        let day = date(2027, 5, 10)
        let journal = store([expense(1_000, .groceries, day, currency: .eur), expense(500, .transport, date(2027, 5, 11), currency: .usd)])
        journal.update { $0.exchangeRates = [ExchangeRateTable.dayKey(for: day): ExchangeRateTable(day: ExchangeRateTable.dayKey(for: day), quotes: ["EUR": 1, "BYN": 3.5])] }
        let may = journal.yearReport(2027, now: date(2027, 6, 1)).months[4]
        #expect(may.spent == 3_500)
        #expect(may.pending.count == 1, "The dollar expense waits for its rate and is not counted yet")
    }

    @Test func averageStartsAtTheFirstMonthAndStopsAtThisOne() {
        let journal = store([
            expense(30_000, .home, date(2027, 3, 3)),
            expense(10_000, .groceries, date(2027, 4, 3)),
            expense(20_000, .groceries, date(2027, 6, 3))
        ])
        let report = journal.yearReport(2027, now: date(2027, 6, 15))
        #expect(report.countedMonths == 4, "March to June")
        #expect(report.averageSpent == 15_000)
        #expect(report.priciestMonth?.month == ExpensePeriod.month.interval(containing: date(2027, 3, 1)).start)
        #expect(journal.reportYears(now: date(2027, 6, 15)) == 2027...2027)
        #expect(journal.yearReport(2026, now: date(2027, 6, 15)).isEmpty)
    }

    /// The month list compares a month with the same month a year earlier, only where both have spending.
    @Test func monthAgainstTheSameMonthLastYear() {
        let journal = store([
            expense(10_000, .groceries, date(2026, 3, 4)),
            expense(12_500, .groceries, date(2027, 3, 4)),
            expense(8_000, .home, date(2027, 4, 2)),
        ])
        let now = date(2027, 6, 15)
        let thisYear = journal.yearReport(2027, now: now), lastYear = journal.yearReport(2026, now: now)
        #expect(thisYear.change(of: thisYear.months[2], against: lastYear) == 0.25)
        #expect(thisYear.change(of: thisYear.months[3], against: lastYear) == nil, "April had nothing last year")
        #expect(thisYear.change(of: thisYear.months[2], against: nil) == nil)
        #expect(thisYear.priciestMonth?.month == thisYear.months[2].month)
    }

    @Test func monthAgainstTheMonthBefore() {
        let journal = store([
            expense(12_000, .groceries, date(2027, 6, 2)),
            expense(4_500, .transport, date(2027, 6, 3)),
            expense(3_000, .health, date(2027, 6, 4)),
            expense(10_000, .groceries, date(2027, 5, 2)),
            expense(6_000, .transport, date(2027, 5, 3)),
            expense(8_000, .home, date(2027, 5, 4))
        ])
        let comparison = journal.monthComparison(date(2027, 6, 10))
        #expect(comparison.current.spent == 19_500)
        #expect(comparison.previous.spent == 24_000)
        #expect(comparison.categories.map(\.categoryID) == ["groceries", "transport", "health", "home"])
        let groceries = comparison.categories[0]
        #expect(groceries.difference == 2_000)
        #expect(groceries.change == 0.2)
        #expect(comparison.categories[1].change == -0.25)
        #expect(comparison.categories[2].change == nil, "Nothing to compare a new category with")
        #expect(comparison.categories[3].difference == -8_000)
        #expect(comparison.categories[3].change == -1)
    }

    @Test func januaryIsComparedWithDecember() {
        let journal = store([expense(1_000, .groceries, date(2027, 1, 5)), expense(4_000, .groceries, date(2026, 12, 20))])
        let comparison = journal.monthComparison(date(2027, 1, 10))
        #expect(comparison.previous.spent == 4_000)
        #expect(comparison.categories.first?.difference == -3_000)
        #expect(journal.reportYears(now: date(2027, 1, 10)) == 2026...2027)
        #expect(journal.reportMonths(now: date(2027, 1, 10)).lowerBound == ExpensePeriod.month.interval(containing: date(2026, 12, 1)).start)
    }

    @Test func uiSamplesMatchTheirDescription() {
        let now = Date.now
        let journal = store(ReportSamples.entries(now: now))
        let comparison = journal.monthComparison(now)
        #expect(comparison.current.spent == 19_500)
        #expect(comparison.previous.spent == 24_000)
        #expect(journal.yearReport(ExpensePeriod.month.calendar.component(.year, from: now), now: now).months.contains { $0.spent > 0 })
    }
}
