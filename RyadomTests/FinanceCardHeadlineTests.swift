import Foundation
import Testing
@testable import Ryadom

/// «Главное число карточки»: which number goes first for each choice, and the widget follows it.
struct FinanceCardHeadlineTests {
    @Test func automaticKeepsTheCardAsItWas() {
        let auto = FinanceCardHeadline.automatic
        #expect(auto.shown(budget: 500, includesIncome: false) == .remaining(budget: 500))
        #expect(auto.shown(budget: 500, includesIncome: true) == .remaining(budget: 500))
        #expect(auto.shown(budget: nil, includesIncome: true) == .balance)
        #expect(auto.shown(budget: nil, includesIncome: false) == .spent)
        for layout in [FinanceCardLayout.donut, .ranking, .daily] {
            #expect(auto.shown(budget: 500, includesIncome: true, layout: layout) == .spent)
            #expect(auto.shown(budget: nil, includesIncome: true, layout: layout) == .balance)
        }
    }

    @Test func explicitChoicesWinOnEveryLayout() {
        for layout in FinanceCardLayout.allCases {
            #expect(FinanceCardHeadline.remaining.shown(budget: 500, includesIncome: true, layout: layout) == .remaining(budget: 500))
            #expect(FinanceCardHeadline.spent.shown(budget: 500, includesIncome: true, layout: layout) == .spent)
            #expect(FinanceCardHeadline.balance.shown(budget: 500, includesIncome: true, layout: layout) == .balance)
        }
        // Without a budget (a week, a day, a month with none) «Осталось» acts as «Авто».
        #expect(FinanceCardHeadline.remaining.shown(budget: nil, includesIncome: true) == .balance)
        #expect(FinanceCardHeadline.remaining.shown(budget: nil, includesIncome: false) == .spent)
    }

    @Test func balanceNeedsIncome() {
        #expect(FinanceCardHeadline.choices(includesIncome: false) == [.automatic, .remaining, .spent])
        #expect(FinanceCardHeadline.income.effective(includesIncome: false) == .automatic)
        #expect(FinanceCardHeadline.income.shown(budget: 500, includesIncome: true, layout: .donut) == .income)
        #expect(FinanceCardHeadline.choices(includesIncome: true) == FinanceCardHeadline.allCases)
        #expect(FinanceCardHeadline.balance.effective(includesIncome: false) == .automatic)
        #expect(FinanceCardHeadline.balance.effective(includesIncome: true) == .balance)
        #expect(FinanceCardHeadline.balance.shown(budget: 500, includesIncome: false) == .remaining(budget: 500))
        #expect(FinanceCardHeadline.balance.shown(budget: nil, includesIncome: false) == .spent)
    }

    @Test func widgetFollowsTheChoice() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let suite = directory.lastPathComponent
        let defaults = UserDefaults(suiteName: suite)!
        defer {
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: directory)
        }
        let store = FamilyStore(defaults: defaults, storage: JournalStorage(url: directory.appendingPathComponent("journal.json")))
        let calendar = Calendar(identifier: .gregorian)
        let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 12, hour: 12))!
        let nextMonth = calendar.date(from: DateComponents(year: 2027, month: 1, day: 5, hour: 12))!
        func summary(_ headline: FinanceCardHeadline, at date: Date? = nil) -> BudgetWidgetSnapshot.Month {
            store.budgetWidgetSnapshot(appearance: .standard, headline: headline, now: now).month(at: date ?? now)
        }

        store.save(LedgerEntry(cents: 2_500, categoryID: "groceries", date: now))
        #expect(summary(.automatic) == .init(title: .setBudget))
        #expect(summary(.remaining) == .init(title: .setBudget))
        #expect(summary(.balance) == .init(title: .setBudget))
        #expect(summary(.spent) == .init(title: .spent, cents: 2_500))
        #expect(summary(.spent, at: nextMonth) == .init(title: .spent, cents: 0))
        #expect(summary(.automatic, at: nextMonth) == .init(title: .setBudget))

        store.setBudget(10_000, for: now)
        #expect(summary(.automatic) == .init(title: .remaining, cents: 7_500, progress: 0.25))
        #expect(summary(.spent) == .init(title: .spent, cents: 2_500, progress: 0.25))

        store.setIncludesIncome(true)
        store.save(LedgerEntry(cents: 8_000, kind: .income, categoryID: IncomeCategory.salary.rawValue, date: now))
        #expect(summary(.balance) == .init(title: .balance, cents: 5_500))
        #expect(summary(.remaining) == .init(title: .remaining, cents: 7_500, progress: 0.25))
        #expect(summary(.income) == .init(title: .income, cents: 8_000))

        store.save(LedgerEntry(cents: 100, categoryID: "home", date: now, currency: .eur))
        #expect(summary(.spent) == .init(title: .spent))
    }
}
