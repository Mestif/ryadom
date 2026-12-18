import Foundation

struct IncomePeriodSummary {
    struct Group: Identifiable {
        /// Built-in or the family's own, with its name, icon and colour.
        let category: ExpenseCategory
        let cents: Int64
        let pending: Bool

        var id: String { category.id }
    }

    let entries: ArraySlice<LedgerEntry>
    let groups: [Group]
    let received: Int64
    let pending: Bool

    init(entries: ArraySlice<LedgerEntry>, amount: (LedgerEntry) -> Int64?,
         category: (LedgerEntry) -> ExpenseCategory = { ExpenseCategory(income: IncomeCategory(rawValue: $0.categoryID) ?? .other) }) {
        self.entries = entries
        var totals: [String: (category: ExpenseCategory, cents: Int64, pending: Bool)] = [:]
        for entry in entries {
            let category = category(entry)
            let cents = amount(entry)
            totals[category.id, default: (category, 0, false)].cents += cents ?? 0
            if cents == nil { totals[category.id, default: (category, 0, false)].pending = true }
        }
        groups = totals.values.map { Group(category: $0.category, cents: $0.cents, pending: $0.pending) }
            .sorted { $0.cents == $1.cents ? $0.id < $1.id : $0.cents > $1.cents }
        received = groups.reduce(0) { $0 + $1.cents }
        pending = groups.contains(where: \.pending)
    }
}

extension FamilyStore {
    func addIncomeSectionSamples(now: Date = .now) {
        setIncludesIncome(true)
        let day = Calendar.current.startOfDay(for: now).addingTimeInterval(3_600)
        let earlier = Calendar.current.date(byAdding: .month, value: -1, to: day) ?? day
        let details = ImportedFinanceDetails(account: "Тестовая выписка", destinationAccount: nil, destinationCents: nil,
                                              destinationCurrency: nil, fields: nil, dateOnly: nil)
        let samples: [(String, Int64, IncomeCategory, Date)] = [
            ("Доход из выписки", 50_000, .salary, day),
            ("Перевод за проект", 10_000, .sideJob, day.addingTimeInterval(-1)),
            ("Подарок к празднику", 5_000, .gift, day.addingTimeInterval(-2)),
            ("Возврат покупки", 2_500, .refund, day.addingTimeInterval(-3)),
            ("Поступление в прошлом месяце", 30_000, .salary, earlier)
        ]
        let operations = samples.map { note, cents, category, date in
            StatementOperation(id: UUID(), kind: .income, cents: cents, currency: currency,
                               date: date, note: note, category: category.title, details: details)
        }
        _ = try? importOperations(operations, fallbackCategoryID: Category.other.rawValue, skippingSimilar: false)
        save(LedgerEntry(cents: 2_500, categoryID: Category.home.rawValue, date: now, note: "Тестовый расход"))
    }
}
