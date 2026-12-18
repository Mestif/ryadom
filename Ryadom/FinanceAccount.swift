import Foundation

enum FinanceAccountKind: String, CaseIterable, Identifiable, Codable {
    case card, cash, deposit

    var id: String { rawValue }
    var title: String {
        switch self {
        case .card: String(localized: "Карта")
        case .cash: String(localized: "Наличные")
        case .deposit: String(localized: "Вклад")
        }
    }

    var icon: String {
        switch self {
        case .card: "creditcard"
        case .cash: "banknote"
        case .deposit: "building.columns"
        }
    }
}

struct FinanceAccount: Codable, Equatable, JournalRecord {
    static let originalID = UUID(uuidString: "FE0E2DE8-21AF-5F15-98B9-376207EF62A0")!
    static let maximumOpeningCents: Int64 = 999_999_999

    let id: UUID
    var name: String
    var kind: FinanceAccountKind
    var currency: Currency
    var openingCents: Int64
    var isArchived = false
    var updatedAt: Date?
    /// The saved amount already includes operations up to this instant. Older journals carry an undated opening amount.
    var balanceAsOf: Date?

    var title: String { name.isEmpty ? String(localized: "Основной счёт") : name }

    var isValid: Bool {
        (name.isEmpty || !name.cleaned.isEmpty) &&
            (-Self.maximumOpeningCents...Self.maximumOpeningCents).contains(openingCents)
    }

    static func parseBalance(_ text: String) -> Int64? {
        let value = text.cleaned
            .replacingOccurrences(of: "−", with: "-")
            .replacingOccurrences(of: "\u{00A0}", with: " ")
            .replacingOccurrences(of: "\u{202F}", with: " ")
        if value.isEmpty { return 0 }
        guard value.range(of: #"^[+-]?(?:[0-9]{1,7}|[0-9]{1,3}(?: [0-9]{3}){1,2})(?:[.,][0-9]{1,2})?$"#,
                          options: .regularExpression) != nil else { return nil }
        let ungrouped = value.replacingOccurrences(of: " ", with: "").replacingOccurrences(of: ",", with: ".")
        guard let amount = Decimal(string: ungrouped, locale: Locale(identifier: "en_US_POSIX")),
              abs(amount) <= Decimal(maximumOpeningCents) / 100 else { return nil }
        return NSDecimalNumber(decimal: amount * 100).int64Value
    }
}

struct AccountSettings: Codable, Equatable {
    var enabled: Bool
    var primaryID: UUID
    var updatedAt: Date?
    var primaryUpdatedAt: Date?

    static func merged(_ lhs: Self?, _ rhs: Self?) -> Self? {
        guard let lhs else { return rhs }
        guard let rhs else { return lhs }
        let leftToggle = lhs.updatedAt ?? .distantPast
        let rightToggle = rhs.updatedAt ?? .distantPast
        let useLeftToggle = leftToggle > rightToggle || (leftToggle == rightToggle && !lhs.enabled)
        var merged = useLeftToggle ? lhs : rhs
        let leftPrimary = lhs.primaryUpdatedAt ?? .distantPast
        let rightPrimary = rhs.primaryUpdatedAt ?? .distantPast
        let useLeftPrimary = leftPrimary > rightPrimary ||
            (leftPrimary == rightPrimary && lhs.primaryID.uuidString < rhs.primaryID.uuidString)
        let primary = useLeftPrimary ? lhs : rhs
        merged.primaryID = primary.primaryID
        merged.primaryUpdatedAt = primary.primaryUpdatedAt
        return merged
    }
}

/// Both sides travel with the ledger entry, including when it is edited, merged or deleted.
struct AccountTransfer: Codable, Equatable {
    let destinationID: UUID
    let cents: Int64
    let currency: Currency
}

/// Kept after sync so an offline phone's later entries can still follow a removed account.
struct AccountRemoval: Codable, Equatable {
    let replacementID: UUID
    let changedAt: Date
    var isRestored = false

    func restored() -> Self {
        Self(replacementID: replacementID,
             changedAt: max(.now, Date(timeIntervalSinceReferenceDate: changedAt.timeIntervalSinceReferenceDate.nextUp)),
             isRestored: true)
    }

    static func latest(_ lhs: Self, _ rhs: Self) -> Self {
        if lhs.changedAt != rhs.changedAt { return lhs.changedAt > rhs.changedAt ? lhs : rhs }
        if lhs.isRestored != rhs.isRestored { return lhs.isRestored ? rhs : lhs }
        return lhs.replacementID.uuidString < rhs.replacementID.uuidString ? lhs : rhs
    }
}

extension FamilyData {
    var removedAccountIDs: Set<UUID> {
        Set((accountRemovals ?? [:]).compactMap { key, removal in removal.isRestored ? nil : UUID(uuidString: key) })
    }
}

struct AccountBalances {
    let amounts: [UUID: Int64]
    let unresolvedTransfers: Int
    let rateDays: [String]
}

struct StatementAccount: Hashable, Identifiable {
    let name: String
    let currency: Currency

    init?(_ name: String?, currency: Currency) {
        guard let name, !name.cleaned.isEmpty else { return nil }
        self.name = name.cleaned
        self.currency = currency
    }

    static func normalized(_ name: String) -> String {
        name.split(whereSeparator: \.isWhitespace).joined(separator: " ")
            .folding(options: [.caseInsensitive], locale: Locale(identifier: "en_US_POSIX"))
            .precomposedStringWithCanonicalMapping
    }

    var key: String { "\(currency.rawValue)|\(Self.normalized(name))" }
    var id: UUID { StatementParser.stableID("account|\(key)") }
}

struct AccountDirectory {
    private(set) var byID: [UUID: FinanceAccount]
    private var byName: [String: UUID] = [:]
    private let reservedIDs: Set<UUID>
    private let createdAt = Date.now
    private(set) var added: [FinanceAccount] = []

    init(_ accounts: [FinanceAccount], reservedIDs: Set<UUID> = []) {
        self.reservedIDs = reservedIDs
        byID = Dictionary(accounts.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for account in accounts.sorted(by: { ($0.isArchived ? 1 : 0, $0.id.uuidString) < ($1.isArchived ? 1 : 0, $1.id.uuidString) }) {
            if let source = StatementAccount(account.name, currency: account.currency), byName[source.key] == nil {
                byName[source.key] = account.id
            }
        }
        if let original = byID[FinanceAccount.originalID] ?? accounts.first(where: { $0.name.isEmpty }) {
            for name in ["Основной счёт", "Main account", "Cuenta principal"] {
                guard let source = StatementAccount(name, currency: original.currency), byName[source.key] == nil else { continue }
                byName[source.key] = original.id
            }
        }
    }

    func match(_ source: StatementAccount) -> UUID? {
        byName[source.key] ?? originalMatch(source)
    }

    func originalMatch(_ source: StatementAccount) -> UUID? {
        byID[source.id]?.currency == source.currency ? source.id : nil
    }

    func availableID(for source: StatementAccount) -> UUID {
        var id = source.id
        var suffix = 0
        while byID[id] != nil || reservedIDs.contains(id) {
            suffix += 1
            id = StatementParser.stableID("account|\(source.key)|\(suffix)")
        }
        return id
    }

    func importedDestinationID(for entry: LedgerEntry) -> UUID? {
        guard entry.kind == .transfer,
              let destination = entry.importedDetails?.receivingAccount(in: entry.displayCurrency),
              let id = originalMatch(destination) ?? match(destination), id != entry.accountID else { return nil }
        return id
    }

    func selection(_ id: UUID?, for source: StatementAccount) -> UUID? {
        guard let id, let account = byID[id], !account.isArchived, account.currency == source.currency else { return nil }
        return id
    }

    mutating func resolve(_ source: StatementAccount, choosing selection: UUID?) -> UUID {
        if let chosen = self.selection(selection, for: source) { return chosen }
        if let existing = match(source) { return existing }
        let account = FinanceAccount(id: availableID(for: source), name: source.name, kind: .card,
                                     currency: source.currency, openingCents: 0, updatedAt: .distantPast,
                                     balanceAsOf: createdAt)
        byID[account.id] = account
        byName[source.key] = account.id
        added.append(account)
        return account.id
    }

    mutating func resolve(_ operation: StatementOperation, choosing choices: [UUID: UUID]) -> (sourceID: UUID?, transfer: AccountTransfer?) {
        let sourceID = operation.details.sourceAccount(in: operation.currency).map { resolve($0, choosing: choices[$0.id]) }
        guard operation.kind == .transfer, let destination = operation.details.receivingAccount(in: operation.currency) else {
            return (sourceID, nil)
        }
        let destinationID = resolve(destination, choosing: choices[destination.id])
        guard let sourceID, sourceID != destinationID,
              let cents = operation.details.receivedCents(debit: operation.cents, currency: operation.currency) else {
            return (sourceID, nil)
        }
        return (sourceID, AccountTransfer(destinationID: destinationID, cents: cents, currency: destination.currency))
    }
}

extension ImportedFinanceDetails {
    func sourceAccount(in currency: Currency) -> StatementAccount? {
        let legacy = fields?.keys.sorted().first(where: StatementParser.isAccountHeader)
        return StatementAccount(account, currency: currency) ?? StatementAccount(legacy.flatMap { fields?[$0] }, currency: currency)
    }

    func receivingAccount(in currency: Currency) -> StatementAccount? {
        StatementAccount(destinationAccount, currency: destinationCurrency ?? currency)
    }

    func receivedCents(debit: Int64, currency: Currency) -> Int64? {
        destinationCents ?? (destinationCurrency == nil || destinationCurrency == currency ? debit : nil)
    }
}

extension LedgerEntry {
    var hasValidAccountTransfer: Bool {
        guard let transfer else { return true }
        let limit = importedDetails == nil ? FinanceAccount.maximumOpeningCents : FinanceHistoryArchive.maximumCents
        return kind == .transfer && accountID != nil && accountID != transfer.destinationID && (1...limit).contains(transfer.cents)
    }
}

extension FamilyStore {
    var usesAccounts: Bool { data.accountSettings?.enabled == true }

    var accounts: [FinanceAccount] {
        let saved = data.accounts ?? []
        if saved.contains(where: { !$0.isArchived }) { return saved }
        // Two offline phones can each archive the account that is primary on the other phone.
        let fallback = saved.first { $0.id == data.accountSettings?.primaryID } ?? saved.min { $0.id.uuidString < $1.id.uuidString }
        return saved.map { account in
            var account = account
            if account.id == fallback?.id { account.isArchived = false }
            return account
        }
    }

    var activeAccounts: [FinanceAccount] { accounts.filter { !$0.isArchived } }

    var primaryAccount: FinanceAccount? {
        let active = activeAccounts
        return active.first { $0.id == data.accountSettings?.primaryID }
            ?? active.min { $0.id.uuidString < $1.id.uuidString }
    }

    func setUsesAccounts(_ enabled: Bool, now: Date = .now) {
        guard enabled != usesAccounts else { return }
        update { journal in
            var settings = journal.accountSettings ?? AccountSettings(enabled: enabled, primaryID: FinanceAccount.originalID)
            settings.enabled = enabled
            journal.accountSettings = settings
            guard enabled else { return }
            if !journal.removedAccountIDs.contains(FinanceAccount.originalID),
               journal.accounts?.contains(where: { $0.id == FinanceAccount.originalID }) != true {
                let original = FinanceAccount(id: FinanceAccount.originalID, name: "", kind: .card,
                    currency: currency, openingCents: 0, updatedAt: .distantPast, balanceAsOf: now)
                journal.accounts = (journal.accounts ?? []) + [original]
            }
        }
    }

    func setPrimaryAccount(_ id: UUID) {
        guard usesAccounts, activeAccounts.contains(where: { $0.id == id }) else { return }
        update { $0.accountSettings?.primaryID = id }
    }

    func canChangeCurrency(of id: UUID) -> Bool {
        return !data.entries.contains { entry in
            entry.accountID == id || entry.transfer?.destinationID == id
        }
    }

    @discardableResult
    func saveAccount(replacing original: FinanceAccount? = nil, name: String, kind: FinanceAccountKind,
                     currency: Currency, balanceCents: Int64?, now: Date = .now) -> Bool {
        guard usesAccounts, !journalNeedsRecovery else { return false }
        let existing = accounts.first { $0.id == original?.id }
        guard original == nil || existing != nil else { return false }
        let draftName = name.cleaned
        // The form may have stayed open through a family exchange. Apply only the fields edited here.
        let name = draftName == original?.title ? existing?.name ?? draftName : draftName
        let kind = kind == original?.kind ? existing?.kind ?? kind : kind
        let currency = currency == original?.currency ? existing?.currency ?? currency : currency
        let balanceDate = balanceCents != nil || existing == nil ? now : existing?.balanceAsOf
        if let existing, existing.currency != currency, !canChangeCurrency(of: existing.id) { return false }
        let displayedName = name.isEmpty && existing?.name == "" ? existing?.title ?? name : name
        guard let identity = StatementAccount(displayedName, currency: currency) else { return false }
        let existingIdentity = existing.flatMap { StatementAccount($0.title, currency: $0.currency) }
        if identity.key != existingIdentity?.key,
           accounts.contains(where: { $0.id != existing?.id && StatementAccount($0.title, currency: $0.currency)?.key == identity.key }) {
            return false
        }

        // A renamed account keeps its ID. Reusing the old name creates a separate account.
        let savedID = existing?.id ?? AccountDirectory(accounts, reservedIDs: data.removedAccountIDs).availableID(for: identity)
        let account = FinanceAccount(id: savedID, name: name, kind: kind, currency: currency,
                                     openingCents: balanceCents ?? existing?.openingCents ?? 0,
                                     isArchived: existing?.isArchived ?? false, updatedAt: existing?.updatedAt, balanceAsOf: balanceDate)
        guard account.isValid else { return false }
        update { journal in
            if let index = journal.accounts?.firstIndex(where: { $0.id == account.id }) {
                journal.accounts?[index] = account
            } else {
                journal.accounts = (journal.accounts ?? []) + [account]
            }
        }
        return true
    }

    func archiveAccount(_ id: UUID) {
        guard usesAccounts, primaryAccount?.id != id else { return }
        update { journal in
            guard let index = journal.accounts?.firstIndex(where: { $0.id == id }) else { return }
            journal.accounts?[index].isArchived = true
        }
    }

    func importedReceivingAccountID(for entry: LedgerEntry, in directory: AccountDirectory) -> UUID? {
        directory.importedDestinationID(for: entry)
    }

    func assignAccount(_ id: UUID, to entryID: UUID) {
        guard usesAccounts, activeAccounts.contains(where: { $0.id == id }) else { return }
        update { journal in
            guard let index = journal.entries.firstIndex(where: { $0.id == entryID && $0.kind != .transfer }) else { return }
            journal.entries[index].accountID = id
        }
    }

    func statementAccountMatch(_ source: StatementAccount) -> FinanceAccount? {
        let directory = AccountDirectory(accounts)
        return directory.match(source).flatMap { directory.byID[$0] }
    }

    func calculateAccountBalances() -> AccountBalances {
        let byID = Dictionary(accounts.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var amounts = byID.mapValues(\.openingCents)
        var unresolvedTransfers = 0
        var rateDays = Set<String>()
        func post(_ cents: Int64, in currency: Currency, for entry: LedgerEntry, to id: UUID, debit: Bool = false) {
            guard let account = byID[id], account.balanceAsOf.map({ entry.date > $0 }) != false else { return }
            guard let converted = amount(cents, in: currency, for: entry, convertedTo: account.currency) else {
                rateDays.insert(entry.exchangeDay)
                amounts[id] = nil
                return
            }
            if let current = amounts[id] { amounts[id] = current + (debit ? -converted : converted) }
        }
        for entry in data.entries where entry.accountBalanceExcluded != true {
            switch entry.kind {
            case .expense, .income:
                guard let source = entry.accountID else { continue }
                post(entry.cents, in: entry.displayCurrency, for: entry, to: source, debit: entry.kind == .expense)
            case .transfer:
                let source = entry.accountID.flatMap { byID[$0] }
                let transfer = entry.transfer
                let destination = transfer.flatMap { byID[$0.destinationID] }
                guard let source, let destination, let transfer else {
                    if let source, !source.isArchived, source.balanceAsOf.map({ entry.date > $0 }) != false {
                        unresolvedTransfers += 1
                    }
                    continue
                }
                if !destination.isArchived || source.isArchived {
                    post(entry.cents, in: entry.displayCurrency, for: entry, to: source.id, debit: true)
                }
                if !source.isArchived || destination.isArchived {
                    post(transfer.cents, in: transfer.currency, for: entry, to: destination.id)
                }
            }
        }
        return AccountBalances(amounts: amounts, unresolvedTransfers: unresolvedTransfers, rateDays: rateDays.sorted())
    }
}
