import Foundation
import Testing
@testable import Ryadom

/// «Отменить» after a deletion: the record comes back with its ID and content, and family sync
/// neither loses it nor shows it twice, whether the deletion had already reached the other phone or not.
@Suite("Отмена удаления")
struct DeletionUndoTests {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    let suite = "ryadom-undo-\(UUID().uuidString)"
    var defaults: UserDefaults { UserDefaults(suiteName: suite)! }
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    let engine = FolderSync()

    /// A phone with two lists (ticks, both kinds of notes), two events and an entry, all dated a minute ago.
    private func phone() throws -> FamilyStore {
        let earlier = Date.now.addingTimeInterval(-60)
        let journal = edit(.empty, at: earlier) { journal in
            journal.lists = [
                ShoppingList(name: "Продукты", icon: "basket", items: [
                    ShoppingItem(name: "Молоко"), ShoppingItem(name: "Яблоки", isChecked: true), ShoppingItem(name: "Хлеб")
                ], note: "Взять пакет", additionalNotes: [
                    ShoppingNote(text: "Скидки по средам", createdAt: earlier), ShoppingNote(text: "Без сахара", createdAt: earlier)
                ]),
                ShoppingList(name: "Дом", items: [ShoppingItem(name: "Лампочки")])
            ]
            journal.events = [
                FamilyEvent(title: "Врач", date: .now.addingTimeInterval(86_400), person: "Вся семья", reminderMinutes: 60, comment: "Полис"),
                FamilyEvent(title: "Бассейн", date: .now.addingTimeInterval(2 * 86_400), person: "Я")
            ]
            journal.entries = [LedgerEntry(cents: 1250, categoryID: "groceries", date: earlier, note: "Хлеб")]
        }
        defaults.set(try JSONEncoder().encode(journal), forKey: "ryadom.family-data.v1")
        return FamilyStore(defaults: defaults, storage: JournalStorage(url: directory.appendingPathComponent("journal.json"), delay: 0))
    }

    /// What the family sees: the record without its sync dates.
    private func bare(_ list: ShoppingList) -> ShoppingList {
        var list = list
        list.updatedAt = nil
        list.items = list.items.map { var item = $0; item.updatedAt = nil; return item }
        list.additionalNotes = list.additionalNotes?.map { var note = $0; note.updatedAt = nil; return note }
        return list
    }

    private func bare<T: JournalRecord>(_ record: T) -> T {
        var record = record
        record.updatedAt = nil
        return record
    }

    // MARK: On one phone

    @Test func itemComesBackTickedInItsPlace() throws {
        let store = try phone()
        let list = store.lists[0]
        let deletion = try #require(store.deleteItem(list.items[1].id, from: list.id))
        #expect(deletion.title.contains("Яблоки"))
        #expect(store.lists[0].items.map(\.name) == ["Молоко", "Хлеб"])
        #expect(store.data.deletedRecords?[list.items[1].journalKey] != nil)

        #expect(store.restore(deletion))
        #expect(bare(store.lists[0]) == bare(list))
        #expect(store.data.deletedRecords?[list.items[1].journalKey] == nil, "Undone here, so no marker is left behind")
        #expect(!store.restore(deletion), "A second tap adds nothing")
        #expect(store.lists[0].items.count == 3)
    }

    @Test func checkedItemsAreDeletedAndRestoredTogetherAcrossPhones() throws {
        let store = try phone()
        let id = store.lists[0].id
        store.addItem("Чай ×2", to: id)
        let tea = try #require(store.list(id)?.items.last)
        store.toggleItem(tea.id, in: id)
        let before = store.data
        let deletion = try #require(store.deleteCheckedItems(in: id))
        #expect(store.deleteCheckedItems(in: id) == nil)
        let remote = JournalMerge.combine(local: before, remote: store.data)
        #expect(remote.lists[0].items.map(\.name) == ["Молоко", "Хлеб"])
        for item in before.lists[0].items where item.isChecked {
            #expect(remote.deletedRecords?[item.journalKey] != nil)
        }
        #expect(store.restore(deletion))
        #expect(!store.restore(deletion))
        #expect(store.data.deletedRecords == nil)
        #expect(bare(store.lists[0]) == bare(before.lists[0]))
        let synced = JournalMerge.combine(local: remote, remote: store.data)
        #expect(synced.lists.map(bare) == before.lists.map(bare))
    }

    @Test func listComesBackWithItemsNotesAndPlace() throws {
        let store = try phone()
        let list = store.lists[0]
        let deletion = try #require(store.deleteList(list.id))
        #expect(store.lists.map(\.name) == ["Дом"])

        #expect(store.restore(deletion))
        #expect(store.lists.map(\.name) == ["Продукты", "Дом"])
        #expect(bare(store.lists[0]) == bare(list))
        #expect(store.lists[0].notes.map(\.text) == list.notes.map(\.text))
    }

    @Test func notesComeBackInTheirPlace() throws {
        let store = try phone()
        let list = store.lists[0]
        let added = try #require(list.additionalNotes?[1])
        let first = try #require(store.deleteNote(added.id, from: list.id))
        let original = try #require(store.deleteNote(list.id, from: list.id))
        #expect(store.lists[0].notes.map(\.text) == ["Скидки по средам"])
        #expect(first.title == String(localized: "Удалено: заметка"))

        #expect(store.restore(original))
        #expect(store.restore(first))
        #expect(bare(store.lists[0]) == bare(list))
    }

    @Test func eventComesBackWithItsReminder() throws {
        let store = try phone()
        let event = store.events[0]
        let deletion = try #require(store.deleteEvent(event.id))
        #expect(deletion.title.contains("Врач"))

        #expect(store.restore(deletion))
        #expect(store.events.map(\.id) == [event.id, store.events[1].id])
        #expect(bare(store.events[0]) == bare(event))
        #expect(store.events[0].reminderDate == event.reminderDate, "The reminder is scheduled again")
    }

    @Test func entryComesBack() throws {
        let store = try phone()
        let entry = store.entries[0]
        let deletion = try #require(store.deleteEntry(entry.id))
        #expect(store.entries.isEmpty)

        #expect(store.restore(deletion))
        #expect(store.entries.map(bare) == [bare(entry)])
    }

    @Test func itemOfADeletedListHasNowhereToGo() throws {
        let store = try phone()
        let list = store.lists[1]
        let item = try #require(store.deleteItem(list.items[0].id, from: list.id))
        store.deleteList(list.id)
        #expect(!store.restore(item))
        #expect(store.lists.count == 1)
    }

    @Test func bannerShowsTheLatestDeletionOnly() throws {
        let store = try phone()
        let list = store.lists[0]
        let first = try #require(store.deleteItem(list.items[0].id, from: list.id))
        store.offerUndo(first)
        let second = try #require(store.deleteItem(list.items[2].id, from: list.id))
        store.offerUndo(second)
        store.dismissUndo(first.id)
        #expect(store.pendingDeletion == second, "An older timer does not hide a newer banner")
        store.restore(second)
        #expect(store.pendingDeletion == nil)
    }

    // MARK: Between phones

    @Test func undoBeforeSyncLeavesOneCopyOnEveryPhone() throws {
        let store = try phone()
        let otherPhone = store.data
        let list = store.lists[0]
        store.restore(try #require(store.deleteItem(list.items[0].id, from: list.id)))
        store.restore(try #require(store.deleteList(store.lists[1].id)))
        store.restore(try #require(store.deleteEvent(store.events[0].id)))

        for merged in [JournalMerge.combine(local: store.data, remote: otherPhone),
                       JournalMerge.combine(local: otherPhone, remote: store.data)] {
            #expect(merged.lists.map(bare) == otherPhone.lists.map(bare))
            #expect(merged.events.map(bare) == otherPhone.events.map(bare))
            #expect(merged.deletedRecords == nil)
        }
    }

    @Test func undoAfterTheDeletionReachedTheOtherPhoneBringsItBack() throws {
        let store = try phone()
        let before = store.data
        let item = try #require(store.deleteItem(before.lists[0].items[1].id, from: before.lists[0].id))
        let list = try #require(store.deleteList(before.lists[1].id))
        let event = try #require(store.deleteEvent(before.events[1].id))
        let noteID = try #require(before.lists[0].additionalNotes?[0].id)
        let note = try #require(store.deleteNote(noteID, from: before.lists[0].id))

        // The other phone takes the deletions.
        let otherPhone = JournalMerge.combine(local: before, remote: store.data)
        #expect(otherPhone.lists.count == 1 && otherPhone.lists[0].items.count == 2 && otherPhone.events.count == 1)

        for deletion in [item, list, event, note] { #expect(store.restore(deletion)) }
        for merged in [JournalMerge.combine(local: otherPhone, remote: store.data),
                       JournalMerge.combine(local: store.data, remote: otherPhone)] {
            #expect(merged.lists.map(bare) == before.lists.map(bare))
            #expect(merged.events.map(bare) == before.events.map(bare))
        }
    }

    @Test func undoTravelsThroughTheFamilyFolder() async throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appendingPathComponent("Ryadom-journal.json")
        let store = try phone()
        let original = store.data
        let created = try await engine.exchange(at: file, connection: FolderConnection(name: "Ryadom", bookmark: Data(), requiresExistingJournal: nil),
                                                local: store.data, localChanged: true, adoptInitialJournal: false)
        var connectionA = created.connection
        let joined = try await engine.exchange(at: file, connection: FolderConnection(name: "Ryadom", bookmark: Data(), requiresExistingJournal: true),
                                               local: .empty, localChanged: false, adoptInitialJournal: true)
        var connectionB = joined.connection
        var phoneB = try #require(joined.journal)

        // Deleted and undone between two exchanges: the other phone sees no change.
        store.restore(try #require(store.deleteItem(original.lists[0].items[0].id, from: original.lists[0].id)))
        var sent = try await engine.exchange(at: file, connection: connectionA, local: store.data, localChanged: true, adoptInitialJournal: false)
        connectionA = sent.connection
        var received = try await engine.exchange(at: file, connection: connectionB, local: phoneB, localChanged: false, adoptInitialJournal: false)
        connectionB = received.connection
        phoneB = try #require(received.journal)
        #expect(phoneB.lists.map(bare) == original.lists.map(bare))

        // Deleted, synced, then undone: the list comes back once with everything in it.
        let deletion = try #require(store.deleteList(original.lists[0].id))
        sent = try await engine.exchange(at: file, connection: connectionA, local: store.data, localChanged: true, adoptInitialJournal: false)
        connectionA = sent.connection
        received = try await engine.exchange(at: file, connection: connectionB, local: phoneB, localChanged: false, adoptInitialJournal: false)
        connectionB = received.connection
        phoneB = try #require(received.journal)
        #expect(phoneB.lists.map(\.name) == ["Дом"])

        #expect(store.restore(deletion))
        sent = try await engine.exchange(at: file, connection: connectionA, local: store.data, localChanged: true, adoptInitialJournal: false)
        received = try await engine.exchange(at: file, connection: connectionB, local: phoneB, localChanged: false, adoptInitialJournal: false)
        phoneB = try #require(received.journal)
        #expect(phoneB.lists.map(bare) == original.lists.map(bare))
        #expect(phoneB.lists.filter { $0.id == original.lists[0].id }.count == 1)
    }
}
