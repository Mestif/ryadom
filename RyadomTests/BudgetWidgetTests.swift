import Foundation
import Testing
@testable import Ryadom

struct BudgetWidgetTests {
    private let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)

    private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        Calendar(identifier: .gregorian).date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
    }

    @Test func snapshotCarriesBudgetAndFutureMonthsWithoutAnAppLaunch() throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let suite = directory.lastPathComponent
        let defaults = UserDefaults(suiteName: suite)!
        defer {
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: directory)
        }
        let store = FamilyStore(defaults: defaults, storage: JournalStorage(url: directory.appendingPathComponent("journal.json")))
        let now = date(2026, 12, 31)
        let january = date(2027, 1, 1)
        let february = date(2027, 2, 1)
        store.setIncludesIncome(true)
        store.setBudget(10_000, for: now)
        store.setBudget(2_000, for: february)
        store.save(LedgerEntry(cents: 2_500, categoryID: "groceries", date: now))
        store.save(LedgerEntry(cents: 8_000, kind: .income, categoryID: IncomeCategory.salary.rawValue, date: now))
        store.save(LedgerEntry(cents: 1_000, kind: .transfer, categoryID: "other", date: now))
        store.save(LedgerEntry(cents: 900, kind: .income, categoryID: IncomeCategory.salary.rawValue, date: january))
        store.save(LedgerEntry(cents: 1_000, categoryID: "groceries", date: january))

        let snapshot = store.budgetWidgetSnapshot(appearance: .standard, now: now)
        #expect(try BudgetWidgetSnapshot.publish(snapshot, to: directory))
        #expect(try !BudgetWidgetSnapshot.publish(snapshot, to: directory))
        let saved = try #require(BudgetWidgetSnapshot.read(from: directory))
        #expect(saved == snapshot)
        #expect(saved.month(at: now) == .init(title: .remaining, cents: 7_500, progress: 0.25))
        #expect(saved.month(at: january) == .init(title: .balance, cents: -100))
        #expect(saved.month(at: february) == .init(title: .remaining, cents: 2_000, progress: 0))
        #expect(saved.month(at: date(2027, 3, 10)) == .init(title: .balance, cents: 0))
        #expect(saved.month(at: now).hidingAmounts() == .init(title: .remaining))
        #expect(try BudgetWidgetSnapshot.publish(nil, to: directory))
        #expect(BudgetWidgetSnapshot.read(from: directory) == nil)
    }

    @Test func snapshotUsesSetupPromptAndWaitsForRatesWhenNeeded() throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let suite = directory.lastPathComponent
        let defaults = UserDefaults(suiteName: suite)!
        defer {
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: directory)
        }
        let store = FamilyStore(defaults: defaults, storage: JournalStorage(url: directory.appendingPathComponent("journal.json")))
        let now = date(2026, 12, 12)
        func summary() -> BudgetWidgetSnapshot.Month { store.budgetWidgetSnapshot(appearance: .standard, now: now).month(at: now) }

        #expect(summary() == .init(title: .setBudget))
        store.setIncludesIncome(true)
        let income = LedgerEntry(cents: 4_000, kind: .income, categoryID: IncomeCategory.salary.rawValue, date: now, currency: .eur)
        store.save(income)
        #expect(summary() == .init(title: .balance))
        store.setBudget(1_000, for: now)
        #expect(summary() == .init(title: .remaining, cents: 1_000, progress: 0))
        store.save(LedgerEntry(cents: 2_000, categoryID: "home", date: now))
        #expect(summary() == .init(title: .overBudget, cents: -1_000, progress: 1))
        store.save(LedgerEntry(cents: 100, categoryID: "home", date: now, currency: .eur))
        #expect(summary() == .init(title: .remaining))
    }
}
