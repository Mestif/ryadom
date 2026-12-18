import Foundation
import Testing
@testable import Ryadom

/// «Общий активный список»: one list for the family, the latest choice wins, and news from others per phone.
@MainActor
struct ActiveListTests {
    private let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)

    private func phone(_ name: String) -> FamilyStore {
        let suite = "\(folder.lastPathComponent)-\(name)"
        UserDefaults(suiteName: suite)!.removePersistentDomain(forName: suite)
        return FamilyStore(defaults: UserDefaults(suiteName: suite)!,
                           storage: JournalStorage(url: folder.appendingPathComponent("\(name).json"), delay: 0))
    }

    @Test func laterChoiceWinsOnBothPhonesWhicheverMergesFirst() {
        let first = UUID(), second = UUID()
        var a = FamilyData.empty
        var b = FamilyData.empty
        a.lists = [ShoppingList(id: first, name: "Магазин 1"), ShoppingList(id: second, name: "Магазин 3")]
        b.lists = a.lists
        a.activeList = ActiveListChoice(id: first, updatedAt: Date(timeIntervalSinceReferenceDate: 100))
        b.activeList = ActiveListChoice(id: second, updatedAt: Date(timeIntervalSinceReferenceDate: 200))
        #expect(JournalMerge.combine(local: a, remote: b).activeList?.id == second)
        #expect(JournalMerge.combine(local: b, remote: a).activeList?.id == second)
        // A phone that never chose keeps the family's choice.
        #expect(JournalMerge.combine(local: .empty, remote: b).activeList == b.activeList)
        // Same moment on both phones: both settle on the same list.
        a.activeList?.updatedAt = Date(timeIntervalSinceReferenceDate: 200)
        #expect(JournalMerge.combine(local: a, remote: b).activeList == JournalMerge.combine(local: b, remote: a).activeList)
    }

    @Test func choosingOnOnePhoneMovesTheOtherAfterTheExchange() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let xs = phone("xs"), pro = phone("pro")
        let first = xs.addList("Магазин 1")
        let third = xs.addList("Магазин 3")
        await pro.applySyncedData(xs.data)
        #expect(pro.activeShoppingList?.id == first)

        pro.chooseActiveList(third)
        #expect(pro.data.activeList?.id == third)
        await xs.applySyncedData(JournalMerge.combine(local: xs.data, remote: pro.data))
        #expect(xs.activeShoppingList?.id == third)
        #expect(xs.dashboardShoppingList?.id == third)

        // Later on the other phone: that choice wins on both.
        try await Task.sleep(for: .milliseconds(20))
        xs.chooseActiveList(first)
        let merged = JournalMerge.combine(local: pro.data, remote: xs.data)
        await pro.applySyncedData(merged)
        #expect(pro.activeShoppingList?.id == first)

        // A deleted active list falls back to another one.
        _ = pro.deleteList(first)
        #expect(pro.activeShoppingList?.id == third)
    }

    @Test func newItemsFromOthersAreCountedUntilTheListIsSeenOnThisPhone() async {
        defer { try? FileManager.default.removeItem(at: folder) }
        let phone = phone("pro")
        phone.setMyName("Я")
        let shop = phone.addList("Продукты")
        let other = phone.addList("Магазин 3")
        phone.addItem("Хлеб", to: other)
        phone.markListSeen(other)
        #expect(phone.newItemCount(in: phone.list(other)!) == 0)

        // The partner adds two items to the other list, one of them already bought.
        let partner = FamilyMember(name: "Партнёр")
        var remote = phone.data
        remote.lists[1].items += [ShoppingItem(name: "Батарейки", authorID: partner.id),
                                  ShoppingItem(name: "Лампочка", authorID: partner.id),
                                  ShoppingItem(name: "Чек", isChecked: true, authorID: partner.id)]
        await phone.applySyncedData(remote)
        phone.chooseActiveList(shop)
        #expect(phone.newItemCount(in: phone.list(other)!) == 2)
        #expect(phone.listsWithNews.map(\.list.id) == [other])
        #expect(phone.listsWithNews.first?.count == 2)

        // My own items never count, and the active list is not reported on «Сегодня».
        phone.addItem("Молоко", to: shop)
        #expect(phone.newItemCount(in: phone.list(shop)!) == 0)
        phone.chooseActiveList(other)
        #expect(phone.listsWithNews.isEmpty)

        phone.markListSeen(other)
        #expect(phone.newItemCount(in: phone.list(other)!) == 0)
    }

    @Test func existingItemsCountAsSeenOnTheFirstLaunch() {
        defer { try? FileManager.default.removeItem(at: folder) }
        let suite = "\(folder.lastPathComponent)-seed"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        let partner = FamilyMember(name: "Партнёр")
        var journal = FamilyData.empty
        journal.lists = [ShoppingList(name: "Магазин 3", items: [ShoppingItem(name: "Батарейки", authorID: partner.id)])]
        let storage = JournalStorage(url: folder.appendingPathComponent("seed.json"), delay: 0)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        #expect(storage.write(journal))
        storage.flush()
        let phone = FamilyStore(defaults: defaults, storage: storage)
        #expect(phone.newItemCount(in: phone.lists[0]) == 0)
    }
}
