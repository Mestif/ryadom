import AppIntents
import Foundation
import OSLog

@MainActor
final class ExpenseOpenRequest {
    static let shared = ExpenseOpenRequest()
    private init() {}
    var pending = false

    static let notification = Notification.Name("ryadom.open-expense")
    nonisolated static let url = URL(string: "ryadom://expense")!

    func request() {
        pending = true
        NotificationCenter.default.post(name: Self.notification, object: nil)
    }
}

enum QuickDestination: String, AppEnum {
    case expense
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Экран «Рядом»"
    static let caseDisplayRepresentations: [Self: DisplayRepresentation] = [.expense: "Расход"]
}

struct OpenExpenseIntent: OpenIntent {
    static let title: LocalizedStringResource = "Расход"
    static var openAppWhenRun: Bool { true }

    @Parameter(title: "Экран", default: .expense)
    var target: QuickDestination

    @MainActor
    func perform() async throws -> some IntentResult {
        ExpenseOpenRequest.shared.request()
        return .result()
    }
}

enum QuickJournal {
    struct Shopping: Codable, Equatable {
        struct Item: Codable, Identifiable, Equatable {
            let id: UUID
            let name: String
        }
        let id: UUID
        let name: String
        let icon: String
        var items: [Item]
    }

    struct Command: Codable {
        enum Edit: Codable {
            case check(list: UUID, item: UUID)
            case payment(merchant: String, cents: Int64, currency: String, date: Date)
            /// «Выполнено» in the widget «Напоминания»: the record and the time it was about.
            case completeReminder(event: UUID, occurrence: Date)
        }

        let edit: Edit
        let date: Date
    }

    static let widgetKind = "RyadomShoppingList"
    private static let group = "group.com.mestif.ryadom"

    /// Where the app and the widgets share files. Nil when the signed app lacks the App Group entitlement.
    static var directory: URL? {
        let url = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)
        _ = containerReported
        return url
    }

    /// Diagnostics for the widgets' shared files: `log stream` or `devicectl … --console` with `OS_ACTIVITY_DT_MODE=enable`.
    static let log = Logger(subsystem: "com.mestif.ryadom", category: "widgets")

    /// Once per process: where the shared container is and what is in it.
    private static let containerReported: Void = {
        guard let url = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group) else {
            log.error("No App Group container for \(group, privacy: .public): the widgets get no data")
            return
        }
        let files = (try? FileManager.default.contentsOfDirectory(atPath: url.path)) ?? []
        log.notice("App Group container \(url.path, privacy: .public): \(files.sorted().joined(separator: ", "), privacy: .public)")
    }()

    /// Writes a shared file and logs the outcome, so a failed write is not lost in `try?`.
    static func write(_ data: Data, to url: URL) throws {
        do {
            try data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            log.notice("Wrote \(url.path, privacy: .public)")
        } catch {
            log.error("Could not write \(url.path, privacy: .public): \(error.localizedDescription, privacy: .public)")
            throw error
        }
    }

    private static var commandDirectory: URL? {
        directory?.appendingPathComponent("quick-journal-edits", isDirectory: true)
    }

    static func enqueue(_ edit: Command.Edit) throws {
        guard let commandDirectory else { throw Failure.unavailable }
        try FileManager.default.createDirectory(at: commandDirectory, withIntermediateDirectories: true)
        let url = commandDirectory.appendingPathComponent(UUID().uuidString).appendingPathExtension("json")
        try JSONEncoder().encode(Command(edit: edit, date: .now)).write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    static func commands() -> [(URL, Command)] {
        guard let commandDirectory,
              let urls = try? FileManager.default.contentsOfDirectory(at: commandDirectory, includingPropertiesForKeys: nil)
        else { return [] }
        return urls.filter { $0.pathExtension == "json" }.compactMap { url in
            guard let data = try? Data(contentsOf: url),
                  let command = try? JSONDecoder().decode(Command.self, from: data)
            else { return nil }
            return (url, command)
        }.sorted { $0.1.date < $1.1.date }
    }

    static func snapshot() -> [Shopping]? {
        guard let url = directory?.appendingPathComponent("shopping-widget.json"),
              let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode([Shopping].self, from: data)
    }

    static func publish(_ snapshot: [Shopping]) throws -> Bool {
        guard let url = directory?.appendingPathComponent("shopping-widget.json") else { return false }
        guard snapshot != self.snapshot() else { return false }
        try write(JSONEncoder().encode(snapshot), to: url)
        return true
    }

    enum Failure: LocalizedError {
        case unavailable
        var errorDescription: String? { String(localized: "Не удалось записать изменение. Попробуйте ещё раз.") }
    }
}

struct CheckShoppingItemIntent: AppIntent {
    static let title: LocalizedStringResource = "Отметить покупку"
    static var isDiscoverable: Bool { false }

    @Parameter(title: "Список") var listID: String
    @Parameter(title: "Покупка") var itemID: String

    init() {}
    init(listID: UUID, itemID: UUID) {
        self.listID = listID.uuidString
        self.itemID = itemID.uuidString
    }

    func perform() async throws -> some IntentResult {
        guard let list = UUID(uuidString: listID), let item = UUID(uuidString: itemID) else {
            throw QuickJournal.Failure.unavailable
        }
        try QuickJournal.enqueue(.check(list: list, item: item))
        return .result()
    }
}
