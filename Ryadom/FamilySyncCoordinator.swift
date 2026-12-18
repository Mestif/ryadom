import SwiftUI
import UIKit
import UniformTypeIdentifiers

@MainActor @Observable
final class FamilySyncCoordinator {
    static let shared = ProcessInfo.processInfo.arguments.contains("-ryadom-ui-testing")
        // UI tests never connect to a real family folder.
        ? FamilySyncCoordinator.forUITests()
        : FamilySyncCoordinator()
    private static let key = "ryadom.syncFolder"
    private let engine = FolderSync()
    private let defaults: UserDefaults

    private(set) var connection: FolderConnection? {
        didSet {
            if let connection, let bytes = try? JSONEncoder().encode(connection) {
                defaults.set(bytes, forKey: Self.key)
            } else {
                defaults.removeObject(forKey: Self.key)
            }
        }
    }

    private(set) var busy = false
    private(set) var problem: LocalizedStringKey?
    /// What the last pull to refresh could not do; the pages show it as a quiet line until a later exchange works.
    private(set) var refreshProblem: LocalizedStringKey?
    private var syncedRevision: Int?
    @ObservationIgnored private var foreground: ForegroundSync?

    private struct ForegroundSync {
        let id = UUID()
        let bookmark: Data
        let requests: AsyncStream<Void>.Continuation
        let presenter: FamilyJournalPresenter?
    }

    /// `connection` stands in for a saved folder in tests.
    init(defaults: UserDefaults = .standard, connection: FolderConnection? = nil) {
        self.defaults = defaults
        self.connection = connection ?? defaults.data(forKey: Self.key)
            .flatMap { try? JSONDecoder().decode(FolderConnection.self, from: $0) }
    }

    /// `-ryadom-ui-conflicts` shows a folder with two copies left for recovery; its bookmark leads nowhere.
    private static func forUITests() -> FamilySyncCoordinator {
        let coordinator = FamilySyncCoordinator(defaults: UserDefaults(suiteName: "ryadom-ui-\(UUID().uuidString)") ?? .standard)
        if ProcessInfo.processInfo.arguments.contains("-ryadom-ui-conflicts") {
            coordinator.connection = FolderConnection(
                name: "Ryadom", bookmark: Data(), journalID: UUID(), lastSync: .now, unmergedConflicts: ["first", "second"]
            )
        }
        return coordinator
    }

    var unmergedConflictCount: Int { connection?.unmergedConflicts?.count ?? 0 }

    func copyUnmergedConflicts() async -> [URL]? {
        guard let connection, !busy else { return nil }
        busy = true
        defer { busy = false }
        do {
            let copies = try await engine.copyUnmergedConflicts(connection)
            guard !copies.isEmpty else {
                problem = "Копии уже удалены или ещё не загружены из iCloud."
                return nil
            }
            return copies
        } catch {
            problem = "Не удалось скопировать копии. Проверьте подключение к папке."
            return nil
        }
    }

    func discardUnmergedConflicts() async {
        guard let connection, !busy else { return }
        busy = true
        defer { busy = false }
        do {
            let updated = try await engine.discardUnmergedConflicts(connection)
            self.connection = updated
            problem = updated.unmergedConflicts == nil ? nil : "Часть копий удалить не удалось. Попробуйте ещё раз позже."
        } catch {
            problem = "Не удалось удалить копии. Проверьте подключение к папке."
        }
    }

    func connect(to url: URL, create: Bool, store: FamilyStore) async {
        guard !busy, connection == nil else { return }
        busy = true
        problem = nil
        defer { busy = false }
        do {
            let connected = try await engine.connect(to: url, create: create)
            if create { store.prepareNewFamilyCategories() }
            connection = connected
        } catch {
            problem = "Не удалось подключить папку. Выберите её ещё раз."
        }
    }

    func iCloudDriveAvailable() async -> Bool {
        if FileManager.default.ubiquityIdentityToken != nil { return true }
        guard let connection else { return false }
        return await engine.isConnectedToICloudDrive(connection)
    }

    func disconnect() {
        guard !busy else { return }
        connection = nil
        syncedRevision = nil
        problem = nil
    }

    func invitation() async -> FamilyFolderAccess? {
        guard let connection, connection.journalID != nil, !busy else { return nil }
        busy = true
        defer { busy = false }
        do {
            let access = try await engine.prepareInvitation(to: connection)
            problem = nil
            return access
        } catch FolderSyncError.sharedFolderContainsOtherFiles {
            problem = "Для приглашений нужна отдельная папка семьи. Отключите эту папку и создайте новую."
            return nil
        } catch {
            problem = "Нет доступа к папке. Проверьте подключение и право на редактирование."
            return nil
        }
    }

    func syncEditedJournal(_ store: FamilyStore) async {
        guard syncedRevision != store.journalRevision else { return }
        if let foreground {
            foreground.requests.yield(())
            return
        }
        await synchronize(store)
    }

    /// Pull on activation, on iCloud change notifications and at least every 30 seconds in the foreground.
    func synchronizeWhileActive(_ store: FamilyStore) async {
        guard !Task.isCancelled, !store.journalNeedsRecovery, let connection else { return }
        stopForegroundSync()
        let (requests, continuation) = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))
        let presenter = try? FamilyJournalPresenter(connection: connection) { continuation.yield(()) }
        let foreground = ForegroundSync(bookmark: connection.bookmark, requests: continuation, presenter: presenter)
        self.foreground = foreground
        if let presenter { NSFileCoordinator.addFilePresenter(presenter) }
        let poll = Task {
            continuation.yield(())
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(30)) }
                catch { return }
                continuation.yield(())
            }
        }
        defer {
            poll.cancel()
            if self.foreground?.id == foreground.id { stopForegroundSync() }
        }
        for await _ in requests {
            guard !Task.isCancelled, self.connection?.bookmark == foreground.bookmark else { return }
            await synchronize(store)
        }
    }

    func stopForegroundSync() {
        guard let foreground else { return }
        self.foreground = nil
        foreground.requests.finish()
        if let presenter = foreground.presenter { NSFileCoordinator.removeFilePresenter(presenter) }
    }

    /// «Потянуть вниз»: catch up recurring payments, then ask iCloud for the latest family file, wait a little
    /// for it to download, merge it and let the screen redraw. Without a folder only the first part runs.
    func refresh(_ store: FamilyStore) async {
        if store.generateRecurringPayments() { await store.reconcileReminders() }
        guard connection != nil, !store.journalNeedsRecovery else {
            refreshProblem = nil
            return
        }
        let deadline = ContinuousClock.now + .seconds(8)
        // An exchange already under way may have started before the other phone wrote; run one more after it.
        while busy, ContinuousClock.now < deadline {
            try? await Task.sleep(for: .milliseconds(200))
        }
        while !Task.isCancelled {
            let downloading = await synchronize(store)
            guard downloading, ContinuousClock.now < deadline else { break }
            try? await Task.sleep(for: .milliseconds(700))
        }
        refreshProblem = problem
    }

    /// Returns `true` while iCloud is still downloading a newer copy, so a pull to refresh can wait for it.
    @discardableResult
    func synchronize(_ store: FamilyStore) async -> Bool {
        guard !store.journalNeedsRecovery, let connection, !busy else { return false }
        busy = true
        defer { busy = false }
        let startingData = store.data
        let startingRevision = store.journalRevision
        do {
            let outcome = try await engine.sync(
                connection,
                local: startingData,
                localChanged: syncedRevision != startingRevision,
                adoptInitialJournal: store.canAdoptFamilyJournal,
                presenter: foreground?.bookmark == connection.bookmark ? foreground?.presenter : nil
            )
            if let journal = outcome.journal {
                // The family may have edited something while the folder was being read.
                let incoming = store.journalRevision == startingRevision
                    ? journal
                    : JournalMerge.combine(local: store.data.matchingExpenseCategoryCatalog(of: journal), remote: journal)
                if store.data != incoming { await store.applySyncedData(incoming) }
                if store.data == journal { syncedRevision = store.journalRevision }
            } else if store.journalRevision == startingRevision {
                syncedRevision = startingRevision
            }
            self.connection = outcome.connection
            problem = nil
            refreshProblem = nil
        } catch FolderSyncError.invalidFile {
            problem = "Файл журнала повреждён или создан другой версией приложения."
        } catch FolderSyncError.remoteChanged {
            problem = "Файл журнала изменился. Повторите синхронизацию или подключите папку заново."
        } catch FolderSyncError.waitingForDownload {
            problem = "Ждём, пока iCloud загрузит семейный журнал."
            return true
        } catch FolderSyncError.waitingForJournal {
            problem = "Ждём, пока iCloud загрузит семейный журнал."
        } catch {
            problem = "Обмен с папкой пока недоступен. Проверьте подключение и право на редактирование."
        }
        return false
    }
}

struct FolderInvitationSheet: UIViewControllerRepresentable {
    let access: FamilyFolderAccess

    func makeUIViewController(context: Context) -> UIActivityViewController {
        let provider = NSItemProvider()
        provider.suggestedName = access.folder.lastPathComponent
        provider.registerFileRepresentation(for: .folder, visibility: .all, openInPlace: true) { [access] completion in
            completion(access.folder, true, nil)
            return nil
        }
        let configuration = UIActivityItemsConfiguration(itemProviders: [provider])
        if #available(iOS 18, *) {
            configuration.perItemMetadataProvider = { _, key in
                guard key == .collaborationModeRestrictions else { return nil }
                return [UIActivityViewController.CollaborationModeRestriction(disabledMode: .sendCopy)]
            }
        }
        return UIActivityViewController(activityItemsConfiguration: configuration)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

/// The system «Save to Files» window for copies of the journal.
struct ExportFilesSheet: UIViewControllerRepresentable {
    let urls: [URL]

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        UIDocumentPickerViewController(forExporting: urls, asCopy: true)
    }

    func updateUIViewController(_ controller: UIDocumentPickerViewController, context: Context) {}
}

struct ExportedCopies: Identifiable {
    let id = UUID()
    let urls: [URL]
}
