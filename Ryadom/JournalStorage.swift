import Foundation

/// Keeps the family journal in a file in Application Support.
///
/// Changes are encoded and written on a background queue shortly after they happen,
/// so typing or ticking items never waits for disk. `flush()` writes immediately.
final class JournalStorage: @unchecked Sendable {
    enum Loaded {
        case missing
        case journal(FamilyData)
        case unreadable(Data)
    }

    static var defaultURL: URL {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return support.appendingPathComponent("Ryadom", isDirectory: true)
            .appendingPathComponent("family-journal.json", isDirectory: false)
    }

    let url: URL
    private let delay: TimeInterval
    private let queue = DispatchQueue(label: "ryadom.journal-storage", qos: .utility)
    private let lock = NSLock()
    private var pending: FamilyData?
    private var scheduled = false

    init(url: URL = JournalStorage.defaultURL, delay: TimeInterval = 0.4) {
        self.url = url
        self.delay = delay
    }

    func load() -> Loaded {
        guard FileManager.default.fileExists(atPath: url.path) else { return .missing }
        guard let bytes = try? Data(contentsOf: url) else { return .unreadable(Data()) }
        guard let journal = try? JSONDecoder().decode(FamilyData.self, from: bytes) else { return .unreadable(bytes) }
        return .journal(journal)
    }

    func save(_ journal: FamilyData) {
        let shouldSchedule = lock.withLock {
            pending = journal
            defer { scheduled = true }
            return !scheduled
        }
        guard shouldSchedule else { return }
        queue.asyncAfter(deadline: .now() + delay) { [self] in _ = writePending() }
    }

    @discardableResult
    func flush() -> Bool {
        queue.sync { writePending() }
    }

    /// Writes synchronously and reports whether the file was saved.
    @discardableResult
    func write(_ journal: FamilyData) -> Bool {
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            let bytes = try JSONEncoder().encode(journal)
            try bytes.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            return true
        } catch {
            return false
        }
    }

    private func writePending() -> Bool {
        let snapshot: FamilyData? = lock.withLock {
            defer {
                pending = nil
                scheduled = false
            }
            return pending
        }
        guard let snapshot, !write(snapshot) else { return true }
        // Keep the unsaved journal for the next attempt unless a newer one arrived.
        lock.withLock { if pending == nil { pending = snapshot } }
        return false
    }
}
