import Foundation
import Testing
@testable import Ryadom

/// «Удалить категорию»: the family's own category goes and its operations move to «Другое» on every phone;
/// a built-in one is only hidden; «Другое» stays. Also the «Имя · комментарий» line under an operation.
@MainActor
struct CategoryDeletionTests {
    private let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)

    private func phone(_ name: String) -> FamilyStore {
        let suite = "\(folder.lastPathComponent)-\(name)"
        UserDefaults(suiteName: suite)!.removePersistentDomain(forName: suite)
        return FamilyStore(defaults: UserDefaults(suiteName: suite)!,
                           storage: JournalStorage(url: folder.appendingPathComponent("\(name).json"), delay: 0))
    }

    private func payment(category: String) -> RecurringPayment {
        let calendar = Calendar(identifier: .gregorian)
        let start = PaymentDay(.now.addingTimeInterval(86_400 * 3), in: calendar)
        return RecurringPayment(cents: 999, currency: .byn, categoryID: category, note: "Спортзал", frequency: .monthly,
                                monthlyDay: start.day, start: start, timeZoneID: calendar.timeZone.identifier)
    }

    @Test func ownCategoryGoesAndItsOperationsMoveToOther() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = phone("a")
        let sport = try #require(store.addCategory(name: "Спорт", icon: "figure.run"))
        #expect(store.save(LedgerEntry(cents: 1_500, categoryID: sport, note: "Бассейн")))
        #expect(store.save(LedgerEntry(cents: 700, categoryID: "groceries")))
        #expect(store.saveRecurringPayment(payment(category: sport)))
        store.setCategoryLimits([sport: 5_000])
        #expect(store.operationCount(inCategory: sport) == 1)

        store.deleteCategory(sport)

        #expect(!store.categories.contains { $0.id == sport })
        #expect(store.entries.first { $0.note == "Бассейн" }?.categoryID == Category.other.rawValue)
        #expect(store.entries.contains { $0.categoryID == "groceries" }, "Other categories keep their operations")
        #expect(store.recurringPayments.allSatisfy { $0.categoryID == Category.other.rawValue })
        #expect(store.monthlyCategoryLimits[sport] == nil, "The limit goes with the category")
    }

    @Test func deletionReachesTheOtherPhone() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let xs = phone("xs"), pro = phone("pro")
        let sport = try #require(xs.addCategory(name: "Спорт", icon: "figure.run"))
        #expect(xs.save(LedgerEntry(cents: 1_500, categoryID: sport, note: "Бассейн")))
        await pro.applySyncedData(JournalMerge.combine(local: pro.data, remote: xs.data))
        #expect(pro.categories.contains { $0.id == sport })

        xs.deleteCategory(sport)
        await pro.applySyncedData(JournalMerge.combine(local: pro.data, remote: xs.data))
        #expect(!pro.categories.contains { $0.id == sport }, "The deletion record wins over the copy on the other phone")
        #expect(pro.entries.first { $0.note == "Бассейн" }?.categoryID == Category.other.rawValue)

        // And back the other way: the phone that still had the category does not bring it back.
        await xs.applySyncedData(JournalMerge.combine(local: xs.data, remote: pro.data))
        #expect(!xs.categories.contains { $0.id == sport })
    }

    @Test func builtInCategoryIsOnlyHidden() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = phone("b")
        #expect(store.save(LedgerEntry(cents: 1_200, categoryID: "groceries", note: "Хлеб")))
        store.setCategoryLimits(["groceries": 10_000])

        store.deleteCategory("groceries")

        #expect(store.isExpenseCategoryHidden("groceries"))
        #expect(store.categories.contains { $0.id == "groceries" }, "Still listed, so the eye can bring it back")
        #expect(!store.visibleExpenseCategories.contains { $0.id == "groceries" })
        #expect(store.entries.first { $0.note == "Хлеб" }?.categoryID == "groceries", "Its operations stay")
        #expect(store.monthlyCategoryLimits["groceries"] == nil)
    }

    @Test func otherCannotBeDeleted() {
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = phone("c")
        #expect(!store.canDeleteCategory(Category.other.rawValue))
        store.deleteCategory(Category.other.rawValue)
        #expect(!store.isExpenseCategoryHidden(Category.other.rawValue))
        #expect(store.canDeleteCategory("groceries"))
    }

    @Test func bylineIsNameAndCommentOnOneLine() {
        #expect(EntryByline.text(author: "Аня", note: "Подарок маме") == "Аня · Подарок маме")
        #expect(EntryByline.text(author: "Аня", note: "") == "Аня")
        #expect(EntryByline.text(author: nil, note: "Подарок") == "Подарок")
        #expect(EntryByline.text(author: nil, note: "  ") == nil)
        #expect(EntryByline.text(author: "Аня", note: "Хлеб\nМолоко") == "Аня · Хлеб Молоко", "One line, whatever was typed")
    }
}
