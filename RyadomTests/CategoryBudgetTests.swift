import Foundation
import Testing
@testable import Ryadom

/// «Бюджет по категориям»: limits per category, what they count, and how they travel between phones.
@Suite("Бюджет по категориям")
struct CategoryBudgetTests {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    let suite = "ryadom-limits-\(UUID().uuidString)"
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    let engine = FolderSync()

    private var month: DateInterval { ExpensePeriod.month.interval(containing: .now) }

    /// A phone with this month's spending: groceries 120,00 and home 50,00, and groceries 500,00 last month.
    private func phone(_ name: String = "a") throws -> FamilyStore {
        let defaults = UserDefaults(suiteName: "\(suite)-\(name)")!
        let start = month.start
        let journal = edit(.empty, at: .now.addingTimeInterval(-60)) { journal in
            journal.entries = [
                LedgerEntry(cents: 8_000, categoryID: "groceries", date: start.addingTimeInterval(3_600)),
                LedgerEntry(cents: 4_000, categoryID: "groceries", date: start.addingTimeInterval(7_200)),
                LedgerEntry(cents: 5_000, categoryID: "home", date: start.addingTimeInterval(3_600)),
                LedgerEntry(cents: 50_000, categoryID: "groceries", date: start.addingTimeInterval(-86_400))
            ]
        }
        defaults.set(try JSONEncoder().encode(journal), forKey: "ryadom.family-data.v1")
        return FamilyStore(defaults: defaults, storage: JournalStorage(url: directory.appendingPathComponent("\(name).json"), delay: 0))
    }

    // MARK: On one phone

    @Test func limitCountsOnlyThisMonthsSpending() throws {
        let store = try phone()
        store.setCategoryLimits(["groceries": 10_000, "home": 10_000])
        #expect(store.monthlyCategoryLimits == ["groceries": 10_000, "home": 10_000])
        #expect(store.spendingByCategory(in: month) == ["groceries": 12_000, "home": 5_000])
        #expect(store.categoriesOverLimit(in: month) == 1)

        let lastMonth = ExpensePeriod.month.interval(containing: month.start.addingTimeInterval(-86_400))
        #expect(store.categoriesOverLimit(in: lastMonth) == 1, "The same limit applies to every month")
        store.setCategoryLimits(["groceries": 60_000])
        #expect(store.categoriesOverLimit(in: lastMonth) == 0)
        #expect(store.categoriesOverLimit(in: month) == 0)
    }

    @Test func removingTheLastLimitLeavesAMarkerAndAnOlderJournal() throws {
        let store = try phone()
        store.setCategoryLimits(["groceries": 10_000])
        let limit = try #require(store.data.categoryLimits?.first)
        #expect(limit.updatedAt != nil)
        #expect(limit.id == "limit-BYN-groceries")

        store.setCategoryLimits(["groceries": nil])
        #expect(store.data.categoryLimits == nil)
        #expect(store.data.deletedRecords?[limit.journalKey] != nil)
        #expect(store.monthlyCategoryLimits.isEmpty)
        #expect(store.categoriesOverLimit(in: month) == 0)
    }

    @Test func eachMainCurrencyKeepsItsOwnLimits() throws {
        let store = try phone()
        store.setCategoryLimits(["groceries": 10_000])
        store.setCurrency(.eur)
        #expect(store.monthlyCategoryLimits.isEmpty, "100 BYN is not 100 EUR")
        store.setCategoryLimits(["groceries": 3_000])
        store.setCurrency(.byn)
        #expect(store.monthlyCategoryLimits == ["groceries": 10_000])
        #expect(store.data.categoryLimits?.count == 2)
    }

    @Test func limitOfACategoryThatIsGoneIsLeftOut() throws {
        let store = try phone()
        store.setCategoryLimits(["groceries": 10_000, "no-such-category": 5_000])
        #expect(store.monthlyCategoryLimits == ["groceries": 10_000])
    }

    @Test func limitsApplyToMonthsOnly() {
        #expect(CategoryBudget.applies(to: ExpensePeriod.month.interval(containing: .now)))
        #expect(!CategoryBudget.applies(to: ExpensePeriod.week.interval(containing: .now)))
        #expect(!CategoryBudget.applies(to: ExpensePeriod.day.interval(containing: .now)))
    }

    // MARK: Between phones

    @Test func limitsOfDifferentCategoriesFromTwoPhonesBothStay() {
        let base = sampleJournal()
        let mine = edit(base, at: at(10)) { $0.categoryLimits = [CategoryLimit(categoryID: "groceries", currency: "BYN", cents: 10_000)] }
        let theirs = edit(base, at: at(20)) { $0.categoryLimits = [CategoryLimit(categoryID: "home", currency: "BYN", cents: 20_000)] }
        for merged in [JournalMerge.combine(local: mine, remote: theirs), JournalMerge.combine(local: theirs, remote: mine)] {
            #expect(Set(merged.categoryLimits?.map(\.categoryID) ?? []) == ["groceries", "home"])
        }
    }

    @Test func laterLimitOfOneCategoryWins() {
        let base = edit(sampleJournal(), at: at(5)) {
            $0.categoryLimits = [CategoryLimit(categoryID: "groceries", currency: "BYN", cents: 10_000)]
        }
        let mine = edit(base, at: at(10)) { $0.categoryLimits?[0].cents = 15_000 }
        let theirs = edit(base, at: at(20)) { $0.categoryLimits?[0].cents = 25_000 }
        for merged in [JournalMerge.combine(local: mine, remote: theirs), JournalMerge.combine(local: theirs, remote: mine)] {
            #expect(merged.categoryLimits?.map(\.cents) == [25_000])
        }
    }

    @Test func removedLimitStaysRemovedUntilSetAgain() {
        let base = edit(sampleJournal(), at: at(5)) {
            $0.categoryLimits = [CategoryLimit(categoryID: "groceries", currency: "BYN", cents: 10_000)]
        }
        let removed = edit(base, at: at(10)) { $0.categoryLimits = nil }
        #expect(JournalMerge.combine(local: base, remote: removed).categoryLimits == nil)
        #expect(JournalMerge.combine(local: removed, remote: base).categoryLimits == nil)

        let setAgain = edit(removed, at: at(20)) {
            $0.categoryLimits = [CategoryLimit(categoryID: "groceries", currency: "BYN", cents: 30_000)]
        }
        #expect(JournalMerge.combine(local: base, remote: setAgain).categoryLimits?.map(\.cents) == [30_000])
        #expect(JournalMerge.combine(local: setAgain, remote: base).categoryLimits?.map(\.cents) == [30_000])
    }

    @Test func limitsTravelThroughTheFamilyFolderAsVersion9() async throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appendingPathComponent("Ryadom-journal.json")
        let store = try phone()
        let created = try await engine.exchange(at: file, connection: FolderConnection(name: "Ryadom", bookmark: Data(), requiresExistingJournal: nil),
                                                local: store.data, localChanged: true, adoptInitialJournal: false)
        let before = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])
        #expect((before["version"] as? Int ?? 0) < 9, "Without limits older versions can still read the journal")

        store.setCategoryLimits(["groceries": 10_000])
        _ = try await engine.exchange(at: file, connection: created.connection, local: store.data, localChanged: true, adoptInitialJournal: false)
        let after = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])
        #expect(after["version"] as? Int == 9)

        let joined = try await engine.exchange(at: file, connection: FolderConnection(name: "Ryadom", bookmark: Data(), requiresExistingJournal: true),
                                               local: .empty, localChanged: false, adoptInitialJournal: true)
        #expect(joined.journal?.categoryLimits == store.data.categoryLimits)
    }

    @Test func journalWithAnImpossibleLimitIsRefused() async throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appendingPathComponent("Ryadom-journal.json")
        let journal = edit(sampleJournal(), at: at(5)) {
            $0.categoryLimits = [CategoryLimit(categoryID: "groceries", currency: "BYN", cents: 0)]
        }
        let data = try JSONSerialization.jsonObject(with: JSONEncoder().encode(journal))
        let outer: [String: Any] = ["version": 9, "id": UUID().uuidString, "data": data]
        try JSONSerialization.data(withJSONObject: outer).write(to: file)

        await #expect(throws: FolderSyncError.invalidFile) {
            try await engine.exchange(at: file, connection: FolderConnection(name: "Ryadom", bookmark: Data(), requiresExistingJournal: true),
                                      local: .empty, localChanged: false, adoptInitialJournal: true)
        }
    }
}
