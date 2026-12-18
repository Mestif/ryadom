import Foundation
import Testing
@testable import Ryadom

struct OperationSearchTests {
    @Test(arguments: [
        "12,40", "12.40", "12.4", "ЁЛОЧКА", "елочка", "дОСтаВКА", "КАФЕ", "рынок"
    ])
    func findsAmountsAndText(_ query: String) {
        let details = ImportedFinanceDetails(account: nil, destinationAccount: nil, destinationCents: nil,
                                             destinationCurrency: nil, fields: ["Продавец": "Рынок", "Комментарий": "Доставка"],
                                             dateOnly: nil)
        let entry = LedgerEntry(cents: 1_240, categoryID: "groceries", note: "Ёлочка", importedDetails: details)
        let category = ExpenseCategory(name: "Кафе", icon: "cup.and.saucer", style: .groceries)
        #expect(OperationSearch(query).matches(.init(entry, category: category)))
    }

    @Test func findsGroupedAndDestinationAmounts() {
        let details = ImportedFinanceDetails(account: nil, destinationAccount: nil, destinationCents: 500,
                                             destinationCurrency: .eur, fields: nil, dateOnly: nil)
        let entry = LedgerEntry(cents: 123_450, kind: .transfer, categoryID: "other", importedDetails: details)
        let indexed = OperationSearch.IndexedEntry(entry, category: ExpenseCategory(.other))
        #expect(OperationSearch("1 234,50").matches(indexed))
        #expect(OperationSearch("5.00").matches(indexed))
        #expect(!OperationSearch("1,234.50.00").matches(indexed))
    }

    @Test func combinesCategoryAndPeriodAndUpdatesAfterCategoryRename() throws {
        let journal = JournalStorage(url: FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID()).json"))
        let store = FamilyStore(defaults: UserDefaults(suiteName: "history-search-\(UUID())")!, storage: journal)
        let category = try #require(store.addCategory(name: "Кафе", icon: "cup.and.saucer"))
        let selected = LedgerEntry(cents: 1_240, categoryID: category, date: at(1))
        let differentAmount = LedgerEntry(cents: 1_241, categoryID: category, date: at(1))
        store.save(selected)
        store.save(differentAmount)
        store.save(LedgerEntry(cents: 1_240, categoryID: category, date: at(2)))
        store.save(LedgerEntry(cents: 1_240, categoryID: "other", date: at(1)))
        let period = DateInterval(start: t0, end: at(2))

        let found = store.history(in: period, categoryID: category, matching: OperationSearch("12.40"))
        #expect(found.map(\.id) == [selected.id])
        #expect(store.updateCategory(category, name: "Кофейня", icon: "cup.and.saucer"))
        #expect(store.history(in: period, categoryID: category, matching: OperationSearch("кафе")).isEmpty)
        let renamed = store.history(in: period, categoryID: category, matching: OperationSearch("кофейн"))
        #expect(Set(renamed.map(\.id)) == [selected.id, differentAmount.id])
    }
}
