import Foundation
import Testing
@testable import Ryadom

@Suite("Удаление счетов")
struct AccountRemovalTests {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("ryadom-account-removal-\(UUID())")

    @Test func emptyAccountDeletionAndUndoWinAcrossCopies() throws {
        let store = makeStore()
        defer { _ = store.flush(); try? FileManager.default.removeItem(at: folder) }
        store.setUsesAccounts(true)
        let primary = try #require(store.primaryAccount)
        let account = try add("Резерв", to: store)
        let original = store.data
        #expect(store.deleteEmptyAccount(primary.id) == nil)

        let undo = try #require(store.deleteEmptyAccount(account.id))
        let removed = store.data
        for copy in [JournalMerge.combine(local: removed, remote: original), JournalMerge.combine(local: original, remote: removed)] {
            #expect(copy.accounts?.map(\.id) == [primary.id])
            #expect(copy.removedAccountIDs == [account.id])
        }

        #expect(store.restore(undo))
        let restored = try #require(JournalMerge.combine(local: removed, remote: store.data).accounts)
        #expect(Set(restored.map(\.id)) == [primary.id, account.id])
        #expect(restored.first { $0.id == account.id }?.openingCents == account.openingCents)
        #expect(JournalMerge.combine(local: store.data, remote: removed).removedAccountIDs.isEmpty)
    }

    @Test func movesOrdinaryOperationsAndDropsBothLegsOfRelatedTransfers() async throws {
        let store = makeStore()
        defer { _ = store.flush(); try? FileManager.default.removeItem(at: folder) }
        store.setUsesAccounts(true)
        let primary = try #require(store.primaryAccount)
        let removed = try add("Карман", to: store)
        let target = try add("Копилка", to: store)
        let note = ImportedFinanceDetails(account: "Карман", destinationAccount: nil, destinationCents: nil,
                                          destinationCurrency: nil, fields: nil, dateOnly: nil)
        let expense = LedgerEntry(cents: 500, categoryID: "home", currency: .byn, accountID: removed.id)
        let income = LedgerEntry(cents: 200, kind: .income, categoryID: "other", currency: .byn, accountID: removed.id)
        let legacy = LedgerEntry(cents: 100, categoryID: "home", currency: .byn, importedDetails: note)
        let entryToTransfer = AccountTransfer(destinationID: removed.id, cents: 800, currency: .byn)
        let transfer = LedgerEntry(cents: 800, kind: .transfer, categoryID: "other", currency: .byn, accountID: primary.id,
                                   transfer: entryToTransfer)
        for entry in [expense, income, transfer] { #expect(store.save(entry)) }
        store.update { $0.entries.append(legacy) }
        let original = store.data
        let summary = store.accountRemovalSummary(removed.id)
        #expect(summary.operations == 2)
        #expect(summary.transfers == 1)
        #expect(store.deleteEmptyAccount(removed.id) == nil)
        #expect(store.deleteAccount(removed.id, movingTo: target.id))
        #expect(Set(store.entries.map(\.id)) == [expense.id, income.id, legacy.id])
        let moved = store.entries.filter { $0.id != legacy.id }
        #expect(moved.allSatisfy { $0.accountID == target.id && $0.accountBalanceExcluded == true })
        #expect(store.entries.first { $0.id == legacy.id }?.importedDetails == note)
        #expect(store.entries.first { $0.id == legacy.id }?.accountID == nil)
        #expect(store.accountBalances().amounts[target.id] == target.openingCents)
        #expect(store.accountBalances().amounts[primary.id] == 0)

        var offline = original
        let late = LedgerEntry(cents: 100, categoryID: "home", currency: .byn, accountID: removed.id)
        offline.entries.append(late)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let path = folder.appendingPathComponent("Ryadom-journal.json")
        let sync = FolderSync()
        let connect = try await sync.exchange(at: path, connection: FolderConnection(name: "Family", bookmark: Data()),
                                              local: offline, localChanged: true, adoptInitialJournal: false)
        #expect(try version(of: path) == 12)
        let outcome = try await sync.exchange(at: path, connection: connect.connection, local: store.data,
                                              localChanged: true, adoptInitialJournal: false)
        let merged = try #require(outcome.journal)
        #expect(try version(of: path) == 12)
        #expect(merged.accounts?.contains { $0.id == removed.id } == false)
        #expect(merged.entries.first { $0.id == late.id }?.accountID == target.id)
        #expect(merged.entries.count == 4)
        #expect(merged.entries.filter { $0.id != legacy.id }.allSatisfy {
            $0.accountID == target.id && $0.accountBalanceExcluded == true && $0.kind != .transfer
        })
    }

    @Test func aRecreatedAccountGetsTheSameNewIDOnBothPhones() throws {
        let first = makeStore("first.json")
        defer { _ = first.flush(); try? FileManager.default.removeItem(at: folder) }
        first.setUsesAccounts(true)
        let account = try add("Резерв", to: first)
        #expect(first.deleteEmptyAccount(account.id) != nil)
        let second = makeStore("second.json")
        second.update { $0 = first.data }
        let firstRecreated = try add("Резерв", to: first)
        let secondRecreated = try add("Резерв", to: second)
        #expect(firstRecreated.id == secondRecreated.id)
        #expect(firstRecreated.id != account.id)
        #expect(JournalMerge.combine(local: first.data, remote: second.data).accounts?.count == 2)
        #expect(second.flush())
    }

    private func makeStore(_ filename: String = "journal.json") -> FamilyStore {
        FamilyStore(defaults: UserDefaults(suiteName: "account-removal-\(UUID())")!,
                    storage: JournalStorage(url: folder.appendingPathComponent(filename)))
    }

    private func add(_ name: String, to store: FamilyStore) throws -> FinanceAccount {
        #expect(store.saveAccount(name: name, kind: .cash, currency: .byn, balanceCents: 2_500))
        return try #require(store.accounts.first { $0.name == name })
    }

    private func version(of url: URL) throws -> Int? {
        let root = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any]
        return root?["version"] as? Int
    }
}
