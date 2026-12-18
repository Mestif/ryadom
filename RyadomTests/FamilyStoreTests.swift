import Foundation
import Testing
@testable import Ryadom

@Suite("Хранение и расчёты")
struct FamilyStoreTests {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    let suite = "ryadom-tests-\(UUID().uuidString)"
    var defaults: UserDefaults { UserDefaults(suiteName: suite)! }
    var storage: JournalStorage { JournalStorage(url: directory.appendingPathComponent("journal.json"), delay: 0) }

    @Test func dashboardListsFollowAdditionsAndChecksRatherThanTheActiveList() throws {
        let store = FamilyStore(defaults: defaults, storage: storage)
        let groceries = store.addList("Продукты")
        let supplies = store.addList("Покупки")
        store.addItems(["Молоко", "Хлеб"], to: groceries)
        store.addItems(["Батарейки", "Чай"], to: supplies)
        store.chooseActiveList(groceries)
        #expect(store.dashboardPendingShoppingLists.map(\.id) == [supplies, groceries])

        let milk = try #require(store.list(groceries)?.items.first)
        store.renameItem(milk.id, in: groceries, to: "Молоко 2.5%")
        #expect(store.dashboardPendingShoppingLists.first?.id == supplies)
        store.toggleItem(milk.id, in: groceries)
        #expect(store.dashboardPendingShoppingLists.map(\.id) == [groceries, supplies])
        store.deleteItem(milk.id, from: groceries)
        #expect(store.dashboardPendingShoppingLists.first?.id == groceries)

        let bread = try #require(store.list(groceries)?.items.first)
        store.toggleItem(bread.id, in: groceries)
        #expect(store.dashboardPendingShoppingLists.map(\.id) == [supplies])
    }

    @Test func pastedShoppingNamesKeepDecimalQuantities() {
        let input = " \nМолоко 1,5 л\r\nХлеб x2, Масло 500 г,, Сыр ×2 "
        let names = ShoppingQuickEntry.names(in: input)
        #expect(names == ["Молоко 1,5 л", "Хлеб x2", "Масло 500 г", "Сыр ×2"])
        #expect(names.map { ShoppingQuantity.split($0).quantity } == ["1,5 л", "x2", "500 г", "×2"])
        #expect(ShoppingQuickEntry.names(in: " , \n,").isEmpty)
    }

    @Test func quickEntrySkipsPendingDuplicatesAndReopensCheckedOnes() throws {
        let store = FamilyStore(defaults: defaults, storage: storage)
        let list = store.addList("Покупки")
        store.addItems(["Молоко 1 л", "Хлеб ×2"], to: list)
        let original = try #require(store.list(list)?.items)
        store.toggleItem(original[1].id, in: list)
        #expect(store.addItems([" молоко 2 л ", " ХЛЕБ ", "Сыр", " сыр "], to: list))
        let saved = try #require(store.list(list)?.items)
        #expect(saved.map(\.name) == ["Молоко", "Хлеб", "Сыр"])
        #expect(saved.prefix(2).map(\.id) == original.map(\.id))
        #expect(saved.map(\.quantity) == ["1 л", "×2", nil])
        #expect(saved.allSatisfy { !$0.isChecked && $0.checkedAt == nil })
        #expect(store.list(list)?.purchaseFrequency?["молоко"]?.total == 1)
        #expect(store.list(list)?.purchaseFrequency?["хлеб"]?.total == 2)
    }

    @Test func familyShoppingFrequencyMergesIndependentAdditionsAndSurvivesDeletion() throws {
        let first = FamilyStore(defaults: defaults, storage: storage)
        let id = first.addList("Покупки")
        first.addItem("Рис бурый", to: id)
        let shared = first.data
        let second = FamilyStore(defaults: UserDefaults(suiteName: suite + "-second")!,
                                 storage: JournalStorage(url: directory.appendingPathComponent("second.json"), delay: 0))
        second.update { $0 = shared }
        for store in [first, second] {
            let original = try #require(store.list(id)?.items.first)
            store.toggleItem(original.id, in: id)
            store.addItem("Рис бурый", to: id)
            store.deleteItem(original.id, from: id)
        }
        first.addItem("Сахар бурый", to: id)
        let sugar = try #require(first.list(id)?.items.first)
        first.deleteItem(sugar.id, from: id)
        let merged = JournalMerge.combine(local: first.data, remote: second.data)
        let list = try #require(merged.lists.first)
        #expect(list.items.isEmpty)
        #expect(list.purchaseFrequency?["рис бурый"]?.total == 3)
        #expect(list.suggestions(for: "БУР") == ["Рис бурый", "Сахар бурый"])
        #expect(list.suggestions(for: "ур").isEmpty)
        #expect(JournalMerge.combine(local: merged, remote: first.data).lists.first?.purchaseFrequency == list.purchaseFrequency)
        let data = try JSONEncoder().encode(merged)
        #expect(try JSONDecoder().decode(FamilyData.self, from: data).lists.first?.purchaseFrequency == list.purchaseFrequency)
    }

    @Test func shoppingQuantityIsOnlyReadAtTheEndOfANamedItem() {
        for suffix in ["×2", "x2", "2 шт", "2 шт.", "1 кг", "500 г", "2 л", "1,5 л", "0.5 kg"] {
            let parts = ShoppingQuantity.split("  Молоко  \(suffix) ")
            #expect(parts.name == "Молоко")
            #expect(parts.quantity == suffix)
        }
        for text in ["Молоко", "Молоко 2.5%", "Молоко 2 л без лактозы", "Сыр 2", "2 шт", "Twix2"] {
            let parts = ShoppingQuantity.split(text)
            #expect(parts.name == text)
            #expect(parts.quantity == nil)
        }
    }

    @Test func shoppingQuantityFollowsEditsAndCanBeDisabled() throws {
        let store = FamilyStore(defaults: defaults, storage: storage)
        let list = store.addList("Покупки")
        store.addItem("Сыр 500 г", to: list)
        let item = try #require(store.list(list)?.items.first)
        #expect(item.name == "Сыр")
        #expect(item.quantity == "500 г")
        store.renameItem(item.id, in: list, to: "Сыр 1 кг")
        #expect(store.list(list)?.items.first?.quantity == "1 кг")
        store.renameItem(item.id, in: list, to: "Сыр")
        #expect(store.list(list)?.items.first?.quantity == nil)
        store.renameItem(item.id, in: list, to: "Сыр ×2", recognizeQuantity: false)
        store.addItem("Вода 2 л", to: list, recognizeQuantity: false)
        #expect(store.list(list)?.items.map(\.name) == ["Сыр ×2", "Вода 2 л"])
        #expect(store.list(list)?.items.allSatisfy { $0.quantity == nil } == true)
    }

    @Test func journalIsSavedToFileAndReadBack() {
        let store = FamilyStore(defaults: defaults, storage: storage)
        store.addItem("Сыр", to: store.addList("Продукты"))
        store.flush()

        let reopened = FamilyStore(defaults: defaults, storage: storage)
        #expect(reopened.lists.first?.items.map(\.name) == ["Сыр"])
        #expect(reopened.data == store.data)
    }

    @Test func shoppingItemKeepsItsCreationDateAfterEditingAndChecking() throws {
        let store = FamilyStore(defaults: defaults, storage: storage)
        store.setMyName("Аня")
        let list = store.addList("Покупки")
        store.addItem("Сыр", to: list)
        let item = try #require(store.list(list)?.items.first)
        let created = try #require(item.createdAt)
        #expect(created == item.updatedAt)
        #expect(store.authorName(item.authorID) == "Аня")

        store.renameItem(item.id, in: list, to: "Сыр для пасты")
        store.toggleItem(item.id, in: list)
        #expect(store.flush())
        let reopened = FamilyStore(defaults: defaults, storage: storage)
        #expect(reopened.list(list)?.items.first?.createdAt == created)
        #expect(reopened.list(list)?.items.first?.isChecked == true)
    }

    @Test func journalFromUserDefaultsMovesToFile() throws {
        let legacy = sampleJournal()
        defaults.set(try JSONEncoder().encode(legacy), forKey: "ryadom.family-data.v1")

        let store = FamilyStore(defaults: defaults, storage: storage)
        #expect(store.data == legacy)
        #expect(defaults.object(forKey: "ryadom.family-data.v1") == nil)
        guard case .journal(let saved) = storage.load() else {
            Issue.record("Journal file was not written")
            return
        }
        #expect(saved == legacy)
    }

    @Test func unreadableJournalOpensRecovery() throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: storage.url)

        let store = FamilyStore(defaults: defaults, storage: storage)
        #expect(store.journalNeedsRecovery)
        #expect(store.recoveryData == Data("not json".utf8))
    }

    @Test func expensesInPeriodIncludeStartAndExcludeEnd() {
        let store = FamilyStore(defaults: defaults, storage: storage)
        for (offset, cents) in [(-1.0, 100), (0, 200), (3_600, 300), (86_400, 400)] {
            store.save(LedgerEntry(cents: Int64(cents), categoryID: "other", date: at(offset)))
        }
        let day = DateInterval(start: t0, duration: 86_400)
        #expect(store.expenses(in: day).map(\.cents) == [300, 200])
        #expect(store.expenses.map(\.cents) == [400, 300, 200, 100])
    }

    @Test func localChangesAreDatedAndDeletionsRemembered() {
        let store = FamilyStore(defaults: defaults, storage: storage)
        store.save(LedgerEntry(cents: 100, categoryID: "other"))
        let entry = try! #require(store.expenses.first)
        #expect(entry.updatedAt != nil)

        store.deleteEntry(entry.id)
        #expect(store.data.deletedRecords?[entry.id.uuidString] != nil)
    }

    @Test func walletPaymentRemembersCategoryAndSurvivesConfirmationAndMerge() throws {
        let store = FamilyStore(defaults: defaults, storage: storage)
        store.save(LedgerEntry(cents: 2_500, categoryID: "groceries", note: "Евроопт 052"))
        let edit = QuickJournal.Command.Edit.payment(merchant: "Евроопт", cents: 720, currency: "EUR", date: t0)
        let command = QuickJournal.Command(edit: edit, date: at(1))
        store.applyQuickJournalEdit(command)
        store.applyQuickJournalEdit(command)
        #expect(store.inbox.count == 1)
        let payment = try #require(store.inbox.first)
        #expect(payment.currency == .eur)
        #expect(payment.suggestedCategoryID == "groceries")
        let unconfirmed = store.data

        store.save(LedgerEntry(cents: payment.cents, categoryID: "home", date: payment.date, currency: payment.currency),
                   confirming: payment.id)
        store.applyQuickJournalEdit(command)
        let merged = JournalMerge.combine(local: unconfirmed, remote: store.data)
        #expect(merged.inbox.isEmpty)
        #expect(merged.entries.count == 2)
        #expect(merged.entries.contains { $0.categoryID == "home" && $0.displayCurrency == .eur })
    }

    @Test func widgetCheckKeepsOtherEditsAndDoesNotUndoLaterUncheck() throws {
        let store = FamilyStore(defaults: defaults, storage: storage)
        let list = store.addList("Покупки")
        store.addItem("Сыр", to: list)
        let item = try #require(store.list(list)?.items.first)
        store.setMyName("Аня")
        let command = QuickJournal.Command(edit: .check(list: list, item: item.id), date: .now)
        store.addItem("Хлеб", to: list)
        store.applyQuickJournalEdit(command)
        #expect(store.list(list)?.items.map(\.isChecked) == [true, false])
        #expect(store.list(list)?.items.first?.checkedAt == command.date)
        #expect(store.list(list)?.items.first?.checkedByID == store.myMember?.id)
        #expect(store.list(list)?.items.first?.updatedAt == command.date)
        store.toggleItem(item.id, in: list)
        store.applyQuickJournalEdit(command)
        #expect(store.list(list)?.items.map(\.isChecked) == [false, false])
        #expect(store.list(list)?.items.first?.checkedAt == nil)
        #expect(store.list(list)?.items.first?.checkedByID == nil)
    }

    @Test func completionUsesTheCurrentMemberAndSurvivesSavingAndReopening() throws {
        let store = FamilyStore(defaults: defaults, storage: storage)
        let event = FamilyEvent(title: "Врач", date: at(86_400), person: "Вся семья")
        store.save(event)
        let list = store.addList("Покупки")
        store.addItem("Сыр", to: list)
        let item = try #require(store.list(list)?.items.first)

        store.setMyName("Аня")
        let member = try #require(store.myMember)
        store.completeEvent(event.id)
        store.toggleItem(item.id, in: list)
        store.update { $0.lists[0].items[0].quantity = "2 шт." }

        let completed = try #require(store.events.first)
        #expect(completed.completedAt != nil)
        #expect(completed.completedByID == member.id)
        #expect(store.memberLabel(member.id) == "Аня")
        var staleDraft = event
        staleDraft.title = "Запись к врачу"
        store.save(staleDraft)
        #expect(store.events.first?.title == "Запись к врачу")
        #expect(store.events.first?.completedAt == completed.completedAt)
        #expect(store.events.first?.completedByID == member.id)
        #expect(store.flush())
        let reopened = FamilyStore(defaults: defaults, storage: storage)
        #expect(reopened.data == store.data)

        reopened.resetCheckedItems(in: list)
        let unchecked = try #require(reopened.list(list)?.items.first)
        #expect(!unchecked.isChecked)
        #expect(unchecked.checkedAt == nil)
        #expect(unchecked.checkedByID == nil)
        #expect(unchecked.quantity == "2 шт.")
    }

    @Test func entryRatesGoToTheSharedTable() {
        let store = FamilyStore(defaults: defaults, storage: storage)
        let table = ExchangeRateTable(day: "2026-12-01", quotes: ["USD": 2, "BYN": 3])
        store.save(LedgerEntry(cents: 1_000, categoryID: "other", currency: .usd, rateDay: "2026-12-01", exchangeRates: table))

        let saved = try! #require(store.expenses.first)
        #expect(saved.exchangeRates == nil)
        #expect(store.exchangeRates(for: "2026-12-01") == table)
        #expect(store.amountInPrimaryCurrency(for: saved) == 1_500)
    }
}

@Suite("Деньги и курсы")
struct MoneyTests {
    @Test(arguments: [
        ("12,5", 1_250 as Int64?), ("12.34", 1_234), (" 7 ", 700), ("1234567", 123_456_700),
        ("0", nil), ("12.345", nil), ("12345678", nil), ("-5", nil), ("abc", nil), ("", nil)
    ])
    func parsesAmounts(text: String, cents: Int64?) {
        #expect(parseMoney(text) == cents)
    }

    @Test func convertsThroughEuro() {
        let table = ExchangeRateTable(day: "2026-12-01", quotes: ["USD": 1.0907, "BYN": 3.2867])
        #expect(table.convert(10_000, from: .usd, to: .byn) == 30_134)
        #expect(table.convert(10_000, from: .eur, to: .eur) == 10_000)
        #expect(table.convert(100, from: .usd, to: .pln) == nil)
    }

    @Test func nationalBankRatesBecomeUnitsPerEuro() {
        let quotes = ExchangeRateService.nationalBankTable([
            ("EUR", 1, 3.2867), ("USD", 1, 3.0149), ("RUB", 100, 3.6636), ("XDR", 1, 4)
        ])
        let byn = NSDecimalNumber(decimal: quotes["BYN"]!).doubleValue
        #expect(abs(byn - 3.2867) < 1e-9)
        let usd = NSDecimalNumber(decimal: quotes["USD"]!).doubleValue
        #expect(abs(usd - 3.2867 / 3.0149) < 1e-9)
        let rub = NSDecimalNumber(decimal: quotes["RUB"]!).doubleValue
        #expect(abs(rub - 3.2867 / 0.036636) < 1e-6)
        #expect(quotes["XDR"] == nil)
    }
}

@Suite("Большой журнал")
struct LargeJournalTests {
    /// Matches the imported "Финансы" history: about 8,500 operations.
    static func imported(count: Int = 8_500) -> FamilyData {
        var journal = FamilyData.empty
        journal.entries = (0..<count).map { index in
            LedgerEntry(
                cents: Int64(100 + index), kind: index % 9 == 0 ? .income : .expense, categoryID: "groceries",
                date: t0.addingTimeInterval(-Double(index) * 3_600), note: "Операция \(index)",
                currency: .byn,
                importedDetails: ImportedFinanceDetails(account: "Карта", destinationAccount: nil, destinationCents: nil, destinationCurrency: nil, fields: nil, dateOnly: true)
            )
        }
        journal.lists = [ShoppingList(name: "Продукты", items: [ShoppingItem(name: "Молоко")])]
        return journal
    }

    @Test func migratesAndEditsQuickly() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let defaults = UserDefaults(suiteName: "ryadom-large-\(UUID().uuidString)")!
        let legacy = Self.imported()
        defaults.set(try JSONEncoder().encode(legacy), forKey: "ryadom.family-data.v1")
        let storage = JournalStorage(url: directory.appendingPathComponent("journal.json"), delay: 0)

        let clock = ContinuousClock()
        var store: FamilyStore!
        let opening = clock.measure { store = FamilyStore(defaults: defaults, storage: storage) }
        #expect(store.data.entries.count == 8_500)
        #expect(defaults.object(forKey: "ryadom.family-data.v1") == nil)

        let listID = store.lists[0].id
        let itemID = store.lists[0].items[0].id
        let ticking = clock.measure {
            for _ in 0..<20 { store.toggleItem(itemID, in: listID) }
        }
        let summing = clock.measure {
            for _ in 0..<20 { _ = store.expenses(in: DateInterval(start: t0.addingTimeInterval(-30 * 86_400), end: t0)) }
        }
        print("large journal: open \(opening), 20 ticks \(ticking), 20 period sums \(summing)")
        #expect(opening < .seconds(3))
        #expect(ticking < .seconds(1))
        #expect(summing < .milliseconds(200))
    }

    @Test func searchesLargeJournalQuickly() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID()).json")
        let storage = JournalStorage(url: url)
        defer { try? FileManager.default.removeItem(at: url) }
        #expect(storage.write(Self.imported()))
        let store = FamilyStore(defaults: UserDefaults(suiteName: "history-large-\(UUID())")!, storage: storage)

        let clock = ContinuousClock()
        let initial = clock.measure {
            #expect(store.history(in: nil, categoryID: nil, matching: OperationSearch("операция 8499")).count == 1)
        }
        let repeated = clock.measure {
            for _ in 0..<20 {
                #expect(store.history(in: nil, categoryID: nil, matching: OperationSearch("85,99")).count == 1)
            }
        }
        print("large journal search: first \(initial), 20 repeated \(repeated)")
        #expect(initial < .seconds(1))
        #expect(repeated < .seconds(1))
    }

    @Test func mergesLargeJournalsQuickly() {
        let base = JournalMerge.normalized(Self.imported())
        let mine = edit(base, at: at(10)) { $0.lists[0].items[0].isChecked = true }
        let theirs = edit(base, at: at(20)) { $0.entries.append(LedgerEntry(cents: 1, categoryID: "other")) }

        let clock = ContinuousClock()
        var merged = FamilyData.empty
        let merging = clock.measure { merged = JournalMerge.combine(local: mine, remote: theirs) }
        print("large journal: merge \(merging)")
        #expect(merged.entries.count == 8_501)
        #expect(merged.lists[0].items[0].isChecked)
        #expect(merging < .seconds(1))
    }
}

@Suite("Редактирование категорий")
struct CategoryEditingTests {
    let store = FamilyStore(
        defaults: UserDefaults(suiteName: "ryadom-categories-\(UUID().uuidString)")!,
        storage: JournalStorage(url: FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).json"), delay: 0)
    )

    @Test func renamesCustomCategoryAndChangesIcon() throws {
        let id = try #require(store.addCategory(name: "Кофе", icon: "tag"))
        store.save(LedgerEntry(cents: 500, categoryID: id))

        #expect(store.updateCategory(id, name: "Кофейни", icon: "cup.and.saucer"))
        let category = store.category(for: id)
        #expect(category.title == "Кофейни")
        #expect(category.icon == "cup.and.saucer")
        #expect(store.categories.filter { $0.id == id }.count == 1)
        #expect(store.expenses.first.map { store.category(for: $0.categoryID).title } == "Кофейни")
        #expect(store.entryCountsByCategory[id] == 1)
    }

    @Test func builtInCategoryKeepsItsPlaceAndLocalizedTitle() {
        let groceries = Category.groceries.rawValue
        #expect(store.updateCategory(groceries, name: Category.groceries.title, icon: "cart"))
        #expect(store.category(for: groceries).icon == "cart")
        #expect(store.category(for: groceries).name.isEmpty, "Unchanged title stays localized")
        #expect(store.categories.first?.id == groceries)
        #expect(store.categories.count == Category.allCases.count)

        #expect(store.updateCategory(groceries, name: "Еда", icon: "cart"))
        #expect(store.category(for: groceries).title == "Еда")
        #expect(store.categories.count == Category.allCases.count)
    }

    @Test func rejectsEmptyAndDuplicateNames() throws {
        let id = try #require(store.addCategory(name: "Кафе", icon: "tag"))
        #expect(!store.updateCategory(id, name: "  ", icon: "tag"))
        #expect(!store.updateCategory(id, name: Category.health.title, icon: "tag"))
        #expect(store.updateCategory(id, name: "кафе", icon: "fork.knife"), "Its own name in another case is fine")
    }

    @Test func iconChangeFromAnotherPhoneArrives() {
        let base = edit(.empty, at: t0) {
            $0.customCategories = [ExpenseCategory(name: "Спорт", icon: "tag", style: .health)]
        }
        let id = base.customCategories![0].id
        let mine = edit(base, at: at(10)) { $0.customCategories![0].icon = "figure.run" }
        let theirs = edit(base, at: at(5)) {
            $0.entries = [LedgerEntry(cents: 100, categoryID: id, date: t0)]
        }

        let merged = JournalMerge.combine(local: theirs, remote: mine)
        #expect(merged.customCategories?.first?.icon == "figure.run")
        #expect(merged.entries.count == 1)
    }

    @Test func colourCanBeChosenAndChanged() throws {
        let suggested = store.nextCategoryStyle
        let automatic = try #require(store.addCategory(name: "Кино", icon: "film"))
        #expect(store.category(for: automatic).style == suggested, "Without a choice the tones go round in turn")

        let chosen = try #require(store.addCategory(name: "Цветы", icon: "leaf", style: .family))
        #expect(store.category(for: chosen).style == .family)

        #expect(store.updateCategory(chosen, name: "Цветы", icon: "leaf", style: .health))
        #expect(store.category(for: chosen).style == .health)
        #expect(store.category(for: chosen).updatedAt != nil, "The change is dated so it syncs")

        #expect(store.updateCategory(Category.groceries.rawValue, name: Category.groceries.title, icon: "cart", style: .home))
        #expect(store.category(for: Category.groceries.rawValue).style == .home, "Built-in categories can change colour too")

        #expect(store.updateCategory(chosen, name: "Букеты", icon: "leaf"))
        #expect(store.category(for: chosen).style == .health, "Editing without a colour keeps the current one")
    }

    @Test func colourChangeFromAnotherPhoneArrives() {
        let base = edit(.empty, at: t0) {
            $0.customCategories = [ExpenseCategory(name: "Спорт", icon: "dumbbell", style: .health)]
        }
        let mine = edit(base, at: at(10)) { $0.customCategories![0].style = .transport }
        let theirs = edit(base, at: at(5)) { $0.customCategories![0].style = .home }

        #expect(JournalMerge.combine(local: theirs, remote: mine).customCategories?.first?.style == .transport)
        #expect(JournalMerge.combine(local: mine, remote: theirs).customCategories?.first?.style == .transport)
    }
}
