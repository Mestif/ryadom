import Foundation
import Testing
@testable import Ryadom

@Suite("Обмен через семейную папку")
struct FolderSyncTests {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    var file: URL { folder.appendingPathComponent("Ryadom-journal.json") }
    let engine = FolderSync()

    init() throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    private func connection(joining: Bool) -> FolderConnection {
        FolderConnection(name: "Ryadom", bookmark: Data(), requiresExistingJournal: joining ? true : nil)
    }

    @Test func waitsForFreshCloudBytesBeforeMergingLocalEdits() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let base = sampleJournal()
        let created = try await engine.exchange(at: file, connection: connection(joining: false), local: base,
                                                localChanged: true, adoptInitialJournal: false)
        let original = try Data(contentsOf: file)
        let mine = edit(base, at: at(1)) { $0.entries.append(.init(cents: 500, categoryID: "home")) }
        for status in [URLUbiquitousItemDownloadingStatus.notDownloaded, .downloaded] {
            await #expect(throws: FolderSyncError.waitingForDownload) {
                try await engine.exchange(at: file, connection: created.connection, local: mine, localChanged: true,
                                          adoptInitialJournal: false, downloadStatus: status)
            }
            #expect(try Data(contentsOf: file) == original)
        }

        let theirs = edit(base, at: at(2)) { $0.entries.append(.init(cents: 600, categoryID: "home")) }
        _ = try await engine.exchange(at: file, connection: created.connection, local: theirs, localChanged: true,
                                      adoptInitialJournal: false, downloadStatus: .current)
        let synced = try await engine.exchange(at: file, connection: created.connection, local: mine, localChanged: true,
                                               adoptInitialJournal: false, downloadStatus: .current)
        let syncedAmounts = Set(synced.journal?.entries.map(\.cents) ?? [])
        #expect(syncedAmounts.isSuperset(of: [500, 600]))
    }

    @Test func familyEditsTravelBetweenTwoPhonesWithoutConflicts() async throws {
        // A creates the family folder.
        let journalA = sampleJournal()
        let created = try await engine.exchange(at: file, connection: connection(joining: false), local: journalA, localChanged: true, adoptInitialJournal: false)
        var connectionA = created.connection

        // B joins with an empty phone and takes the family journal.
        let joined = try await engine.exchange(at: file, connection: connection(joining: true), local: .empty, localChanged: false, adoptInitialJournal: true)
        var connectionB = joined.connection
        var journalB = try #require(joined.journal)
        #expect(journalB == journalA)

        // A goes offline for a while. Meanwhile B saves many times.
        var phoneA = edit(journalA, at: at(5)) { $0.lists[0].items[0].isChecked = true }
        for step in 1...25 {
            journalB = edit(journalB, at: at(Double(10 + step))) {
                $0.entries.append(LedgerEntry(cents: Int64(step * 100), categoryID: "other", date: at(Double(step))))
            }
            let outcome = try await engine.exchange(at: file, connection: connectionB, local: journalB, localChanged: true, adoptInitialJournal: false)
            connectionB = outcome.connection
            journalB = try #require(outcome.journal)
        }

        // A comes back: both sides survive.
        let back = try await engine.exchange(at: file, connection: connectionA, local: phoneA, localChanged: true, adoptInitialJournal: false)
        connectionA = back.connection
        phoneA = try #require(back.journal)
        #expect(phoneA.entries.count == 26)
        #expect(phoneA.lists[0].items[0].isChecked)

        // B picks up A's tick on the next pass.
        let again = try await engine.exchange(at: file, connection: connectionB, local: journalB, localChanged: false, adoptInitialJournal: false)
        #expect(again.journal == phoneA)
    }

    private func conflict(at url: URL, id: UUID, journal: FamilyData) throws {
        struct Copy: Encodable {
            let version = 6
            let id: UUID
            let data: FamilyData
        }
        try JSONEncoder().encode(Copy(id: id, data: journal)).write(to: url)
    }

    private func versions(at urls: [URL]) -> [FolderConflictVersion] {
        urls.map { url in
            FolderConflictVersion(id: url.lastPathComponent, url: url) { try FileManager.default.removeItem(at: url) }
        }
    }

    @Test func resolvesOnlyMergedVersions() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let base = sampleJournal()
        let created = try await engine.exchange(at: file, connection: connection(joining: false), local: base, localChanged: true, adoptInitialJournal: false)
        let id = try #require(created.connection.journalID)
        let edited = edit(base, at: at(1)) { $0.lists[0].items[0].isChecked = true }
        let valid = folder.appendingPathComponent("valid")
        let foreign = folder.appendingPathComponent("foreign")
        let corrupt = folder.appendingPathComponent("corrupt")
        try conflict(at: valid, id: id, journal: edited)
        try conflict(at: foreign, id: UUID(), journal: .empty)
        let foreignBytes = try Data(contentsOf: foreign)
        let brokenBytes = Data("{".utf8)
        try brokenBytes.write(to: corrupt)

        _ = try await engine.exchange(at: file, connection: created.connection, local: base, localChanged: false, adoptInitialJournal: false) { _ in
            versions(at: [corrupt, valid, foreign])
        }

        let joined = try await engine.exchange(at: file, connection: connection(joining: true), local: .empty, localChanged: false, adoptInitialJournal: true)
        #expect(joined.journal == edited)
        #expect(!FileManager.default.fileExists(atPath: valid.path))
        #expect(try Data(contentsOf: foreign) == foreignBytes)
        #expect(try Data(contentsOf: corrupt) == brokenBytes)
    }

    @Test func failedWritePreservesConflict() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let base = sampleJournal()
        let created = try await engine.exchange(at: file, connection: connection(joining: false), local: base, localChanged: true, adoptInitialJournal: false)
        let valid = folder.appendingPathComponent("valid")
        let original = try Data(contentsOf: file)
        try original.write(to: valid)
        let oversized = edit(base, at: at(1)) { $0.events[0].title = String(repeating: "a", count: 16_000_000) }

        await #expect(throws: FolderSyncError.invalidFile) {
            try await engine.exchange(at: file, connection: created.connection, local: oversized, localChanged: true, adoptInitialJournal: false) { _ in
                versions(at: [valid])
            }
        }
        #expect(try Data(contentsOf: valid) == original)
        #expect(try Data(contentsOf: file) == original)
    }

    @Test func knownUnmergeableVersionsKeepTheQuickExit() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let base = sampleJournal()
        let created = try await engine.exchange(at: file, connection: connection(joining: false), local: base, localChanged: true, adoptInitialJournal: false)
        let foreign = folder.appendingPathComponent("foreign")
        let corrupt = folder.appendingPathComponent("corrupt")
        try conflict(at: foreign, id: UUID(), journal: .empty)
        try Data("{".utf8).write(to: corrupt)

        // The first pass reads every version and remembers the ones it had to leave.
        let first = try await engine.exchange(at: file, connection: created.connection, local: base, localChanged: false, adoptInitialJournal: false) { _ in
            versions(at: [corrupt, foreign])
        }
        #expect(first.journal == base)
        #expect(first.connection.unmergedConflicts == ["corrupt", "foreign"])

        // Later passes with nothing new take the quick exit instead of decoding the journal.
        let second = try await engine.exchange(at: file, connection: first.connection, local: base, localChanged: false, adoptInitialJournal: false) { _ in
            versions(at: [corrupt, foreign])
        }
        #expect(second.journal == nil)

        // A version removed elsewhere is forgotten, and the exit stays quick.
        let third = try await engine.exchange(at: file, connection: second.connection, local: base, localChanged: false, adoptInitialJournal: false) { _ in
            versions(at: [foreign])
        }
        #expect(third.journal == nil)
        #expect(third.connection.unmergedConflicts == ["foreign"])

        // A new readable version still triggers a full pass and is merged.
        let valid = folder.appendingPathComponent("valid")
        let edited = edit(base, at: at(1)) { $0.lists[0].items[0].isChecked = true }
        try conflict(at: valid, id: try #require(created.connection.journalID), journal: edited)
        let fourth = try await engine.exchange(at: file, connection: third.connection, local: base, localChanged: false, adoptInitialJournal: false) { _ in
            versions(at: [foreign, valid])
        }
        #expect(fourth.journal == edited)
        #expect(fourth.connection.unmergedConflicts == ["foreign"])
        #expect(!FileManager.default.fileExists(atPath: valid.path))
    }

    @Test func versionNotYetDownloadedIsReadAgainLater() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let base = sampleJournal()
        let created = try await engine.exchange(at: file, connection: connection(joining: false), local: base, localChanged: true, adoptInitialJournal: false)
        let missing = folder.appendingPathComponent("missing")
        let first = try await engine.exchange(at: file, connection: created.connection, local: base, localChanged: false, adoptInitialJournal: false) { _ in
            versions(at: [missing])
        }
        #expect(first.connection.unmergedConflicts == nil)
        let second = try await engine.exchange(at: file, connection: first.connection, local: base, localChanged: false, adoptInitialJournal: false) { _ in
            versions(at: [missing])
        }
        #expect(second.journal != nil)
    }

    @Test func failedRemovalNeitherDuplicatesNorLosesEdits() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let base = sampleJournal()
        let created = try await engine.exchange(at: file, connection: connection(joining: false), local: base, localChanged: true, adoptInitialJournal: false)
        let id = try #require(created.connection.journalID)
        let stuck = folder.appendingPathComponent("stuck")
        let removable = folder.appendingPathComponent("removable")
        try conflict(at: stuck, id: id, journal: edit(base, at: at(1)) {
            $0.entries.append(LedgerEntry(cents: 700, categoryID: "other", date: at(1)))
        })
        try conflict(at: removable, id: id, journal: edit(base, at: at(2)) {
            $0.entries.append(LedgerEntry(cents: 900, categoryID: "other", date: at(2)))
        })
        struct Locked: Error {}
        let stuckVersion = FolderConflictVersion(id: "stuck", url: stuck) { throw Locked() }

        let first = try await engine.exchange(at: file, connection: created.connection, local: base, localChanged: false, adoptInitialJournal: false) { _ in
            [stuckVersion] + versions(at: [removable])
        }
        let journal = try #require(first.journal)
        #expect(journal.entries.count == base.entries.count + 2)
        #expect(FileManager.default.fileExists(atPath: stuck.path))
        #expect(!FileManager.default.fileExists(atPath: removable.path))

        // The version that stayed is merged again on the next exchange without doubling its entry.
        let second = try await engine.exchange(at: file, connection: first.connection, local: journal, localChanged: false, adoptInitialJournal: false) { _ in
            versions(at: [stuck])
        }
        #expect(try #require(second.journal).entries.count == base.entries.count + 2)
        #expect(!FileManager.default.fileExists(atPath: stuck.path))
    }

    @Test func leftCopiesCanBeSavedThenDeletedOnRequest() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        _ = try await engine.exchange(at: file, connection: connection(joining: false), local: sampleJournal(), localChanged: true, adoptInitialJournal: false)
        let foreign = folder.appendingPathComponent("foreign")
        let corrupt = folder.appendingPathComponent("corrupt")
        let other = folder.appendingPathComponent("other")
        try conflict(at: foreign, id: UUID(), journal: .empty)
        try Data("{".utf8).write(to: corrupt)
        try Data("[]".utf8).write(to: other)
        let all = { (_: URL) in versions(at: [foreign, corrupt, other]) }

        let copies = try await engine.copyVersions(of: file, ids: ["foreign", "corrupt"], conflictVersions: all)
        #expect(copies.count == 2)
        #expect(try copies.map { try Data(contentsOf: $0) } == [Data(contentsOf: foreign), Data("{".utf8)])
        #expect(FileManager.default.fileExists(atPath: foreign.path))

        struct Locked: Error {}
        let withLocked = { (_: URL) in
            versions(at: [foreign, other]) + [FolderConflictVersion(id: "corrupt", url: corrupt) { throw Locked() }]
        }
        let remaining = await engine.discardVersions(of: file, ids: ["foreign", "corrupt"], conflictVersions: withLocked)
        #expect(remaining == ["corrupt"])
        #expect(!FileManager.default.fileExists(atPath: foreign.path))
        #expect(FileManager.default.fileExists(atPath: other.path))
    }

    @Test func unchangedFolderIsSkipped() async throws {
        let journal = sampleJournal()
        let created = try await engine.exchange(at: file, connection: connection(joining: false), local: journal, localChanged: true, adoptInitialJournal: false)
        let repeated = try await engine.exchange(at: file, connection: created.connection, local: journal, localChanged: false, adoptInitialJournal: false)
        #expect(repeated.journal == nil)
        #expect(repeated.connection.fileFingerprint == created.connection.fileFingerprint)
    }

    @Test func joiningPhoneWithOwnRecordsKeepsThem() async throws {
        _ = try await engine.exchange(at: file, connection: connection(joining: false), local: sampleJournal(), localChanged: true, adoptInitialJournal: false)
        let own = edit(.empty, at: at(3)) { $0.events = [FamilyEvent(title: "Свой", date: t0, person: "Я")] }
        let joined = try await engine.exchange(at: file, connection: connection(joining: true), local: own, localChanged: true, adoptInitialJournal: false)
        #expect(try #require(joined.journal).events.map(\.title).sorted() == ["Врач", "Свой"])
    }

    @Test func incomeSettingsAndCategoriesSurviveExchangeWithOlderJournalData() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let base = sampleJournal()
        let created = try await engine.exchange(at: file, connection: connection(joining: false), local: base, localChanged: true, adoptInitialJournal: false)
        let original = try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any]
        #expect(original?["version"] as? Int == 6)

        let income = LedgerEntry(cents: 500, kind: .income, categoryID: IncomeCategory.salary.rawValue, date: t0)
        let enabled = edit(base, at: at(1)) {
            $0.includesIncome = true
            $0.entries.append(income)
        }
        let written = try await engine.exchange(at: file, connection: created.connection, local: enabled, localChanged: true, adoptInitialJournal: false)
        let upgraded = try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any]
        #expect(upgraded?["version"] as? Int == 7)

        let currencyEdit = edit(base, at: at(2)) { $0.currency = .usd }
        let incoming = try await engine.exchange(at: file, connection: created.connection, local: currencyEdit, localChanged: true, adoptInitialJournal: false)
        let merged = try #require(incoming.journal)
        #expect(merged.currency == .usd)
        #expect(merged.includesIncome == true)
        #expect(merged.entries.first { $0.id == income.id }?.categoryID == IncomeCategory.salary.rawValue)

        let disabled = edit(merged, at: at(3)) { $0.includesIncome = false }
        let disabledOutcome = try await engine.exchange(at: file, connection: written.connection, local: disabled, localChanged: true, adoptInitialJournal: false)
        #expect(disabledOutcome.journal?.includesIncome == false)
        #expect(disabledOutcome.journal?.entries.contains { $0.id == income.id } == true)
    }

    @Test func readsJournalsWrittenByEarlierVersions() async throws {
        var journal = sampleJournal()
        journal.events[0].completedAt = at(4)
        journal.lists[0].items[0].isChecked = true
        struct OldFile: Encodable { let version: Int; let id: UUID; let data: FamilyData; let ancestors: [String] }
        let id = UUID()
        try JSONEncoder().encode(OldFile(version: 5, id: id, data: journal, ancestors: ["abc"])).write(to: file)

        var old = connection(joining: false)
        old.journalID = id
        let outcome = try await engine.exchange(at: file, connection: old, local: journal, localChanged: false, adoptInitialJournal: false)
        #expect(outcome.journal == journal)
        #expect(outcome.journal?.events.first?.completedAt == at(4))
        #expect(outcome.journal?.events.first?.completedByID == nil)
        #expect(outcome.journal?.lists.first?.items.first?.isChecked == true)
        #expect(outcome.journal?.lists.first?.items.first?.checkedAt == nil)
        #expect(outcome.journal?.lists.first?.items.first?.quantity == nil)
        #expect(outcome.journal?.lists.first?.items.first?.createdAt == nil)
        let rewritten = try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any]
        #expect(rewritten?["version"] as? Int == 6)
    }

    @Test func attributionAndQuantityTravelInVersion15AndNewerMarksWin() async throws {
        let base = sampleJournal()
        let a = FamilyMember(name: "Аня")
        let b = FamilyMember(name: "Миша")
        let first = edit(base, at: at(10)) {
            $0.members = [a]
            $0.events[0].setCompletion(at: at(10), by: a.id)
            $0.lists[0].items[0].setChecked(at: at(10), by: a.id)
            $0.lists[0].items[0].quantity = "2 шт."
        }
        let created = try await engine.exchange(at: file, connection: connection(joining: false), local: first,
                                                localChanged: true, adoptInitialJournal: false)
        let envelope = try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any]
        #expect(envelope?["version"] as? Int == 15)
        let joined = try await engine.exchange(at: file, connection: connection(joining: true), local: .empty,
                                               localChanged: false, adoptInitialJournal: true)
        #expect(joined.journal == first)

        let second = edit(first, at: at(20)) {
            $0.members?.append(b)
            $0.events[0].setCompletion(at: at(20), by: b.id)
            $0.lists[0].items[0].setChecked(at: nil)
        }
        _ = try await engine.exchange(at: file, connection: joined.connection, local: second,
                                      localChanged: true, adoptInitialJournal: false)
        let sync = try await engine.exchange(at: file, connection: created.connection, local: first,
                                             localChanged: true, adoptInitialJournal: false)
        #expect(sync.journal?.events.first?.completedAt == at(20))
        #expect(sync.journal?.events.first?.completedByID == b.id)
        #expect(sync.journal?.lists.first?.items.first?.isChecked == false)
        #expect(sync.journal?.lists.first?.items.first?.checkedByID == nil)
        #expect(sync.journal?.lists.first?.items.first?.checkedAt == nil)
        #expect(sync.journal?.lists.first?.items.first?.quantity == "2 шт.")
    }

    @Test func shoppingCreationDateTravelsInVersion16() async throws {
        let base = sampleJournal()
        let first = edit(base, at: at(10)) { $0.lists[0].items[0].createdAt = at(10) }
        _ = try await engine.exchange(at: file, connection: connection(joining: false), local: first,
                                      localChanged: true, adoptInitialJournal: false)
        let envelope = try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any]
        #expect(envelope?["version"] as? Int == 16)
        let joined = try await engine.exchange(at: file, connection: connection(joining: true), local: .empty,
                                               localChanged: false, adoptInitialJournal: true)
        #expect(joined.journal == first)
    }

    @Test func shoppingActivityTravelsInVersion19AndMergesByDate() async throws {
        let base = sampleJournal()
        let local = edit(base, at: at(10)) { $0.lists[0].lastPurchaseActivity = at(10) }
        let remote = edit(base, at: at(20)) {
            $0.lists[0].lastPurchaseActivity = at(20)
            let series = $0.events[0].id
            $0.events[0].recurrence = EventRecurrence(frequency: .weekly, weekdays: [2, 4], start: $0.events[0].date)
            $0.events[0].allDay = true
            var occurrence = $0.events[0]
            occurrence.id = UUID()
            occurrence.recurrence = nil
            occurrence.seriesID = series
            $0.events.append(occurrence)
        }
        #expect(JournalMerge.combine(local: local, remote: remote).lists[0].lastPurchaseActivity == at(20))
        #expect(JournalMerge.combine(local: remote, remote: local).lists[0].lastPurchaseActivity == at(20))
        _ = try await engine.exchange(at: file, connection: connection(joining: false), local: remote,
                                      localChanged: true, adoptInitialJournal: false)
        let envelope = try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any]
        #expect(envelope?["version"] as? Int == 19)
        let joined = try await engine.exchange(at: file, connection: connection(joining: true), local: .empty,
                                               localChanged: false, adoptInitialJournal: true)
        #expect(joined.journal?.lists.first?.lastPurchaseActivity == at(20))
        #expect(joined.journal?.events == remote.events)
    }

    @Test func shoppingFrequencyTravelsInVersion17() async throws {
        let journal = edit(sampleJournal(), at: at(10)) {
            $0.lists[0].purchaseFrequency = ["сыр": ShoppingFrequency(name: "Сыр", counts: ["device": 2])]
        }
        _ = try await engine.exchange(at: file, connection: connection(joining: false), local: journal,
                                      localChanged: true, adoptInitialJournal: false)
        let envelope = try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any]
        #expect(envelope?["version"] as? Int == 17)
        let joined = try await engine.exchange(at: file, connection: connection(joining: true), local: .empty,
                                               localChanged: false, adoptInitialJournal: true)
        #expect(joined.journal?.lists.first?.suggestions(for: "сы") == ["Сыр"])
    }

    /// «Повторять» and «Весь день» (audit 3, item 5): version 18, which a v17 app refuses instead of reading and
    /// dropping them on its next write; the other phone gets the series as it is.
    @Test func repeatingAndAllDayRemindersTravelInVersion18() async throws {
        let base = sampleJournal()
        let first = edit(base, at: at(10)) {
            $0.events[0].recurrence = EventRecurrence(frequency: .weekly, weekdays: [2, 4], start: $0.events[0].date)
            $0.events[0].allDay = true
        }
        _ = try await engine.exchange(at: file, connection: connection(joining: false), local: first,
                                      localChanged: true, adoptInitialJournal: false)
        let envelope = try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any]
        #expect(envelope?["version"] as? Int == 18)
        let joined = try await engine.exchange(at: file, connection: connection(joining: true), local: .empty,
                                               localChanged: false, adoptInitialJournal: true)
        #expect(joined.journal == first)
        #expect(joined.journal?.events.first?.recurrence?.weekdays == [2, 4])
        #expect(joined.journal?.events.first?.isAllDay == true)
    }

    @Test func replacedJournalIsReported() async throws {
        _ = try await engine.exchange(at: file, connection: connection(joining: false), local: sampleJournal(), localChanged: true, adoptInitialJournal: false)
        var other = connection(joining: false)
        other.journalID = UUID()
        await #expect(throws: FolderSyncError.self) {
            try await engine.exchange(at: file, connection: other, local: .empty, localChanged: true, adoptInitialJournal: false)
        }
    }
}
