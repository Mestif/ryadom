import CryptoKit
import Foundation

struct FolderConnection: Codable {
    let name: String
    var bookmark: Data
    var childDirectory: String?
    var requiresExistingJournal: Bool?
    var journalID: UUID?
    var lastSync: Date?
    /// SHA-256 of the journal file as last read or written, to skip unchanged files.
    var fileFingerprint: String?
    /// Conflict versions left in iCloud because they are damaged or belong to another journal.
    /// Known ones do not force a full read on every exchange; the family can save or delete them in Settings.
    var unmergedConflicts: [String]?
}

final class FamilyFolderAccess: Identifiable, Sendable {
    let id = UUID()
    let anchor: URL
    let folder: URL
    let stale: Bool
    var journal: URL { folder.appendingPathComponent("Ryadom-journal.json", isDirectory: false) }

    init(_ connection: FolderConnection) throws {
        var isStale = false
        let root = try URL(resolvingBookmarkData: connection.bookmark, options: .withoutUI, relativeTo: nil, bookmarkDataIsStale: &isStale)
        guard root.startAccessingSecurityScopedResource() else { throw FolderSyncError.accessDenied }
        anchor = root
        folder = connection.childDirectory.map { root.appendingPathComponent($0, isDirectory: true) } ?? root
        stale = isStale
    }

    deinit { anchor.stopAccessingSecurityScopedResource() }
}

struct FolderSyncOutcome {
    let connection: FolderConnection
    /// The journal now stored in the folder, or nil when nothing changed on either side.
    let journal: FamilyData?
}

enum FolderSyncError: Error {
    case accessDenied, invalidFile, remoteChanged, waitingForJournal, waitingForDownload, sharedFolderContainsOtherFiles
}

/// Holds the Files permission for as long as iOS is observing the journal.
final class FamilyJournalPresenter: NSObject, NSFilePresenter, @unchecked Sendable {
    private let access: FamilyFolderAccess
    private let onChange: @Sendable () -> Void
    let presentedItemOperationQueue: OperationQueue = {
        let queue = OperationQueue()
        queue.maxConcurrentOperationCount = 1
        return queue
    }()

    var presentedItemURL: URL? { access.journal }

    init(connection: FolderConnection, onChange: @escaping @Sendable () -> Void) throws {
        access = try FamilyFolderAccess(connection)
        self.onChange = onChange
    }

    func presentedItemDidChange() { onChange() }
    func presentedItemDidGain(_ version: NSFileVersion) { onChange() }
}

private struct JournalFile: Codable {
    static let currentVersion = 19

    static func writeVersion(for data: FamilyData) -> Int {
        // A v18 reader would drop the latest shopping activity on its next write.
        if data.lists.contains(where: { $0.lastPurchaseActivity != nil }) { return 19 }
        // A v17 reader would drop «Повторять» and «Весь день» on its next write: it refuses this journal instead.
        if data.events.contains(where: { $0.recurrence != nil || $0.seriesID != nil || $0.allDay != nil }) { return 18 }
        // A v16 reader would drop the family's purchase frequencies on its next write.
        if data.lists.contains(where: { $0.purchaseFrequency?.isEmpty == false }) { return 17 }
        // A v15 reader would drop when a shopping item was added.
        if data.lists.contains(where: { $0.items.contains { $0.createdAt != nil } }) { return 16 }
        // A v14 reader would drop who checked a record, the time of a purchase, and the quantity.
        if data.events.contains(where: { $0.completedByID != nil }) ||
            data.lists.contains(where: { $0.items.contains { $0.checkedAt != nil || $0.checkedByID != nil || $0.quantity != nil } }) {
            return 15
        }
        if data.requiresIncomeCategoryJournalVersion { return 14 }
        if data.requiresCategoryJournalVersion { return 13 }
        if data.accounts?.contains(where: { $0.balanceAsOf != nil }) == true ||
            data.entries.contains(where: { $0.accountBalanceExcluded == true }) { return 12 }
        if data.accountRemovals != nil { return 11 }
        // Earlier readers would drop account links and the receiving side of transfers.
        if data.accountSettings != nil || data.accounts != nil || data.entries.contains(where: { $0.accountID != nil || $0.transfer != nil }) {
            return 10
        }
        // A v8 reader would drop the limits. Without limits the journal stays readable by older versions.
        if data.categoryLimits != nil { return 9 }
        // Keep v8 once schedules have been used, even after deleting the last one.
        if data.recurringPayments != nil || data.recurringThrough != nil || data.inbox.contains(where: { $0.recurring != nil }) {
            return 8
        }
        // A v6 reader would drop the option on its next write. Keep v6 for untouched journals.
        if data.includesIncome != nil || data.incomeBudgetUpdatedAt != nil { return 7 }
        let hasIncomeCategories = data.entries.contains { $0.kind == .income && IncomeCategory(rawValue: $0.categoryID) != nil }
        return hasIncomeCategories ? 7 : 6
    }
    let version: Int
    let id: UUID
    let data: FamilyData
    /// Written by versions 1–5, which merged against a short history of the file.
    var ancestors: [String]?
}

struct FolderConflictVersion {
    /// Stays the same for one stored version across launches.
    let id: String
    let url: URL
    let resolve: () throws -> Void

    static func unresolved(at url: URL) -> [Self] {
        // A file in the app's temporary folder — the family folders of the unit tests — has no cloud versions. Asking
        // iOS for them waits on a system service that on parallel test simulators sometimes never answers: a unit test
        // then hung for its whole 15 minutes. The family folder itself is never there.
        let temporary = FileManager.default.temporaryDirectory.resolvingSymlinksInPath().path
        if url.resolvingSymlinksInPath().path.hasPrefix(temporary) { return [] }
        return (NSFileVersion.unresolvedConflictVersionsOfItem(at: url) ?? []).map { version in
            let changed = version.modificationDate?.timeIntervalSinceReferenceDate ?? 0
            return Self(id: "\(version.url.lastPathComponent)|\(changed)", url: version.url) {
                version.isResolved = true
                try version.remove()
            }
        }
    }
}

actor FolderSync {
    // A user-selected iCloud Drive folder can be accessible through Files even
    // when the app has no entitlement for its own ubiquity container.
    func isConnectedToICloudDrive(_ connection: FolderConnection) -> Bool {
        guard let access = try? FamilyFolderAccess(connection) else { return false }
        return withExtendedLifetime(access) {
            FileManager.default.isUbiquitousItem(at: access.folder)
        }
    }

    func prepareInvitation(to connection: FolderConnection) throws -> FamilyFolderAccess {
        let access = try FamilyFolderAccess(connection)
        var coordinationError: NSError?
        var contents: Result<[String], Error>?
        NSFileCoordinator(filePresenter: nil).coordinate(readingItemAt: access.folder, options: [], error: &coordinationError) { url in
            contents = Result { try FileManager.default.contentsOfDirectory(atPath: url.path) }
        }
        if let coordinationError { throw coordinationError }
        guard let contents else { throw FolderSyncError.accessDenied }
        guard try contents.get().allSatisfy({ $0 == "Ryadom-journal.json" || $0 == ".DS_Store" }) else {
            throw FolderSyncError.sharedFolderContainsOtherFiles
        }
        return access
    }

    func connect(to url: URL, create: Bool) throws -> FolderConnection {
        guard url.startAccessingSecurityScopedResource() else { throw FolderSyncError.accessDenied }
        defer { url.stopAccessingSecurityScopedResource() }
        let bookmark = try url.bookmarkData(options: .minimalBookmark, includingResourceValuesForKeys: nil, relativeTo: nil)
        guard create else {
            return FolderConnection(name: url.lastPathComponent, bookmark: bookmark, requiresExistingJournal: true)
        }
        var coordinationError: NSError?
        var result: Result<String, Error>?
        NSFileCoordinator(filePresenter: nil).coordinate(writingItemAt: url, options: [], error: &coordinationError) { parent in
            result = Result {
                let manager = FileManager.default
                var name = "Ryadom"
                var suffix = 2
                while manager.fileExists(atPath: parent.appendingPathComponent(name, isDirectory: true).path) {
                    name = "Ryadom \(suffix)"
                    suffix += 1
                }
                try manager.createDirectory(at: parent.appendingPathComponent(name, isDirectory: true), withIntermediateDirectories: false)
                return name
            }
        }
        if let coordinationError { throw coordinationError }
        guard let result else { throw FolderSyncError.accessDenied }
        let name = try result.get()
        return FolderConnection(name: name, bookmark: bookmark, childDirectory: name)
    }

    func sync(
        _ connection: FolderConnection,
        local: FamilyData,
        localChanged: Bool,
        adoptInitialJournal: Bool,
        presenter: FamilyJournalPresenter? = nil
    ) throws -> FolderSyncOutcome {
        let access = try FamilyFolderAccess(connection)

        var refreshed = connection
        if access.stale {
            refreshed.bookmark = try access.anchor.bookmarkData(options: .minimalBookmark, includingResourceValuesForKeys: nil, relativeTo: nil)
        }

        let target = access.journal
        Self.requestLatestCloudVersion(at: target)
        var coordinationError: NSError?
        var result: Result<FolderSyncOutcome, Error>?
        NSFileCoordinator(filePresenter: presenter).coordinate(writingItemAt: target, options: [], error: &coordinationError) { url in
            result = Result {
                try self.exchange(at: url, connection: refreshed, local: local, localChanged: localChanged,
                                  adoptInitialJournal: adoptInitialJournal, downloadStatus: Self.downloadStatus(of: url))
            }
        }
        if let coordinationError { throw coordinationError }
        guard let result else { throw FolderSyncError.accessDenied }
        return try withExtendedLifetime(access) { try result.get() }
    }

    /// Reads the journal at `url`, merges it with `local` and writes the result back.
    /// Must run inside a coordinated write of `url`.
    func exchange(
        at url: URL,
        connection: FolderConnection,
        local: FamilyData,
        localChanged: Bool,
        adoptInitialJournal: Bool,
        downloadStatus: URLUbiquitousItemDownloadingStatus? = nil,
        conflictVersions: (URL) -> [FolderConflictVersion] = FolderConflictVersion.unresolved
    ) throws -> FolderSyncOutcome {
        // A pending update can leave old bytes readable. Never write those bytes back over the latest copy.
        if downloadStatus == .notDownloaded || downloadStatus == .downloaded {
            throw FolderSyncError.waitingForDownload
        }
        var updated = connection
        updated.lastSync = .now

        guard FileManager.default.fileExists(atPath: url.path) else {
            guard connection.requiresExistingJournal != true else { throw FolderSyncError.waitingForJournal }
            guard connection.journalID == nil else { throw FolderSyncError.remoteChanged }
            let id = UUID()
            updated.journalID = id
            updated.fileFingerprint = try write(local, id: id, to: url)
            return FolderSyncOutcome(connection: updated, journal: local)
        }

        let bytes = try contents(of: url)
        let fingerprint = Self.fingerprint(bytes)
        let otherVersions = conflictVersions(url)
        let known = Set(connection.unmergedConflicts ?? [])
        if otherVersions.allSatisfy({ known.contains($0.id) }), !localChanged, fingerprint == connection.fileFingerprint {
            // Forget versions someone has removed meanwhile.
            updated.unmergedConflicts = otherVersions.isEmpty ? nil : otherVersions.map(\.id)
            return FolderSyncOutcome(connection: updated, journal: nil)
        }

        let remote = try decode(bytes)
        guard connection.journalID == nil || connection.journalID == remote.id else {
            throw FolderSyncError.remoteChanged
        }
        updated.journalID = remote.id
        updated.requiresExistingJournal = nil

        // Keep damaged and unrelated versions unresolved for recovery. Every full pass tries them all again,
        // so a version written by a newer app build is merged once this build can read it.
        var mergedVersions: [FolderConflictVersion] = []
        var unmerged: [String] = []
        var folder = remote.data
        for version in otherVersions {
            let bytes: Data
            do {
                bytes = try contents(of: version.url)
            } catch FolderSyncError.invalidFile {
                unmerged.append(version.id)
                continue
            } catch {
                // Not downloaded yet or briefly unavailable: try again on the next exchange.
                continue
            }
            if let other = try? decode(bytes), other.id == remote.id {
                folder = JournalMerge.combine(local: folder, remote: other.data)
                mergedVersions.append(version)
            } else {
                unmerged.append(version.id)
            }
        }
        updated.unmergedConflicts = unmerged.isEmpty ? nil : unmerged

        let joining = connection.journalID == nil && adoptInitialJournal
        let merged = joining ? folder : JournalMerge.combine(local: local.matchingExpenseCategoryCatalog(of: folder), remote: folder)
        if !mergedVersions.isEmpty || merged != remote.data || remote.version != JournalFile.writeVersion(for: merged) {
            updated.fileFingerprint = try write(merged, id: remote.id, to: url)
        } else {
            updated.fileFingerprint = fingerprint
        }
        // The journal already holds these versions. One that cannot be removed now is merged again,
        // without duplicates, and removed on a later exchange.
        for version in mergedVersions { try? version.resolve() }
        return FolderSyncOutcome(connection: updated, journal: merged)
    }

    /// Copies the versions left for recovery into a temporary folder, for saving to Files.
    func copyUnmergedConflicts(_ connection: FolderConnection) throws -> [URL] {
        let ids = Set(connection.unmergedConflicts ?? [])
        return try coordinatedJournal(connection, writing: false) { url in
            try self.copyVersions(of: url, ids: ids)
        }
    }

    /// Removes the versions left for recovery after the family confirmed it. Returns the connection
    /// that remembers only the versions that could not be removed.
    func discardUnmergedConflicts(_ connection: FolderConnection) throws -> FolderConnection {
        let ids = Set(connection.unmergedConflicts ?? [])
        let remaining = try coordinatedJournal(connection, writing: true) { url in
            self.discardVersions(of: url, ids: ids)
        }
        var updated = connection
        updated.unmergedConflicts = remaining.isEmpty ? nil : remaining
        return updated
    }

    func copyVersions(
        of url: URL,
        ids: Set<String>,
        conflictVersions: (URL) -> [FolderConflictVersion] = FolderConflictVersion.unresolved
    ) throws -> [URL] {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("Ryadom conflicts \(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let kept = conflictVersions(url).filter { ids.contains($0.id) }
        return try kept.enumerated().map { index, version in
            let copy = directory.appendingPathComponent("Ryadom-journal copy \(index + 1).json")
            try FileManager.default.copyItem(at: version.url, to: copy)
            return copy
        }
    }

    func discardVersions(
        of url: URL,
        ids: Set<String>,
        conflictVersions: (URL) -> [FolderConflictVersion] = FolderConflictVersion.unresolved
    ) -> [String] {
        conflictVersions(url).filter { ids.contains($0.id) }.compactMap { version in
            (try? version.resolve()) == nil ? version.id : nil
        }
    }

    private func coordinatedJournal<T>(_ connection: FolderConnection, writing: Bool, _ body: (URL) throws -> T) throws -> T {
        let access = try FamilyFolderAccess(connection)
        let target = access.journal
        var coordinationError: NSError?
        var result: Result<T, Error>?
        let coordinator = NSFileCoordinator(filePresenter: nil)
        if writing {
            coordinator.coordinate(writingItemAt: target, options: [], error: &coordinationError) { url in
                result = Result { try body(url) }
            }
        } else {
            coordinator.coordinate(readingItemAt: target, options: [], error: &coordinationError) { url in
                result = Result { try body(url) }
            }
        }
        if let coordinationError { throw coordinationError }
        guard let result else { throw FolderSyncError.accessDenied }
        return try withExtendedLifetime(access) { try result.get() }
    }

    private static func requestLatestCloudVersion(at url: URL) {
        let metadata = try? url.resourceValues(forKeys: [.isUbiquitousItemKey, .ubiquitousItemDownloadingStatusKey,
                                                         .ubiquitousItemIsDownloadingKey])
        guard metadata?.isUbiquitousItem == true || metadata?.ubiquitousItemDownloadingStatus != nil,
              metadata?.ubiquitousItemIsDownloading != true else { return }
        // Request sync even when the cached copy is current as far as this phone knows.
        try? FileManager.default.startDownloadingUbiquitousItem(at: url)
    }

    private static func downloadStatus(of url: URL) -> URLUbiquitousItemDownloadingStatus? {
        var url = url
        url.removeAllCachedResourceValues()
        return try? url.resourceValues(forKeys: [.ubiquitousItemDownloadingStatusKey]).ubiquitousItemDownloadingStatus
    }

    private func contents(of url: URL) throws -> Data {
        let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize
        guard let size, size <= 16_000_000 else { throw FolderSyncError.invalidFile }
        return try Data(contentsOf: url)
    }

    private func decode(_ contents: Data) throws -> JournalFile {
        guard let file = try? JSONDecoder().decode(JournalFile.self, from: contents),
              (1...JournalFile.currentVersion).contains(file.version),
              file.data.entries.allSatisfy({ entry in
                  let limit = entry.importedDetails == nil ? 999_999_999 : FinanceHistoryArchive.maximumCents
                  return (1...limit).contains(entry.cents) && entry.hasValidAccountTransfer
              }),
              file.data.monthlyBudgets?.values.allSatisfy({ (1...999_999_999).contains($0) }) != false,
              file.data.recurringPayments?.allSatisfy(\.isValid) != false,
              file.data.categoryLimits?.allSatisfy({ (1...999_999_999).contains($0.cents) }) != false,
              file.data.accounts?.allSatisfy(\.isValid) != false,
              file.data.accountRemovals?.allSatisfy({ key, removal in
                  UUID(uuidString: key).map { $0.uuidString == key && $0 != removal.replacementID } == true
              }) != false,
              file.data.events.allSatisfy({ $0.reminderMinutes.map { (0...1440).contains($0) } ?? true }),
              file.data.events.allSatisfy({ $0.recurrence?.weekdays?.allSatisfy { (1...7).contains($0) } ?? true }) else {
            throw FolderSyncError.invalidFile
        }
        return file
    }

    /// Writes the journal and returns the fingerprint of the written bytes.
    private func write(_ data: FamilyData, id: UUID, to url: URL) throws -> String {
        let bytes = try JSONEncoder().encode(JournalFile(version: JournalFile.writeVersion(for: data), id: id, data: data))
        guard bytes.count <= 16_000_000 else { throw FolderSyncError.invalidFile }
        try bytes.write(to: url, options: .atomic)
        return Self.fingerprint(bytes)
    }

    nonisolated static func journalFits(_ data: FamilyData) throws -> Bool {
        let file = JournalFile(version: JournalFile.writeVersion(for: data), id: UUID(), data: data)
        return try JSONEncoder().encode(file).count <= 16_000_000
    }

    private static func fingerprint(_ bytes: Data) -> String {
        SHA256.hash(data: bytes).description
    }
}
