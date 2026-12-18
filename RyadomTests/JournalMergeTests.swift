import Foundation
import Testing
@testable import Ryadom

let t0 = Date(timeIntervalSince1970: 1_800_000_000)
func at(_ seconds: TimeInterval) -> Date { t0.addingTimeInterval(seconds) }

/// Applies a local edit the way `FamilyStore` does.
func edit(_ journal: FamilyData, at time: Date, _ change: (inout FamilyData) -> Void) -> FamilyData {
    var updated = journal
    change(&updated)
    JournalMerge.stamp(&updated, comparedTo: journal, at: time)
    return updated
}

func sampleJournal() -> FamilyData {
    edit(.empty, at: t0) { journal in
        journal.entries = [LedgerEntry(cents: 1000, categoryID: "groceries", date: t0, note: "Хлеб")]
        journal.lists = [ShoppingList(name: "Продукты", items: [ShoppingItem(name: "Молоко"), ShoppingItem(name: "Яблоки")])]
        journal.events = [FamilyEvent(title: "Врач", date: at(86_400), person: "Вся семья")]
    }
}

@Suite("Слияние семейного журнала")
struct JournalMergeTests {
    @Test func differentItemsCheckedOnTwoPhonesBothStay() {
        let base = sampleJournal()
        let mine = edit(base, at: at(10)) { $0.lists[0].items[0].isChecked = true }
        let theirs = edit(base, at: at(20)) { $0.lists[0].items[1].isChecked = true }

        let merged = JournalMerge.combine(local: mine, remote: theirs)
        #expect(merged.lists[0].items.map(\.isChecked) == [true, true])
        #expect(JournalMerge.combine(local: theirs, remote: mine).lists[0].items.map(\.isChecked) == [true, true])
    }

    @Test func renameAndItemCheckFromDifferentPhonesBothStay() {
        let base = sampleJournal()
        let mine = edit(base, at: at(10)) { $0.lists[0].name = "Магазин" }
        let theirs = edit(base, at: at(20)) { $0.lists[0].items[0].isChecked = true }

        let merged = JournalMerge.combine(local: mine, remote: theirs)
        #expect(merged.lists[0].name == "Магазин")
        #expect(merged.lists[0].items[0].isChecked)
    }

    @Test func laterEditOfTheSameRecordWinsOnBothPhones() {
        let base = sampleJournal()
        let earlier = edit(base, at: at(10)) { $0.entries[0].note = "Молоко" }
        let later = edit(base, at: at(20)) { $0.entries[0].cents = 1500 }

        #expect(JournalMerge.combine(local: earlier, remote: later).entries[0].cents == 1500)
        #expect(JournalMerge.combine(local: later, remote: earlier).entries[0].cents == 1500)
    }

    @Test func deletionRemovesOlderEditsButNotNewerOnes() {
        let base = sampleJournal()
        let removed = edit(base, at: at(20)) { $0.entries.removeAll() }
        let editedBefore = edit(base, at: at(10)) { $0.entries[0].note = "До удаления" }
        let editedAfter = edit(base, at: at(30)) { $0.entries[0].note = "После удаления" }

        #expect(JournalMerge.combine(local: editedBefore, remote: removed).entries.isEmpty)
        #expect(JournalMerge.combine(local: removed, remote: editedBefore).entries.isEmpty)
        #expect(JournalMerge.combine(local: removed, remote: editedAfter).entries.map(\.note) == ["После удаления"])
    }

    @Test func recordsFromOlderVersionsWithoutDatesCanBeDeleted() {
        var legacy = FamilyData.empty
        legacy.events = [FamilyEvent(title: "Бассейн", date: t0, person: "Я")]
        let removed = edit(legacy, at: at(5)) { $0.events.removeAll() }

        #expect(JournalMerge.combine(local: legacy, remote: removed).events.isEmpty)
        #expect(JournalMerge.combine(local: removed, remote: legacy).events.isEmpty)
    }

    @Test func newRecordsFromBothPhonesAreKept() {
        let base = sampleJournal()
        let mine = edit(base, at: at(10)) { $0.lists[0].items.append(ShoppingItem(name: "Хлеб")) }
        let theirs = edit(base, at: at(20)) {
            $0.entries.append(LedgerEntry(cents: 500, categoryID: "transport", date: at(20)))
        }

        let merged = JournalMerge.combine(local: mine, remote: theirs)
        #expect(merged.lists[0].items.map(\.name) == ["Молоко", "Яблоки", "Хлеб"])
        #expect(merged.entries.count == 2)
    }

    @Test func mergingIsStableWhenRepeated() {
        let base = sampleJournal()
        let mine = edit(base, at: at(10)) { $0.lists[0].items[0].isChecked = true }
        let theirs = edit(base, at: at(20)) { $0.entries.removeAll() }
        let merged = JournalMerge.combine(local: mine, remote: theirs)

        #expect(JournalMerge.combine(local: merged, remote: theirs) == merged)
        #expect(JournalMerge.combine(local: merged, remote: mine) == merged)
    }

    @Test func settingsFollowTheLatestChange() {
        let base = sampleJournal()
        let mine = edit(base, at: at(30)) { $0.currency = .usd }
        let theirs = edit(base, at: at(20)) {
            $0.currency = .eur
            $0.monthlyBudgets = ["2027-1": 50_000]
        }

        let merged = JournalMerge.combine(local: mine, remote: theirs)
        #expect(merged.currency == .usd)
        #expect(merged.monthlyBudgets == ["2027-1": 50_000])
    }

    @Test func stampDatesOnlyChangedRecords() {
        let base = sampleJournal()
        let checked = edit(base, at: at(50)) { $0.lists[0].items[1].isChecked = true }

        #expect(checked.lists[0].items[0].updatedAt == t0)
        #expect(checked.lists[0].items[1].updatedAt == at(50))
        #expect(checked.lists[0].updatedAt == t0, "Ticking an item does not count as renaming the list")
        #expect(checked.entries[0].updatedAt == t0)

        let removed = edit(checked, at: at(60)) { $0.lists[0].items.removeFirst() }
        #expect(removed.deletedRecords?[checked.lists[0].items[0].id.uuidString] == at(60))
    }

    @Test func ratesSavedInsideEntriesMoveToTheSharedTable() {
        let table = ExchangeRateTable(day: "2026-12-01", quotes: ["USD": 1.09, "BYN": 3.28])
        var legacy = FamilyData.empty
        legacy.entries = [
            LedgerEntry(cents: 100, categoryID: "other", currency: .usd, exchangeRates: table),
            LedgerEntry(cents: 200, categoryID: "other", currency: .usd, exchangeRates: table)
        ]

        let normalized = JournalMerge.normalized(legacy)
        #expect(normalized.exchangeRates == ["2026-12-01": table])
        #expect(normalized.entries.allSatisfy { $0.exchangeRates == nil && $0.rateDay == "2026-12-01" })
    }
}
