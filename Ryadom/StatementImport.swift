import CryptoKit
import Foundation
import PDFKit

/// A table read from a bank statement or another app's export: CSV as is, PDF line by line.
struct StatementTable: Equatable {
    enum Source: Equatable { case csv, pdf }

    var source: Source
    var headers: [String]
    var rows: [[String]]
    var declaredAccount: String?

    /// The first non-empty value of a column, shown next to its name when choosing columns.
    func sample(_ column: Int) -> String? {
        rows.lazy.compactMap { $0.indices.contains(column) ? $0[column] : nil }.first { !$0.isEmpty }
    }
}

enum StatementReadError: Error {
    case unreadable, noTable, noTextInPDF, tooLarge
}

/// Which column holds what. `nil` means the file has no such column.
struct StatementMapping: Equatable {
    var date: Int?
    var time: Int?
    var amount: Int?
    var expense: Int?
    var income: Int?
    var kind: Int?
    var currency: Int?
    var description: Int?
    var category: Int?
    var account: Int?
    var destinationAccount: Int?
    var destinationAmount: Int?
    var destinationCurrency: Int?
    /// «ID» of the app's own export: such a row keeps the ID of its record, so importing the file again adds nothing.
    var id: Int?

    /// Separate «списание» and «зачисление» columns decide the kind by themselves.
    var usesSplitAmounts: Bool { expense != nil || income != nil }
}

/// How a single amount column tells expenses from income.
enum StatementSignRule: String, CaseIterable, Identifiable {
    case minusIsExpense, allExpenses, plusIsExpense
    var id: String { rawValue }
}

/// One operation ready to be added to the journal.
struct StatementOperation: Identifiable, Equatable {
    let id: UUID
    let kind: EntryKind
    let cents: Int64
    let currency: Currency
    let date: Date
    let note: String
    /// The category named in the file, if it has such a column.
    let category: String?
    let details: ImportedFinanceDetails
    var legacyID: UUID?
}

/// Operations that are new to the journal, and how many were left out.
struct StatementImportPreview: Equatable {
    var new: [StatementOperation] = []
    var alreadyAdded = 0
    var similar = 0
    var unresolvedTransfers = 0
}

struct StatementParseResult: Equatable {
    var operations: [StatementOperation] = []
    /// Rows that look like operations but have no readable date or amount.
    var skipped = 0
    /// Rows in a currency the app does not keep.
    var unknownCurrency = 0
}

enum StatementReader {
    static let sizeLimit = 16_000_000

    static func read(_ data: Data, pdf: Bool) throws -> StatementTable {
        guard data.count <= sizeLimit else { throw StatementReadError.tooLarge }
        if pdf {
            guard let document = PDFDocument(data: data) else { throw StatementReadError.unreadable }
            return try table(fromPDF: document)
        }
        guard let text = text(from: data) else { throw StatementReadError.unreadable }
        return try table(fromCSV: text)
    }

    // MARK: CSV

    /// UTF-8 (with or without BOM), UTF-16 with BOM, otherwise Windows-1251, which Belarusian and Russian banks still use.
    static func text(from data: Data) -> String? {
        if data.starts(with: [0xEF, 0xBB, 0xBF]) { return String(data: data.dropFirst(3), encoding: .utf8) }
        if data.starts(with: [0xFF, 0xFE]) || data.starts(with: [0xFE, 0xFF]) { return String(data: data, encoding: .utf16) }
        return String(data: data, encoding: .utf8) ?? String(data: data, encoding: .windowsCP1251)
    }

    static func table(fromCSV text: String) throws -> StatementTable {
        let delimiter = delimiter(in: text)
        let records = records(text, delimiter: delimiter)
        let width = modalWidth(records)
        guard width >= 2 else { throw StatementReadError.noTable }
        // Statements often start with the account and the period before the table header,
        // so the header is the last row of names before the first row with a date and an amount.
        let firstData = records.firstIndex(where: isOperation) ?? records.count
        let headerIndex = records[..<firstData].lastIndex { $0.count >= max(2, width - 1) && isHeader($0) }
        let headers: [String]
        let body: ArraySlice<[String]>
        if let headerIndex {
            headers = records[headerIndex]
            body = records[(headerIndex + 1)...]
        } else {
            headers = (1...width).map { String(localized: "Столбец \($0)") }
            body = records[...]
        }
        let rows = body
            .filter { $0.count >= 2 }
            .map { row in Array(row.prefix(headers.count)) + Array(repeating: "", count: max(0, headers.count - row.count)) }
        guard !rows.isEmpty else { throw StatementReadError.noTable }
        let declaredAccount = records.prefix(min(headerIndex ?? firstData, 32)).lazy.compactMap { row -> String? in
            guard let first = row.first else { return nil }
            if StatementParser.isAccountHeader(first), row.count > 1, !row[1].cleaned.isEmpty { return row[1].cleaned }
            return accountLabel(in: first)
        }.first
        return StatementTable(source: .csv, headers: headers.map(\.cleaned), rows: rows, declaredAccount: declaredAccount)
    }

    /// The delimiter that splits the most lines into the same number of fields.
    static func delimiter(in text: String) -> Character {
        let probe = String(text.prefix(64_000))
        var best: (delimiter: Character, score: Int) = (",", -1)
        for candidate: Character in [";", ",", "\t", "|"] {
            let rows = records(probe, delimiter: candidate)
            let width = modalWidth(rows)
            guard width >= 2 else { continue }
            let score = rows.count { $0.count == width } * 100 + width
            if score > best.score { best = (candidate, score) }
        }
        return best.delimiter
    }

    /// RFC 4180 records: quoted fields may hold the delimiter, line breaks and doubled quotes.
    static func records(_ text: String, delimiter: Character) -> [[String]] {
        var rows: [[String]] = []
        var row: [String] = []
        var field = ""
        var quoted = false
        var startOfField = true
        var characters = text.makeIterator()
        var pending: Character?
        while let character = pending ?? characters.next() {
            pending = nil
            if quoted {
                if character == "\"" {
                    if let next = characters.next() {
                        if next == "\"" { field.append("\"") } else { quoted = false; pending = next }
                    } else {
                        quoted = false
                    }
                } else {
                    field.append(character)
                }
                continue
            }
            if character == "\"" && startOfField {
                quoted = true
                startOfField = false
            } else if character == delimiter {
                row.append(field)
                field = ""
                startOfField = true
            } else if character.isNewline {
                row.append(field)
                rows.append(row)
                row = []
                field = ""
                startOfField = true
            } else {
                field.append(character)
                startOfField = false
            }
        }
        if !field.isEmpty || !row.isEmpty {
            row.append(field)
            rows.append(row)
        }
        return rows
            .map { $0.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) } }
            .filter { !$0.allSatisfy(\.isEmpty) }
    }

    private static func modalWidth(_ rows: [[String]]) -> Int {
        let counts = Dictionary(grouping: rows.map(\.count).filter { $0 >= 2 }, by: { $0 }).mapValues(\.count)
        return counts.max { $0.value == $1.value ? $0.key < $1.key : $0.value < $1.value }?.key ?? 0
    }

    private static func isOperation(_ row: [String]) -> Bool {
        row.contains { StatementParser.dateParts($0) != nil }
            && row.contains { StatementParser.dateParts($0) == nil && StatementParser.amount($0) != nil }
    }

    /// A header names its columns: mostly words, no dates or amounts.
    private static func isHeader(_ row: [String]) -> Bool {
        let filled = row.filter { !$0.isEmpty }
        guard filled.count >= 2, filled.count * 2 >= row.count else { return false }
        return filled.allSatisfy { cell in
            StatementParser.dateParts(cell) == nil
                && StatementParser.amount(cell) == nil
                && cell.contains { $0.isLetter }
        }
    }

    // MARK: PDF

    static func table(fromPDF document: PDFDocument) throws -> StatementTable {
        var lines: [String] = []
        for index in 0..<document.pageCount {
            guard let text = document.page(at: index)?.string else { continue }
            lines += text.components(separatedBy: .newlines)
        }
        let cleaned = lines.map(\.cleaned).filter { !$0.isEmpty }
        guard !cleaned.isEmpty else { throw StatementReadError.noTextInPDF }
        return try table(fromLines: cleaned)
    }

    /// Statement lines that start with a date and carry at least one amount become rows.
    /// A line without a date or amount right after a row continues its description.
    static func table(fromLines lines: [String]) throws -> StatementTable {
        struct Row {
            var date: String
            var description: String
            var amounts: [String]
            var currency: String
            var continuations = 0
        }
        var rows: [Row] = []
        var waiting: Row?
        // Only the lines right under an operation continue its description, not page footers or repeated headers.
        var continues = false
        for line in lines {
            if isServiceLine(line) {
                waiting = nil
                continues = false
                continue
            }
            let parts = StatementParser.lineParts(line)
            if let date = parts.date {
                let row = Row(date: date, description: parts.rest, amounts: parts.amounts, currency: parts.currency ?? "")
                if row.amounts.isEmpty {
                    waiting = row
                    continues = false
                } else {
                    rows.append(row)
                    waiting = nil
                    continues = true
                }
            } else if !parts.amounts.isEmpty, var row = waiting {
                // The date and the amounts of one operation can sit on neighbouring lines.
                row.amounts = parts.amounts
                if row.currency.isEmpty { row.currency = parts.currency ?? "" }
                if !parts.rest.isEmpty { row.description += " " + parts.rest }
                rows.append(row)
                waiting = nil
                continues = true
            } else if continues, parts.amounts.isEmpty, !parts.rest.isEmpty, var last = rows.last, last.continuations < 2 {
                last.description += " " + parts.rest
                last.continuations += 1
                rows[rows.count - 1] = last
            } else {
                waiting = nil
                continues = false
            }
        }
        guard !rows.isEmpty else { throw StatementReadError.noTable }
        let width = min(rows.map(\.amounts.count).max() ?? 1, 4)
        let amountHeaders = width == 1
            ? [String(localized: "Сумма")]
            : (1...width).map { String(localized: "Сумма \($0)") }
        let headers = [String(localized: "Дата"), String(localized: "Описание")] + amountHeaders + [String(localized: "Валюта")]
        let table = rows.map { row in
            [row.date, row.description.cleaned]
                + (0..<width).map { row.amounts.indices.contains($0) ? row.amounts[$0] : "" }
                + [row.currency]
        }
        let preamble = lines.prefix(32).prefix { line in
            let parts = StatementParser.lineParts(line)
            return parts.date == nil || parts.amounts.isEmpty
        }
        return StatementTable(source: .pdf, headers: headers, rows: table,
                              declaredAccount: preamble.lazy.compactMap(accountLabel(in:)).first)
    }

    private static func accountLabel(in line: String) -> String? {
        let parts = line.split(separator: ":", maxSplits: 1).map { String($0).cleaned }
        guard parts.count == 2, StatementParser.isAccountHeader(parts[0]), !parts[1].isEmpty else { return nil }
        return parts[1]
    }
}

extension StatementReader {
    /// Page numbers and the table header that PDF statements repeat on every page.
    static func isServiceLine(_ line: String) -> Bool {
        let text = line.lowercased()
        let page = ["страниц", "стр.", "page", "лист", "старонк"].contains(where: text.contains) && text.contains(where: \.isNumber)
        let header = ["дата", "date"].contains(where: text.contains) && ["сумм", "amount", "описан", "description"].contains(where: text.contains)
            && StatementParser.dateParts(line) == nil
        return page && text.count < 40 || header
    }
}

enum StatementParser {
    static let maximumCents: Int64 = 1_000_000_000_000

    // MARK: Columns

    static func isAccountHeader(_ name: String) -> Bool {
        let name = name.cleaned.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
        return ["счет", "номер счета", "счет списания", "account", "account number", "source account", "bank account",
                "cuenta", "numero de cuenta", "cuenta de origen"].contains(name)
    }

    static func guessMapping(_ table: StatementTable) -> StatementMapping {
        if table.source == .pdf {
            return StatementMapping(date: 0, amount: 2, currency: table.headers.count - 1, description: 1)
        }
        let names = table.headers.map { $0.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: appLocale) }
        func find(_ words: [String], excluding: [String] = [], prefer: [String] = [], ignoring: Set<Int> = []) -> Int? {
            let matches = names.indices.filter { index in
                !ignoring.contains(index) && words.contains { names[index].contains($0) } && !excluding.contains { names[index].contains($0) }
            }
            return matches.first { index in prefer.contains { names[index].contains($0) } } ?? matches.first
        }
        var mapping = StatementMapping()
        mapping.account = names.firstIndex(where: isAccountHeader)
        mapping.destinationAccount = find(["счет получателя", "счет зачисления", "destination account", "to account", "cuenta de destino"])
        mapping.destinationAmount = find(["сумма зачисления", "destination amount", "amount received", "importe recibido"])
        mapping.destinationCurrency = find(["валюта зачисления", "destination currency", "currency received", "moneda recibida"])
        let accountColumns = Set([mapping.account, mapping.destinationAccount, mapping.destinationAmount, mapping.destinationCurrency].compactMap { $0 })
        mapping.date = find(["дата", "date", "дзень", "день", "fecha"], prefer: ["операц", "транзакц", "соверш", "transaction"])
        mapping.time = find(["время", "time", "час"], excluding: ["дата", "date"])
        let balance = ["остаток", "баланс", "balance", "комисс", "fee"]
        mapping.expense = find(["расход", "списан", "debit", "withdraw", "outflow", "дебет", "money out"], excluding: balance + ["тип", "type", "tipo"], ignoring: accountColumns)
        mapping.income = find(["приход", "зачисл", "поступ", "credit", "deposit", "inflow", "кредит", "money in"], excluding: balance + ["тип", "type", "tipo"], ignoring: accountColumns)
        if mapping.expense == nil || mapping.income == nil {
            mapping.expense = nil
            mapping.income = nil
            mapping.amount = find(["сумма", "amount", "sum", "сума", "value", "importe"], excluding: balance,
                                  prefer: ["счет", "account", "учет"], ignoring: accountColumns)
        }
        mapping.kind = find(["тип", "type", "направлен", "вид операц", "tipo"])
        let currencies = names.indices.filter { index in
            !accountColumns.contains(index) && ["валют", "currency", "вал.", "ccy", "moneda"].contains { names[index].contains($0) }
        }
        if let amount = mapping.amount {
            // The currency column right after the chosen amount belongs to it.
            mapping.currency = currencies.first { $0 == amount + 1 } ?? currencies.first { names[$0].contains("счет") || names[$0].contains("account") } ?? currencies.first
        } else {
            mapping.currency = currencies.first
        }
        mapping.description = find(["описание", "назначение", "комментар", "примечан", "детали", "получатель", "контрагент", "место", "торгов", "merchant", "description", "details", "payee", "memo", "note", "narrative", "name", "название", "апісанне", "comentario"], ignoring: accountColumns)
        mapping.category = find(["категор", "category", "катэгор", "categor"])
        mapping.id = names.firstIndex { $0 == "id" }
        return mapping
    }

    /// Mixed signs mean minus is an expense; all positive amounts are expenses unless a type column says otherwise.
    static func guessSignRule(_ table: StatementTable, _ mapping: StatementMapping) -> StatementSignRule {
        guard let column = mapping.amount else { return .minusIsExpense }
        let values = table.rows.prefix(500).compactMap { $0.indices.contains(column) ? amount($0[column]) : nil }
        let negative = values.contains { $0 < 0 }
        return negative ? .minusIsExpense : .allExpenses
    }

    // MARK: Operations

    static func operations(
        in table: StatementTable,
        mapping: StatementMapping,
        rule: StatementSignRule,
        currency fallback: Currency,
        recognizesTransfers: Bool = false,
        calendar: Calendar = .current
    ) -> StatementParseResult {
        var result = StatementParseResult()
        guard let dateColumn = mapping.date else { return result }
        let dayFirst = prefersDayFirst(table.rows.compactMap { $0.indices.contains(dateColumn) ? $0[dateColumn] : nil })
        var idCalendar = Calendar(identifier: .gregorian)
        idCalendar.timeZone = TimeZone(secondsFromGMT: 0)!
        var occurrences: [String: Int] = [:]
        var accountOccurrences: [String: Int] = [:]
        let used = Set([mapping.date, mapping.time, mapping.amount, mapping.expense, mapping.income, mapping.kind, mapping.currency,
                        mapping.description, mapping.category, mapping.id, mapping.account, mapping.destinationAccount,
                        mapping.destinationAmount, mapping.destinationCurrency].compactMap { $0 })

        for row in table.rows {
            func value(_ column: Int?) -> String {
                guard let column, row.indices.contains(column) else { return "" }
                return row[column]
            }
            // A row of the app's own export: its record's ID, transfers and text exactly as exported.
            let ownID = UUID(uuidString: value(mapping.id))
            let dateText = value(mapping.date)
            let amountText = mapping.usesSplitAmounts ? value(mapping.expense) + value(mapping.income) : value(mapping.amount)
            guard !dateText.isEmpty || !amountText.isEmpty else { continue }
            guard let parts = dateParts(dateText + " " + value(mapping.time), dayFirst: dayFirst),
                  let date = parts.date(in: calendar) else {
                // Totals and page footers have amounts but no date; only rows with a date count as skipped.
                if dateParts(dateText) != nil { result.skipped += 1 }
                continue
            }

            let hasSourceAccount = !value(mapping.account).cleaned.isEmpty || table.declaredAccount != nil
            let hasAccountPair = hasSourceAccount && !value(mapping.destinationAccount).cleaned.isEmpty
            let transfer = (ownID != nil || (recognizesTransfers && hasAccountPair))
                && ["перевод", "transfer", "transferencia"].contains(value(mapping.kind).cleaned.lowercased())
            let previousKind: EntryKind
            let decimal: Decimal
            if mapping.usesSplitAmounts {
                let out = amount(value(mapping.expense)).map { abs($0) } ?? 0
                let into = amount(value(mapping.income)).map { abs($0) } ?? 0
                if out > 0 { (previousKind, decimal) = (.expense, out) } else if into > 0 { (previousKind, decimal) = (.income, into) } else { result.skipped += 1; continue }
            } else {
                guard let signed = amount(amountText), signed != 0 else { result.skipped += 1; continue }
                previousKind = self.kind(value(mapping.kind)) ?? {
                    switch rule {
                    case .minusIsExpense: signed < 0 ? .expense : .income
                    case .allExpenses: .expense
                    case .plusIsExpense: signed > 0 ? .expense : .income
                    }
                }()
                decimal = abs(signed)
            }
            let cents = NSDecimalNumber(decimal: decimal * 100).rounding(accordingToBehavior: nil).int64Value
            guard (1...maximumCents).contains(cents) else { result.skipped += 1; continue }

            let currencyText = value(mapping.currency)
            let currency: Currency
            if !currencyText.isEmpty {
                guard let known = self.currency(in: currencyText) else { result.unknownCurrency += 1; continue }
                currency = known
            } else {
                currency = self.currency(in: amountText) ?? fallback
            }

            func text(_ column: Int?) -> String {
                let text = value(column).cleaned
                // The export puts an apostrophe before text that starts like a formula.
                guard ownID != nil, text.hasPrefix("'"), let next = text.dropFirst().first, "=+-@".contains(next) else { return text }
                return String(text.dropFirst())
            }
            let note = String(text(mapping.description).prefix(200))
            let category = text(mapping.category)
            let accountCell = text(mapping.account)
            let account = accountCell.isEmpty ? table.declaredAccount : accountCell
            let destination = text(mapping.destinationAccount)
            let receivingCurrency = self.currency(in: value(mapping.destinationCurrency))
            let receivingCents = amount(value(mapping.destinationAmount)).flatMap { value -> Int64? in
                guard abs(value) <= Decimal(maximumCents) / 100 else { return nil }
                let cents = NSDecimalNumber(decimal: abs(value) * 100).rounding(accordingToBehavior: nil).int64Value
                return (1...maximumCents).contains(cents) ? cents : nil
            }
            var fields: [String: String] = [:]
            for (index, header) in table.headers.enumerated() where !used.contains(index) && fields.count < 8 {
                let text = value(index).cleaned
                if !text.isEmpty, !header.isEmpty { fields[header] = String(text.prefix(120)) }
            }

            let signature = [String(cents), previousKind.rawValue, currency.rawValue, note.lowercased()].joined(separator: "|")
            let key = "\(Int(date.timeIntervalSince1970))|\(signature)"
            let occurrence = occurrences[key, default: 0]
            occurrences[key] = occurrence + 1
            let legacyID = ownID ?? stableID(key + "|\(occurrence)")
            var id = legacyID
            if ownID == nil, let source = StatementAccount(account, currency: currency) {
                // A statement's clock time belongs to the statement, even when the devices are in different zones.
                let wallTime = parts.date(in: idCalendar) ?? date
                let scoped = "\(Int(wallTime.timeIntervalSince1970))|\(signature)|account|\(source.key)"
                let count = accountOccurrences[scoped, default: 0]
                accountOccurrences[scoped] = count + 1
                id = stableID(scoped + "|\(count)")
            }
            result.operations.append(StatementOperation(
                id: id, kind: transfer ? .transfer : previousKind, cents: cents, currency: currency,
                date: date, note: note,
                category: category.isEmpty ? nil : String(category.prefix(60)),
                details: ImportedFinanceDetails(
                    account: account,
                    destinationAccount: destination.isEmpty ? nil : destination,
                    destinationCents: receivingCents, destinationCurrency: receivingCurrency,
                    fields: fields.isEmpty ? nil : fields, dateOnly: parts.hasTime ? nil : true
                ),
                legacyID: id == legacyID ? nil : legacyID
            ))
        }
        return result
    }

    /// The same row of the same statement always gets the same ID, so importing a file again adds nothing.
    static func stableID(_ key: String) -> UUID {
        var bytes = Array(SHA256.hash(data: Data(("ryadom-statement|" + key).utf8)).prefix(16))
        bytes[6] = (bytes[6] & 0x0F) | 0x50
        bytes[8] = (bytes[8] & 0x3F) | 0x80
        return UUID(uuid: (bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7],
                           bytes[8], bytes[9], bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]))
    }

    // MARK: Values

    /// Amounts like `−1 234,56 BYN`, `(12.50)`, `12.50-`, `1,234.56` or `1.234,56`.
    static func amount(_ raw: String) -> Decimal? {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        var negative = false
        if text.hasPrefix("("), text.hasSuffix(")") {
            negative = true
            text = String(text.dropFirst().dropLast())
        }
        text = text.replacingOccurrences(of: "\u{2212}", with: "-").replacingOccurrences(of: "\u{2013}", with: "-")
        guard text.contains(where: \.isNumber), text.count <= 32 else { return nil }
        // Letters other than a currency mean this is not an amount: card numbers with names, dates with month words.
        let letters = text.filter(\.isLetter)
        if !letters.isEmpty, currency(in: letters) == nil, !["р", "руб", "br", "бр"].contains(letters.lowercased().trimmingCharacters(in: .punctuationCharacters)) {
            return nil
        }
        var digits = String(text.filter { "0123456789.,-+".contains($0) })
        if digits.hasSuffix("-") {
            negative.toggle()
            digits.removeLast()
        }
        if digits.hasPrefix("-") {
            negative.toggle()
            digits.removeFirst()
        } else if digits.hasPrefix("+") {
            digits.removeFirst()
        }
        guard let first = digits.first, first.isNumber, digits.allSatisfy({ $0.isNumber || $0 == "." || $0 == "," }) else { return nil }
        let lastDot = digits.lastIndex(of: ".")
        let lastComma = digits.lastIndex(of: ",")
        var decimalSeparator: Character?
        if let lastDot, let lastComma {
            decimalSeparator = lastDot > lastComma ? "." : ","
        } else if let separator = lastDot ?? lastComma {
            let character = digits[separator]
            let count = digits.count { $0 == character }
            let after = digits.distance(from: separator, to: digits.endIndex) - 1
            if count == 1, (1...2).contains(after) { decimalSeparator = character }
        }
        var normalized = ""
        for character in digits {
            if character == decimalSeparator {
                normalized.append(".")
            } else if character.isNumber {
                normalized.append(character)
            }
        }
        if let decimalSeparator, digits.count(where: { $0 == decimalSeparator }) > 1 { return nil }
        guard let value = Decimal(string: normalized, locale: Locale(identifier: "en_US_POSIX")) else { return nil }
        return negative ? -value : value
    }

    static func currency(in raw: String) -> Currency? {
        let text = raw.uppercased()
        if let code = Currency.allCases.first(where: { text.contains($0.rawValue) }) { return code }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let numeric: [String: Currency] = ["933": .byn, "978": .eur, "840": .usd, "643": .rub, "985": .pln, "826": .gbp, "980": .uah, "756": .chf]
        if let code = numeric[trimmed] { return code }
        let symbols: [(String, Currency)] = [
            ("€", .eur), ("$", .usd), ("₽", .rub), ("£", .gbp), ("₴", .uah), ("ZŁ", .pln), ("BR", .byn), ("БЕЛ", .byn), ("РОС", .rub)
        ]
        return symbols.first { text.contains($0.0) }?.1
    }

    /// Words of a «Тип операции» column.
    static func kind(_ raw: String) -> EntryKind? {
        let text = raw.lowercased()
        guard !text.isEmpty else { return nil }
        if ["доход", "приход", "зачисл", "поступ", "пополн", "возврат", "credit", "income", "deposit", "refund", "даход", "ingreso"].contains(where: text.contains) {
            return .income
        }
        if ["расход", "списан", "покупк", "оплат", "снятие", "debit", "expense", "withdraw", "payment", "purchase", "выдатак", "gasto"].contains(where: text.contains) {
            return .expense
        }
        return nil
    }

    struct DateParts: Equatable {
        var first: Int
        var second: Int
        var year: Int
        var yearFirst: Bool
        var hour = 12
        var minute = 0
        var secondOfMinute = 0
        var hasTime = false
        var dayFirst = true

        func date(in calendar: Calendar) -> Date? {
            var components = DateComponents()
            components.year = year < 100 ? 2000 + year : year
            let monthFirst = yearFirst || !dayFirst
            components.month = monthFirst ? first : second
            components.day = monthFirst ? second : first
            components.hour = hour
            components.minute = minute
            components.second = secondOfMinute
            guard let month = components.month, let day = components.day,
                  (1...12).contains(month), (1...31).contains(day),
                  (1990...2100).contains(components.year ?? 0),
                  let date = calendar.date(from: components),
                  calendar.component(.day, from: date) == day else { return nil }
            return date
        }
    }

    private static let datePattern = try! NSRegularExpression(pattern: #"(?<!\d)(?:(\d{4})[./-](\d{1,2})[./-](\d{1,2})|(\d{1,2})[./-](\d{1,2})[./-](\d{4}|\d{2}))(?!\d)"#)
    private static let timePattern = try! NSRegularExpression(pattern: #"(?<!\d)(\d{1,2}):(\d{2})(?::(\d{2}))?(?!\d)"#)
    private static let amountPattern = try! NSRegularExpression(pattern: #"(?<![\d.,])[-−+]?(?:\d{1,3}(?:[   ]\d{3})+|\d+)[.,]\d{2}(?![\d])"#)

    /// Finds a date such as `01.12.2026 14:30`, `2026-12-01T14:30`, `1/12/26`.
    static func dateParts(_ raw: String, dayFirst: Bool = true) -> DateParts? {
        let text = raw as NSString
        guard let match = datePattern.firstMatch(in: raw, range: NSRange(location: 0, length: text.length)) else { return nil }
        func number(_ group: Int) -> Int? {
            let range = match.range(at: group)
            return range.location == NSNotFound ? nil : Int(text.substring(with: range))
        }
        var parts: DateParts
        if let year = number(1), let month = number(2), let day = number(3) {
            parts = DateParts(first: month, second: day, year: year, yearFirst: true)
        } else if let first = number(4), let second = number(5), let year = number(6) {
            parts = DateParts(first: first, second: second, year: year, yearFirst: false)
            parts.dayFirst = dayFirst
        } else {
            return nil
        }
        let rest = text.substring(from: match.range.location + match.range.length)
        if let time = timePattern.firstMatch(in: rest, range: NSRange(location: 0, length: (rest as NSString).length)) {
            let source = rest as NSString
            func part(_ group: Int) -> Int? {
                let range = time.range(at: group)
                return range.location == NSNotFound ? nil : Int(source.substring(with: range))
            }
            if let hour = part(1), let minute = part(2), hour < 24, minute < 60 {
                parts.hour = hour
                parts.minute = minute
                parts.secondOfMinute = min(part(3) ?? 0, 59)
                parts.hasTime = true
            }
        }
        return parts
    }

    /// `05/12/2026` is the 5th of December unless some row proves the month comes first, like `12/25/2026`.
    static func prefersDayFirst(_ values: [String]) -> Bool {
        var dayFirst = 0
        var monthFirst = 0
        for value in values.prefix(2000) {
            guard let parts = dateParts(value), !parts.yearFirst else { continue }
            if parts.first > 12 { dayFirst += 1 }
            if parts.second > 12 { monthFirst += 1 }
        }
        return !(monthFirst > 0 && dayFirst == 0)
    }

    struct LineParts {
        var date: String?
        var amounts: [String]
        var currency: String?
        var rest: String
    }

    /// Splits a statement line into its date, amounts, currency and the words left over.
    static func lineParts(_ line: String) -> LineParts {
        var rest = line as NSString
        var date: String?
        if let match = datePattern.firstMatch(in: line, range: NSRange(location: 0, length: rest.length)), match.range.location <= 24 {
            var range = match.range
            let after = rest.substring(from: range.location + range.length)
            if let time = timePattern.firstMatch(in: after, range: NSRange(location: 0, length: (after as NSString).length)), time.range.location <= 2 {
                range.length += time.range.location + time.range.length
            }
            date = rest.substring(with: range)
            rest = rest.replacingCharacters(in: range, with: " ") as NSString
        }
        // Other dates and times in the line (posting date, card time) are not amounts.
        var cleaned = datePattern.stringByReplacingMatches(in: rest as String, range: NSRange(location: 0, length: rest.length), withTemplate: " ")
        cleaned = timePattern.stringByReplacingMatches(in: cleaned, range: NSRange(location: 0, length: (cleaned as NSString).length), withTemplate: " ")
        let source = cleaned as NSString
        let matches = amountPattern.matches(in: cleaned, range: NSRange(location: 0, length: source.length))
        let amounts = matches.map { source.substring(with: $0.range) }
        var words = source
        for match in matches.reversed() {
            words = words.replacingCharacters(in: match.range, with: " ") as NSString
        }
        var currency: String?
        var remaining = (words as String).split(separator: " ").map(String.init)
        if let index = remaining.firstIndex(where: { Currency(rawValue: $0.uppercased()) != nil }) {
            currency = remaining[index].uppercased()
            remaining.remove(at: index)
        }
        return LineParts(date: date, amounts: amounts, currency: currency, rest: remaining.joined(separator: " ").cleaned)
    }
}
