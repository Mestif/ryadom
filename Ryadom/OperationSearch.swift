import Foundation

struct OperationSearch {
    let text: String
    private let cents: Int64?

    init(_ query: String) {
        let cleaned = query.cleaned
        text = Self.fold(cleaned)
        // Accept a whole amount with either decimal separator and optional space grouping.
        let amountPattern = #"^[+\-−]?(?:[0-9]+|[0-9]{1,3}(?:[ \u00A0\u202F][0-9]{3})+)(?:[.,][0-9]{1,2})?$"#
        if cleaned.range(of: amountPattern, options: .regularExpression) != nil,
           let amount = StatementParser.amount(cleaned),
           abs(amount) <= Decimal(FinanceHistoryArchive.maximumCents) / 100 {
            cents = NSDecimalNumber(decimal: abs(amount) * 100).int64Value
        } else {
            cents = nil
        }
    }

    var isEmpty: Bool { text.isEmpty }

    func matches(_ entry: IndexedEntry) -> Bool {
        let amountsMatch = cents.map { amount in
            amount == entry.operation.cents || amount == entry.operation.transfer?.cents ||
                amount == entry.operation.importedDetails?.destinationCents
        } ?? false
        return isEmpty || amountsMatch || entry.text.contains(text)
    }

    struct IndexedEntry {
        let operation: LedgerEntry
        let categoryID: String
        fileprivate let text: String

        init(_ operation: LedgerEntry, category: ExpenseCategory) {
            self.operation = operation
            categoryID = category.id
            var fields = [operation.note, category.title]
            if let details = operation.importedDetails?.fields {
                fields.append(contentsOf: details.values)
            }
            text = OperationSearch.fold(fields.joined(separator: "\u{001F}"))
        }
    }

    private static func fold(_ value: String) -> String {
        value.precomposedStringWithCanonicalMapping.lowercased().replacingOccurrences(of: "ё", with: "е")
    }
}
