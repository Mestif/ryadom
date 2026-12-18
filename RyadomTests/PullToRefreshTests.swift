import Foundation
import Testing
@testable import Ryadom

/// «Потянуть вниз — обновить». The exchange itself is covered by `FolderSyncTests`; a temporary folder cannot
/// pass the security-scoped access the coordinator needs, so here it gets a saved folder that leads nowhere.
@MainActor
struct PullToRefreshTests {
    private let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)

    private func store(_ defaults: UserDefaults) -> FamilyStore {
        FamilyStore(defaults: defaults, storage: JournalStorage(url: root.appendingPathComponent("journal.json"), delay: 0))
    }

    @Test func withoutAFolderTheGestureOnlyRedrawsTheScreen() async {
        let suite = root.lastPathComponent
        let defaults = UserDefaults(suiteName: suite)!
        defer {
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: root)
        }
        let store = store(defaults)
        store.save(LedgerEntry(cents: 777, categoryID: "home"))
        let before = store.data
        let synchronization = FamilySyncCoordinator(defaults: defaults)

        await synchronization.refresh(store)
        #expect(synchronization.refreshProblem == nil)
        #expect(synchronization.connection == nil)
        #expect(store.data == before)
    }

    @Test func anUnreachableFolderLeavesAQuietProblemAndTheRecords() async {
        let suite = root.lastPathComponent
        let defaults = UserDefaults(suiteName: suite)!
        defer {
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: root)
        }
        let store = store(defaults)
        store.save(LedgerEntry(cents: 777, categoryID: "home"))
        let synchronization = FamilySyncCoordinator(
            defaults: defaults,
            connection: FolderConnection(name: "Ryadom", bookmark: Data(), journalID: UUID(), lastSync: .now)
        )

        await synchronization.refresh(store)
        #expect(synchronization.refreshProblem != nil)
        #expect(store.entries.map(\.cents) == [777])
    }
}
