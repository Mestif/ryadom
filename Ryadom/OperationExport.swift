import SwiftUI
import UniformTypeIdentifiers

/// Which operations go into the file.
enum ExportPeriod: String, CaseIterable, Identifiable {
    case thisMonth, lastMonth, thisYear, all, custom

    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .thisMonth: "Этот месяц"
        case .lastMonth: "Прошлый месяц"
        case .thisYear: "Этот год"
        case .all: "Вся история"
        case .custom: "Свой период"
        }
    }

    /// `nil` is the whole history. A custom range takes whole days, both ends included.
    func interval(now: Date = .now, from: Date, to: Date, calendar: Calendar = .current) -> DateInterval? {
        switch self {
        case .thisMonth:
            return calendar.dateInterval(of: .month, for: now)
        case .lastMonth:
            let start = calendar.dateInterval(of: .month, for: now)?.start ?? now
            return calendar.dateInterval(of: .month, for: start.addingTimeInterval(-1))
        case .thisYear:
            return calendar.dateInterval(of: .year, for: now)
        case .all:
            return nil
        case .custom:
            let first = calendar.startOfDay(for: min(from, to))
            let last = calendar.startOfDay(for: max(from, to))
            let end = calendar.date(byAdding: .day, value: 1, to: last) ?? last
            return DateInterval(start: first, end: end)
        }
    }

    /// `Рядом-2026-12.csv`, `Рядом-2026.csv`, `Рядом-вся-история.csv`, `Рядом-2026-11-01–2026-12-03.csv`.
    func fileName(now: Date = .now, from: Date, to: Date, calendar: Calendar = .current) -> String {
        let interval = interval(now: now, from: from, to: to, calendar: calendar)
        func day(_ date: Date, _ format: String) -> String {
            posixFormatter(format, calendar).string(from: date)
        }
        let period: String
        switch self {
        case .thisMonth, .lastMonth:
            period = day(interval?.start ?? now, "yyyy-MM")
        case .thisYear:
            period = day(interval?.start ?? now, "yyyy")
        case .all:
            period = String(localized: "вся-история")
        case .custom:
            let start = interval?.start ?? now
            let last = interval.map { $0.end.addingTimeInterval(-1) } ?? now
            period = "\(day(start, "yyyy-MM-dd"))–\(day(last, "yyyy-MM-dd"))"
        }
        return "\(String(localized: "Рядом"))-\(period).csv"
    }
}

/// Operations as CSV that Excel and Numbers open in Russian without the import wizard: UTF-8 with BOM, «;» between
/// columns and a comma before kopecks. The «ID» column lets «Импорт операций» recognise the file later, so importing it
/// again adds nothing. «Скрывать суммы» does not apply: the family exports its own data inside the app.
enum OperationExport {
    static func csv(_ entries: [LedgerEntry], store: FamilyStore, calendar: Calendar = .current) -> Data {
        let main = store.currency
        let directory = AccountDirectory(store.accounts)
        let includeReceivingSide = entries.contains { entry in
            entry.transfer != nil || (store.usesAccounts && entry.kind == .transfer && entry.importedDetails?.destinationAccount != nil)
        }
        var lines = [[
            String(localized: "Дата"), String(localized: "Тип операции"), String(localized: "Сумма"), String(localized: "Валюта"),
            String(localized: "Сумма в \(main.rawValue)"), String(localized: "Категория"), String(localized: "Комментарий"),
            String(localized: "Счёт"), String(localized: "Автор"), "ID"
        ]]
        if includeReceivingSide {
            lines[0] += [String(localized: "Счёт получателя"), String(localized: "Сумма зачисления"), String(localized: "Валюта зачисления")]
        }
        let withTime = posixFormatter("dd.MM.yyyy HH:mm", calendar)
        let dayOnly = posixFormatter("dd.MM.yyyy", calendar)
        for entry in entries.sorted(by: { $0.date < $1.date }) {
            let date = entry.importedDetails?.dateOnly == true ? dayOnly.string(from: entry.date) : withTime.string(from: entry.date)
            let includeAccount = store.usesAccounts || entry.transfer != nil
            let source = includeAccount ? entry.accountID.flatMap { directory.byID[$0]?.title } : nil
            var row = [
                date,
                kindTitle(entry.kind),
                amount(entry.cents),
                entry.displayCurrency.rawValue,
                store.amountInPrimaryCurrency(for: entry).map(amount) ?? "",
                text(store.category(for: entry.categoryID).title),
                text(entry.note),
                text(source ?? entry.importedDetails?.account ?? ""),
                text(store.authorName(entry.authorID) ?? ""),
                entry.id.uuidString
            ]
            if includeReceivingSide {
                let transfer = includeAccount ? entry.transfer : nil
                let destination = transfer.flatMap { directory.byID[$0.destinationID]?.title }
                let details = entry.kind == .transfer ? entry.importedDetails : nil
                row += [
                    text(destination ?? details?.destinationAccount ?? ""),
                    (transfer?.cents ?? details?.destinationCents).map(amount) ?? "",
                    (transfer?.currency ?? details?.destinationCurrency)?.rawValue ?? ""
                ]
            }
            lines.append(row)
        }
        let body = lines.map { $0.map(field).joined(separator: ";") }.joined(separator: "\r\n") + "\r\n"
        return Data([0xEF, 0xBB, 0xBF]) + Data(body.utf8)
    }

    /// `1234,56`: no grouping, so spreadsheets read it as a number.
    static func amount(_ cents: Int64) -> String {
        let value = abs(cents)
        return "\(cents < 0 ? "-" : "")\(value / 100),\(String(format: "%02lld", value % 100))"
    }

    static func kindTitle(_ kind: EntryKind) -> String {
        switch kind {
        case .expense: String(localized: "Расход")
        case .income: String(localized: "Доход")
        case .transfer: String(localized: "Перевод")
        }
    }

    /// Text that starts like a formula gets an apostrophe, so a spreadsheet shows it instead of running it.
    /// «Импорт операций» drops the apostrophe again for files with the «ID» column.
    private static func text(_ value: String) -> String {
        guard let first = value.first, "=+-@".contains(first) else { return value }
        return "'" + value
    }

    private static func field(_ value: String) -> String {
        // `\r\n` is one Character, so line breaks are found by `isNewline`.
        guard value.contains(where: { $0 == ";" || $0 == "\"" || $0.isNewline }) else { return value }
        return "\"" + value.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }
}

/// Fixed digits whatever the iPhone language: `03.12.2026`, `2026-12`.
private func posixFormatter(_ format: String, _ calendar: Calendar) -> DateFormatter {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.calendar = calendar
    formatter.timeZone = calendar.timeZone
    formatter.dateFormat = format
    return formatter
}

/// The CSV handed to «Сохранить в Файлы».
struct CSVDocument: FileDocument {
    static let readableContentTypes: [UTType] = [.commaSeparatedText]
    var data: Data

    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

/// The CSV handed to the share sheet as a file with its own name.
struct ExportedCSV: Transferable {
    let name: String
    let data: Data

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .commaSeparatedText) { file in
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent("export", isDirectory: true)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let url = folder.appendingPathComponent(file.name)
            try file.data.write(to: url, options: .atomic)
            return SentTransferredFile(url)
        }
    }
}

/// Settings → «Экспорт CSV»: a period, how many operations it holds, then «Сохранить в Файлы» or «Отправить».
struct OperationExportPage: View {
    @Environment(FamilyStore.self) private var store
    @Environment(\.appPalette) private var palette
    @State private var period = ExportPeriod.thisMonth
    @State private var from = Calendar.current.date(byAdding: .month, value: -1, to: .now) ?? .now
    @State private var to = Date.now
    @State private var prepared: ExportedCSV?
    @State private var count = 0
    @State private var saving = false
    @State private var saved: Bool?

    var body: some View {
        Form {
            Section {
                Picker("Период", selection: $period) {
                    ForEach(ExportPeriod.allCases) { option in
                        Text(option.title).tag(option)
                            .accessibilityIdentifier("export-period-\(option.id)")
                    }
                }
                .pickerStyle(.inline)
                .labelsHidden()
                if period == .custom {
                    DatePicker("С", selection: $from, displayedComponents: .date)
                        .accessibilityIdentifier("export-from")
                    DatePicker("По", selection: $to, displayedComponents: .date)
                        .accessibilityIdentifier("export-to")
                }
            } header: {
                Text("Период")
            }

            Section {
                LabeledContent("Операций", value: count.formatted())
                    .accessibilityIdentifier("export-count")
                if let prepared {
                    LabeledContent("Файл", value: prepared.name)
                }
                Button {
                    saved = nil
                    saving = true
                } label: {
                    Label("Сохранить в Файлы", systemImage: "folder")
                }
                .disabled(prepared == nil)
                .accessibilityIdentifier("export-save")
                if let prepared {
                    ShareLink(item: prepared, preview: SharePreview(prepared.name)) {
                        Label("Отправить", systemImage: "square.and.arrow.up")
                    }
                    .accessibilityIdentifier("export-share")
                }
                if let saved {
                    Label(saved ? LocalizedStringKey("Файл сохранён") : LocalizedStringKey("Не удалось сохранить файл"),
                          systemImage: saved ? "checkmark.circle" : "exclamationmark.triangle")
                        .foregroundStyle(saved ? palette.ink : palette.warning)
                        .accessibilityIdentifier("export-result")
                }
            } footer: {
                Text("Для Excel и Numbers: разделитель «;», дробная часть через запятую, кодировка UTF-8. Файл можно снова загрузить в «Импорт операций»: уже внесённые операции не задвоятся.")
            }
        }
        .scrollContentBackground(.hidden)
        .background(palette.paper.ignoresSafeArea())
        .navigationTitle("Экспорт CSV")
        .navigationBarTitleDisplayMode(.inline)
        .tint(palette.action)
        .task(id: "\(period.id)|\(from.timeIntervalSince1970)|\(to.timeIntervalSince1970)|\(store.entries.count)") {
            prepare()
        }
        .fileExporter(
            isPresented: $saving,
            document: CSVDocument(data: prepared?.data ?? Data()),
            contentType: .commaSeparatedText,
            defaultFilename: prepared.map { ($0.name as NSString).deletingPathExtension }
        ) { result in
            switch result {
            case .success: saved = true
            case .failure(let error): saved = (error as? CocoaError)?.code == .userCancelled ? nil : false
            }
        }
    }

    private func prepare() {
        let interval = period.interval(from: from, to: to)
        let entries = store.entries.filter { entry in
            interval.map { entry.date >= $0.start && entry.date < $0.end } ?? true
        }
        count = entries.count
        prepared = entries.isEmpty ? nil : ExportedCSV(
            name: period.fileName(from: from, to: to),
            data: OperationExport.csv(entries, store: store)
        )
    }
}
