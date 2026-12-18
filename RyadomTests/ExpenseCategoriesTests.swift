import Foundation
import Testing
@testable import Ryadom

@MainActor @Suite("Категории расходов семьи")
struct ExpenseCategoriesTests {
    private let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)

    private func store(_ name: String, starter: Bool = false) -> FamilyStore {
        FamilyStore(defaults: UserDefaults(suiteName: "\(folder.lastPathComponent)-\(name)")!,
                    storage: JournalStorage(url: folder.appendingPathComponent("\(name).json")),
                    enableStarterCategoriesOnFirstLaunch: starter)
    }

    @Test func newFamilyStartsWithTwelveCategoriesAndKeepsThemAfterRelaunch() {
        defer { try? FileManager.default.removeItem(at: folder) }
        let journal = store("new", starter: true)
        let ids = ["groceries", "dining", "transport", "car", "home", "subscriptions", "health", "clothing",
                   "children", "entertainment", "gifts", "other"]
        #expect(journal.visibleExpenseCategories.map(\.id) == ids)
        #expect(journal.categories.allSatisfy { $0.isBuiltIn && $0.displayIcon == $0.icon && !$0.title.isEmpty })
        #expect(journal.category(for: "home").title == StarterExpenseCategory.home.title)
        #expect(journal.category(for: "family").title == Category.family.title)
        #expect(journal.canAdoptFamilyJournal)
        #expect(store("new").visibleExpenseCategories.map(\.id) == ids)
        let empty = store("new-folder")
        empty.prepareNewFamilyCategories()
        #expect(empty.visibleExpenseCategories.map(\.id) == ids)
        #expect(empty.flush())
    }

    @Test func openingExistingJournalAndPreparingItsFolderLeavesBytesUnchanged() throws {
        var old = FamilyData.empty
        old.entries = [LedgerEntry(cents: 500, categoryID: Category.family.rawValue)]
        old.customCategories = [ExpenseCategory(name: "Кафе и рестораны", icon: "fork.knife", style: .home)]
        try checkLegacyJournal(JSONEncoder().encode(old))
    }

    @Test(.enabled(if: ProcessInfo.processInfo.environment["RYADOM_CATEGORY_LEGACY_JOURNAL"] != nil))
    func ownerJournalCopyKeepsAllItsBytes() throws {
        let source = try #require(ProcessInfo.processInfo.environment["RYADOM_CATEGORY_LEGACY_JOURNAL"])
        let bytes = try Data(contentsOf: URL(fileURLWithPath: source))
        let original = try JSONDecoder().decode(FamilyData.self, from: bytes)
        #expect(original.entries.count == 8_490)
        #expect(original.customCategories?.count == 27)
        #expect(original.entries.contains { $0.categoryID == Category.family.rawValue })
        try checkLegacyJournal(bytes)
    }

    private func checkLegacyJournal(_ bytes: Data) throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appendingPathComponent("existing.json")
        let original = try JSONDecoder().decode(FamilyData.self, from: bytes)
        try bytes.write(to: file)
        let journal = store("existing", starter: true)
        journal.prepareNewFamilyCategories()
        #expect(journal.data.expenseCategoryCatalog == nil)
        #expect(journal.data.entries.map(\.categoryID) == original.entries.map(\.categoryID))
        #expect(journal.data.customCategories == original.customCategories)
        let expected = Set(Category.allCases.map(\.rawValue)).union((original.customCategories ?? []).map(\.id))
        #expect(Set(journal.categories.map(\.id)) == expected)
        #expect(journal.flush())
        #expect(try Data(contentsOf: file) == bytes)
    }

    @Test func hidingAndRestoringKeepsEntriesAndMergesWithARename() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let journal = store("visibility", starter: true)
        let expense = LedgerEntry(cents: 1_500, categoryID: "dining")
        #expect(journal.save(expense))
        let old = journal.data
        journal.setExpenseCategoryVisibility(["dining": false], at: Date(timeIntervalSinceReferenceDate: 100))
        let hidden = journal.data
        #expect(!journal.visibleExpenseCategories.contains { $0.id == "dining" })
        #expect(journal.categories.contains { $0.id == "dining" })
        #expect(hidden.entries == old.entries)

        var renamed = old
        renamed.customCategories = [StarterExpenseCategory.dining.category]
        renamed.customCategories?[0].name = "Обеды"
        let combined = JournalMerge.combine(local: hidden, remote: renamed)
        #expect(combined.expenseCategoryVisibility?["dining"]?.hidden == true)
        #expect(combined.customCategories?.first?.title == "Обеды")

        journal.setExpenseCategoryVisibility(["dining": true], at: Date(timeIntervalSinceReferenceDate: 90))
        #expect(journal.visibleExpenseCategories.contains { $0.id == "dining" })
        #expect(JournalMerge.combine(local: hidden, remote: journal.data).expenseCategoryVisibility?["dining"]?.hidden == false)
        #expect(JournalMerge.combine(local: journal.data, remote: hidden).expenseCategoryVisibility?["dining"]?.hidden == false)
        #expect(journal.data.entries == old.entries)
        #expect(journal.flush())
        #expect(!store("visibility").isExpenseCategoryHidden("dining"))
    }

    @Test func joiningAnExistingFolderKeepsItsCatalogue() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let owner = store("owner")
        _ = try #require(owner.addCategory(name: "Кафе и рестораны", icon: "fork.knife"))
        #expect(owner.save(LedgerEntry(cents: 500, categoryID: "family")))
        #expect(owner.flush())
        let file = folder.appendingPathComponent("family.json")
        let link = FolderConnection(name: "Family", bookmark: Data())
        let invitation = FolderConnection(name: "Family", bookmark: Data(), requiresExistingJournal: true)
        let engine = FolderSync()
        _ = try await engine.exchange(at: file, connection: link, local: owner.data, localChanged: true, adoptInitialJournal: false)
        let bytes = try Data(contentsOf: file)

        let joining = store("joining", starter: true)
        joining.setExpenseCategoryVisibility(["groceries": false, "dining": false])
        #expect(joining.canAdoptFamilyJournal)
        let joined = try await engine.exchange(at: file, connection: invitation, local: joining.data,
                                               localChanged: true, adoptInitialJournal: joining.canAdoptFamilyJournal)
        #expect(joined.journal == owner.data)
        #expect(try Data(contentsOf: file) == bytes)

        #expect(joining.save(LedgerEntry(cents: 700, categoryID: "dining")))
        let merged = try #require(try await engine.exchange(at: file, connection: invitation, local: joining.data,
                                                             localChanged: true, adoptInitialJournal: false).journal)
        #expect(merged.expenseCategoryCatalog == nil)
        #expect(merged.expenseCategoryVisibility == nil)
        #expect(Set(merged.entries.map(\.categoryID)) == ["family", "dining"])
        #expect(joining.flush())
        #expect((try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])?["version"] as? Int == 13)
    }

    @Test func newFolderSharesTheCatalogueAndVisibility() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let owner = store("owner", starter: true)
        owner.setExpenseCategoryVisibility(["dining": false])
        #expect(owner.flush())
        let file = folder.appendingPathComponent("family.json")
        let engine = FolderSync()
        let link = FolderConnection(name: "Family", bookmark: Data())
        _ = try await engine.exchange(at: file, connection: link, local: owner.data, localChanged: true, adoptInitialJournal: false)
        let invitation = FolderConnection(name: "Family", bookmark: Data(), requiresExistingJournal: true)
        let entered = try await engine.exchange(at: file, connection: invitation, local: .empty,
                                                 localChanged: false, adoptInitialJournal: true)
        let phone = store("joined")
        await phone.applySyncedData(try #require(entered.journal))
        #expect(phone.categories.count == 12)
        #expect(phone.visibleExpenseCategories.count == 11)
        #expect(phone.isExpenseCategoryHidden("dining"))
        #expect(phone.flush())
    }
}
