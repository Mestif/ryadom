import Foundation

struct AccountBalanceRateRequest: Equatable {
    let currencies: Set<Currency>
    let target: Currency
    let dates: [Date]

    func supports(_ table: ExchangeRateTable) -> Bool {
        currencies.allSatisfy { table.convertedValue(1, from: $0, to: target) != nil }
    }
}

struct AccountBalanceSummary {
    let cents: Int64?
    let rateDate: Date?
    let request: AccountBalanceRateRequest?

    init(accounts: [FinanceAccount], amounts: [UUID: Int64], currency: Currency,
         now: Date, rates: (String) -> ExchangeRateTable?) {
        var positions: [Currency: Decimal] = [:]
        for account in accounts {
            guard let amount = amounts[account.id] else {
                (cents, rateDate, request) = (nil, nil, nil)
                return
            }
            positions[account.currency, default: 0] += Decimal(amount)
        }

        let domestic = positions.removeValue(forKey: currency) ?? 0
        let foreign = positions.filter { $0.value != 0 }
        guard !foreign.isEmpty else {
            (cents, rateDate, request) = (Self.rounded(domestic), nil, nil)
            return
        }

        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        let dates = (0..<7).compactMap { calendar.date(byAdding: .day, value: -$0, to: today) }
        let query = AccountBalanceRateRequest(currencies: Set(foreign.keys), target: currency, dates: dates)
        request = query
        // Use the most recent single table covering every foreign position, including on bank holidays.
        for date in dates {
            guard let table = rates(ExchangeRateTable.dayKey(for: date)), query.supports(table) else { continue }
            let converted = foreign.compactMap { table.convertedValue($0.value, from: $0.key, to: currency) }
            guard converted.count == foreign.count else { continue }
            (cents, rateDate) = (Self.rounded(converted.reduce(domestic, +)), date)
            return
        }
        (cents, rateDate) = (nil, nil)
    }

    private static func rounded(_ amount: Decimal) -> Int64? {
        var amount = amount, rounded = Decimal()
        NSDecimalRound(&rounded, &amount, 0, .plain)
        guard !rounded.isNaN, (Decimal(Int64.min)...Decimal(Int64.max)).contains(rounded) else { return nil }
        return NSDecimalNumber(decimal: rounded).int64Value
    }
}

extension FamilyStore {
    @MainActor func fetchAccountBalanceRates(_ request: AccountBalanceRateRequest) async {
        for date in request.dates {
            guard !Task.isCancelled else { return }
            let day = ExchangeRateTable.dayKey(for: date)
            if exchangeRates(for: day).map(request.supports) == true { return }
            await fetchMissingRates(for: [day])
            if exchangeRates(for: day).map(request.supports) == true { return }
        }
    }

    /// Fixture for the balances card and its history, with a saved valuation quote for offline UI tests.
    func addAccountBalanceSamples(now: Date = .now, includeUnpostedTransfer: Bool = false) {
        setUsesAccounts(true, now: .distantPast)
        guard let main = primaryAccount else { return }
        saveAccount(replacing: main, name: "Карта", kind: .card, currency: currency, balanceCents: 100_000, now: .distantPast)
        saveAccount(name: "Вклад EUR", kind: .deposit, currency: .eur, balanceCents: 10_000, now: .distantPast)
        saveAccount(name: "Архив USD", kind: .cash, currency: .usd, balanceCents: 50_000, now: .distantPast)
        guard let deposit = accounts.first(where: { $0.name == "Вклад EUR" }),
              let archived = accounts.first(where: { $0.name == "Архив USD" }) else { return }
        archiveAccount(archived.id)

        let older = Calendar.current.date(byAdding: .month, value: -2, to: now) ?? now
        save(LedgerEntry(cents: 1_500, categoryID: Category.home.rawValue, date: now, note: "Покупка с карты"))
        save(LedgerEntry(cents: 2_000, categoryID: Category.home.rawValue, date: older,
                         note: "Расход с вклада", currency: .eur, accountID: deposit.id))
        save(LedgerEntry(cents: 3_500, kind: .transfer, categoryID: Category.other.rawValue, date: now,
                         note: "Перевод на вклад", currency: currency, accountID: main.id,
                         transfer: AccountTransfer(destinationID: deposit.id, cents: 1_000, currency: .eur)))
        update { journal in
            let day = ExchangeRateTable.dayKey(for: now)
            let past = ExchangeRateTable.dayKey(for: older)
            journal.exchangeRates = [
                day: ExchangeRateTable(day: day, quotes: ["BYN": 3.5]),
                past: ExchangeRateTable(day: past, quotes: ["BYN": 3.2])
            ]
        }
        if includeUnpostedTransfer {
            let details = ImportedFinanceDetails(account: "Карта", destinationAccount: deposit.name, destinationCents: nil,
                                                  destinationCurrency: deposit.currency, fields: nil, dateOnly: nil)
            let operation = StatementOperation(id: UUID(), kind: .transfer, cents: 3_500, currency: currency,
                                               date: now, note: "Перевод из выписки", category: nil, details: details)
            _ = try? importOperations([operation], fallbackCategoryID: Category.other.rawValue, skippingSimilar: false)
        }
    }
}
