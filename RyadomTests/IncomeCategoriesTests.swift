import Foundation
import Testing
@testable import Ryadom

/// The family's own income categories: created, renamed, deleted into «Прочие доходы», built-in ones hidden,
/// shared through the family folder in journal version 14, and left alone by everything that is about expenses.
@MainActor @Suite("Категории доходов семьи")
struct IncomeCategoriesTests {
    private let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)

    private func store(_ name: String) -> FamilyStore {
        let store = FamilyStore(defaults: UserDefaults(suiteName: "\(folder.lastPathComponent)-\(name)")!,
                                storage: JournalStorage(url: folder.appendingPathComponent("\(name).json")))
        store.setIncludesIncome(true)
        return store
    }

    private func version(of file: URL) throws -> Int? {
        (try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])?["version"] as? Int
    }

    @Test func createdRenamedAndKeptApartFromExpenses() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let journal = store("own")
        let id = try #require(journal.addCategory(name: "Аренда квартиры", icon: "house", style: .home, kind: .income))
        #expect(journal.incomeCategories.map(\.id) == IncomeCategory.allCases.map(\.rawValue) + [id])
        #expect(journal.visibleIncomeCategories.last?.title == "Аренда квартиры")
        #expect(!journal.categories.contains { $0.id == id })
        #expect(!journal.visibleExpenseCategories.contains { $0.id == id })
        #expect(journal.isIncomeCategory(id))

        // One name per form: an income «Подарок» already exists, an expense one may too.
        #expect(journal.addCategory(name: "подарок", icon: "gift", kind: .income) == nil)
        #expect(journal.addCategory(name: "Аренда квартиры", icon: "house") != nil)

        #expect(journal.updateCategory(id, name: "Сдача квартиры", icon: "key", style: .health))
        let renamed = journal.category(for: id)
        #expect(renamed.title == "Сдача квартиры" && renamed.icon == "key" && renamed.style == .health && renamed.isIncome)

        // A built-in income category keeps its id and becomes the family's override.
        #expect(journal.updateCategory(IncomeCategory.salary.rawValue, name: "Оклад", icon: "briefcase", style: .transport))
        #expect(journal.incomeCategories.first?.title == "Оклад")
        #expect(!journal.categories.contains { $0.id == IncomeCategory.salary.rawValue })

        let entry = LedgerEntry(cents: 50_000, kind: .income, categoryID: id, date: .now)
        #expect(journal.save(entry))
        #expect(journal.category(for: entry).id == id)
        #expect(journal.flush())
        let reopened = store("own")
        #expect(reopened.category(for: id).title == "Сдача квартиры")
        #expect(reopened.incomeCategories.contains { $0.id == id })
    }

    @Test func deletingMovesIncomeToOtherAndHidesBuiltIns() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let journal = store("delete")
        let id = try #require(journal.addCategory(name: "Кэшбэк", icon: "percent", kind: .income))
        let income = LedgerEntry(cents: 1_200, kind: .income, categoryID: id, date: .now)
        let salary = LedgerEntry(cents: 90_000, kind: .income, categoryID: IncomeCategory.salary.rawValue, date: .now)
        let expense = LedgerEntry(cents: 700, categoryID: "groceries", date: .now)
        for entry in [income, salary, expense] { #expect(journal.save(entry)) }
        #expect(journal.operationCount(inCategory: id) == 1)
        #expect(journal.canDeleteCategory(id))

        journal.deleteCategory(id)
        #expect(!journal.incomeCategories.contains { $0.id == id })
        #expect(journal.entries.first { $0.id == income.id }?.categoryID == IncomeCategory.other.rawValue)
        #expect(journal.entries.first { $0.id == expense.id }?.categoryID == "groceries")
        #expect(!(journal.data.customCategories ?? []).contains { $0.id == id })

        // A built-in one is only hidden: its income stays where it is and it comes back with the eye.
        #expect(journal.canDeleteCategory(IncomeCategory.salary.rawValue))
        journal.deleteCategory(IncomeCategory.salary.rawValue)
        #expect(!journal.visibleIncomeCategories.contains { $0.id == IncomeCategory.salary.rawValue })
        #expect(journal.incomeCategories.contains { $0.id == IncomeCategory.salary.rawValue })
        #expect(journal.entries.first { $0.id == salary.id }?.categoryID == IncomeCategory.salary.rawValue)
        journal.setExpenseCategoryVisibility([IncomeCategory.salary.rawValue: true])
        #expect(journal.visibleIncomeCategories.contains { $0.id == IncomeCategory.salary.rawValue })

        // «Прочие доходы» catches everything, so it stays.
        #expect(!journal.canDeleteCategory(IncomeCategory.other.rawValue))
        journal.deleteCategory(IncomeCategory.other.rawValue)
        #expect(journal.visibleIncomeCategories.contains { $0.id == IncomeCategory.other.rawValue })
    }

    @Test func incomeSummaryUsesTheFamilyCategory() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let journal = store("summary")
        let id = try #require(journal.addCategory(name: "Аренда", icon: "house", style: .family, kind: .income))
        let period = DateInterval(start: .now.addingTimeInterval(-3_600), duration: 7_200)
        #expect(journal.save(LedgerEntry(cents: 40_000, kind: .income, categoryID: id, date: .now)))
        #expect(journal.save(LedgerEntry(cents: 10_000, kind: .income, categoryID: IncomeCategory.gift.rawValue, date: .now)))
        // An old income filed under an expense id still shows as «Прочие доходы».
        #expect(journal.save(LedgerEntry(cents: 5_000, kind: .income, categoryID: "other", date: .now)))
        let groups = journal.incomeSummary(in: period).groups
        #expect(groups.map(\.id) == [id, IncomeCategory.gift.rawValue, IncomeCategory.other.rawValue])
        #expect(groups.first?.category.title == "Аренда")
        #expect(groups.first?.category.style == .family)
    }

    @Test func sharedInVersionFourteenOnlyOnceUsed() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let owner = store("owner")
        #expect(owner.save(LedgerEntry(cents: 500, kind: .income, categoryID: IncomeCategory.gift.rawValue, date: .now)))
        #expect(owner.flush())
        let file = folder.appendingPathComponent("family.json")
        let link = FolderConnection(name: "Family", bookmark: Data())
        let engine = FolderSync()
        _ = try await engine.exchange(at: file, connection: link, local: owner.data, localChanged: true, adoptInitialJournal: false)
        #expect(try version(of: file) ?? 0 < 14, "Nothing new yet: older phones keep reading the folder")

        let id = try #require(owner.addCategory(name: "Аренда", icon: "house", kind: .income))
        _ = try await engine.exchange(at: file, connection: link, local: owner.data, localChanged: true, adoptInitialJournal: false)
        #expect(try version(of: file) == 14)

        let partner = store("partner")
        let merged = try #require(try await engine.exchange(at: file, connection: link, local: partner.data,
                                                             localChanged: true, adoptInitialJournal: false).journal)
        let shared = try #require(merged.customCategories?.first { $0.id == id })
        #expect(shared.kind == .income && shared.title == "Аренда")

        // Hiding a built-in income category also needs version 14.
        var hidden = FamilyData.empty
        hidden.expenseCategoryVisibility = [IncomeCategory.refund.rawValue: ExpenseCategoryVisibility(hidden: true, updatedAt: .now)]
        #expect(hidden.requiresIncomeCategoryJournalVersion)
        var expenseOnly = FamilyData.empty
        expenseOnly.customCategories = [ExpenseCategory(name: "Кафе", icon: "cup.and.saucer", style: .home)]
        #expect(!expenseOnly.requiresIncomeCategoryJournalVersion)
    }

    @Test func expenseCategoriesKeepTheirBytes() throws {
        let expense = ExpenseCategory(name: "Кафе", icon: "cup.and.saucer", style: .home)
        let json = try #require(String(data: JSONEncoder().encode(expense), encoding: .utf8))
        #expect(!json.contains("kind"))
        let income = ExpenseCategory(name: "Аренда", icon: "house", style: .home, kind: .income)
        #expect(try JSONDecoder().decode(ExpenseCategory.self, from: JSONEncoder().encode(income)) == income)
    }
}
