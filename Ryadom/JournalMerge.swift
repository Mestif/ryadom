import Foundation

/// A journal record that can be merged between family devices.
protocol JournalRecord: Identifiable, Equatable {
    var updatedAt: Date? { get set }
}

extension JournalRecord {
    var journalKey: String { "\(id)" }
    fileprivate var changedAt: Date { updatedAt ?? .distantPast }
}

extension LedgerEntry: JournalRecord {}
extension IncomingPayment: JournalRecord {}
extension FamilyEvent: JournalRecord {}
extension FamilyMember: JournalRecord {}
extension ExpenseCategory: JournalRecord {}
extension ShoppingItem: JournalRecord {}
extension ShoppingNote: JournalRecord {}
extension ShoppingList: JournalRecord {}
extension CategoryLimit: JournalRecord {}

/// Merges two copies of the family journal without asking anyone to pick a version.
///
/// Every record carries the time of its last local change and every deletion leaves a
/// dated marker. Two copies then combine record by record: the later change wins,
/// a deletion wins over older changes, and records that exist on one side only are kept.
/// The result does not depend on which copy is "local", so every device converges.
enum JournalMerge {
    static let deletionRetention: TimeInterval = 400 * 86_400

    static func combine(local: FamilyData, remote: FamilyData) -> FamilyData {
        if local == remote { return local }
        let deleted = mergedDeletions(local.deletedRecords, remote.deletedRecords)
        let settingsFromLocal = prefersLocal(local.settingsUpdatedAt, remote.settingsUpdatedAt)
        let incomeFromLocal = prefersLocal(local.incomeBudgetUpdatedAt, remote.incomeBudgetUpdatedAt)
        let budgetsFromLocal = prefersLocal(local.budgetsUpdatedAt, remote.budgetsUpdatedAt)
        let members = records(local.members ?? [], remote.members ?? [], deleted: deleted)
        let categories = records(local.customCategories ?? [], remote.customCategories ?? [], deleted: deleted)
        let rates = mergedRates(local.exchangeRates, remote.exchangeRates)
        let limits = records(local.categoryLimits ?? [], remote.categoryLimits ?? [], deleted: deleted)
        let entries = records(local.entries, remote.entries, deleted: deleted)
        let inbox = records(local.inbox, remote.inbox, deleted: deleted)
        let hasRecurringPayments = local.recurringPayments != nil || remote.recurringPayments != nil
        let recurring = records(local.recurringPayments ?? [], remote.recurringPayments ?? [], deleted: deleted)
        let through = (local.recurringThrough ?? [:]).merging(remote.recurringThrough ?? [:]) { max($0, $1) }
        let accounts = records(local.accounts ?? [], remote.accounts ?? [], deleted: deleted, merging: account)
            .sorted { $0.id.uuidString < $1.id.uuidString }
        let removals = (local.accountRemovals ?? [:]).merging(remote.accountRemovals ?? [:], uniquingKeysWith: AccountRemoval.latest)
        let categoryVisibility = (local.expenseCategoryVisibility ?? [:]).merging(remote.expenseCategoryVisibility ?? [:],
                                                                                 uniquingKeysWith: ExpenseCategoryVisibility.latest)
        return FamilyData(
            entries: entries,
            inbox: unresolvedReviews(inbox, entries: entries, deleted: deleted),
            events: records(local.events, remote.events, deleted: deleted),
            lists: records(local.lists, remote.lists, deleted: deleted) { list($0, $1, deleted: deleted) },
            monthlyBudgets: budgetsFromLocal ? local.monthlyBudgets : remote.monthlyBudgets,
            customCategories: categories.isEmpty ? nil : categories,
            currency: settingsFromLocal ? local.currency : remote.currency,
            multipleCurrencies: settingsFromLocal ? local.multipleCurrencies : remote.multipleCurrencies,
            includesIncome: incomeFromLocal ? local.includesIncome : remote.includesIncome,
            incomeBudgetUpdatedAt: incomeFromLocal ? local.incomeBudgetUpdatedAt : remote.incomeBudgetUpdatedAt,
            members: members.isEmpty ? nil : members,
            deletedRecords: deleted.isEmpty ? nil : deleted,
            exchangeRates: rates,
            settingsUpdatedAt: settingsFromLocal ? local.settingsUpdatedAt : remote.settingsUpdatedAt,
            budgetsUpdatedAt: budgetsFromLocal ? local.budgetsUpdatedAt : remote.budgetsUpdatedAt,
            recurringPayments: hasRecurringPayments ? recurring : nil,
            recurringThrough: through.isEmpty ? nil : through,
            categoryLimits: limits.isEmpty ? nil : limits,
            accounts: accounts.isEmpty ? nil : accounts,
            accountSettings: AccountSettings.merged(local.accountSettings, remote.accountSettings),
            accountRemovals: removals.isEmpty ? nil : removals,
            activeList: activeList(local.activeList, remote.activeList),
            expenseCategoryCatalog: local.expenseCategoryCatalog ?? remote.expenseCategoryCatalog,
            expenseCategoryVisibility: categoryVisibility.isEmpty ? nil : categoryVisibility
        ).applyingAccountRemovals()
    }

    // MARK: - Recording local changes

    /// Marks records that changed between `old` and `new` with `now`,
    /// and records deletions so other devices drop them too.
    static func stamp(_ new: inout FamilyData, comparedTo old: FamilyData, at now: Date,
                      recurringOccurrenceTimes: [String: Date] = [:]) {
        var deleted = new.deletedRecords ?? [:]
        stamp(&new.entries, old.entries, now, &deleted, occurrenceTimes: recurringOccurrenceTimes)
        stamp(&new.inbox, old.inbox, now, &deleted, occurrenceTimes: recurringOccurrenceTimes)
        stamp(&new.events, old.events, now, &deleted)
        if new.recurringPayments != old.recurringPayments {
            var payments = new.recurringPayments ?? []
            stamp(&payments, old.recurringPayments ?? [], now, &deleted)
            new.recurringPayments = payments
        }
        if new.accounts != old.accounts {
            var accounts = new.accounts ?? []
            let inferred = accounts.filter { $0.updatedAt == .distantPast }
            let inferredTimes = Dictionary(inferred.map { ($0.journalKey, Date.distantPast) }, uniquingKeysWith: { first, _ in first })
            let removed = new.removedAccountIDs
            let previous = (old.accounts ?? []).filter { !removed.contains($0.id) }
            stamp(&accounts, previous, now, &deleted, occurrenceTimes: inferredTimes, editedAt: { before in
                // A local edit must supersede the account already read from the family journal, even after clock skew.
                max(now, Date(timeIntervalSinceReferenceDate: before.changedAt.timeIntervalSinceReferenceDate.nextUp))
            })
            new.accounts = accounts
        }
        if new.accountSettings?.enabled != old.accountSettings?.enabled { new.accountSettings?.updatedAt = now }
        if new.accountSettings?.primaryID != old.accountSettings?.primaryID { new.accountSettings?.primaryUpdatedAt = now }
        if new.members != old.members {
            var members = new.members ?? []
            stamp(&members, old.members ?? [], now, &deleted)
            new.members = members.isEmpty && new.members == nil ? nil : members
        }
        if new.categoryLimits != old.categoryLimits {
            var limits = new.categoryLimits ?? []
            stamp(&limits, old.categoryLimits ?? [], now, &deleted)
            new.categoryLimits = limits.isEmpty ? nil : limits
        }
        if new.customCategories != old.customCategories {
            var categories = new.customCategories ?? []
            stamp(&categories, old.customCategories ?? [], now, &deleted)
            new.customCategories = categories.isEmpty && new.customCategories == nil ? nil : categories
        }
        if new.lists != old.lists {
            let previous = Dictionary(old.lists.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            for index in new.lists.indices {
                // A brand-new list compares against an empty one, so its items count as new.
                let before = previous[new.lists[index].id]
                stamp(&new.lists[index].items, before?.items ?? [], now, &deleted)
                if new.lists[index].additionalNotes != before?.additionalNotes {
                    var notes = new.lists[index].additionalNotes ?? []
                    stamp(&notes, before?.additionalNotes ?? [], now, &deleted)
                    new.lists[index].additionalNotes = notes.isEmpty ? nil : notes
                }
            }
            stamp(&new.lists, old.lists, now, &deleted, comparing: ownFields)
        }
        if new.currency != old.currency || new.multipleCurrencies != old.multipleCurrencies {
            new.settingsUpdatedAt = now
        }
        if new.includesIncome != old.includesIncome {
            new.incomeBudgetUpdatedAt = now
        }
        if new.monthlyBudgets != old.monthlyBudgets {
            new.budgetsUpdatedAt = now
        }
        let cutoff = now.addingTimeInterval(-deletionRetention)
        deleted = deleted.filter { $0.value > cutoff }
        new.deletedRecords = deleted.isEmpty ? nil : deleted
    }

    /// Moves exchange rates saved inside entries by older versions into the shared table.
    static func normalized(_ data: FamilyData) -> FamilyData {
        var data = data.applyingAccountRemovals()
        data.inbox = unresolvedReviews(data.inbox, entries: data.entries, deleted: data.deletedRecords ?? [:])
        guard data.entries.contains(where: { $0.exchangeRates != nil }) else { return data }
        var shared = data.exchangeRates ?? [:]
        for index in data.entries.indices {
            guard let table = data.entries[index].exchangeRates else { continue }
            shared[table.day] = shared[table.day]?.fillingMissingQuotes(from: table) ?? table
            data.entries[index].rateDay = data.entries[index].rateDay ?? table.day
            data.entries[index].exchangeRates = nil
        }
        data.exchangeRates = shared
        return data
    }

    /// Two offline copies can choose different destinations for the same occurrence.
    /// A ledger entry (including one already deleted) resolves its pending review.
    private static func unresolvedReviews(_ inbox: [IncomingPayment], entries: [LedgerEntry],
                                          deleted: [String: Date]) -> [IncomingPayment] {
        guard inbox.contains(where: { $0.recurring != nil }) else { return inbox }
        let known = Set(entries.map(\.id))
        return inbox.filter { payment in
            guard let id = payment.recurring?.entryID else { return true }
            return !known.contains(id) && deleted[id.uuidString] == nil
        }
    }

    // MARK: - Helpers

    private static func ownFields(_ list: ShoppingList) -> ShoppingList {
        var list = list
        list.items = []
        list.purchaseFrequency = nil
        list.lastPurchaseActivity = nil
        list.additionalNotes = nil
        list.updatedAt = nil
        return list
    }

    private static func stamp<T: JournalRecord>(
        _ new: inout [T], _ old: [T], _ now: Date, _ deleted: inout [String: Date],
        occurrenceTimes: [String: Date] = [:],
        editedAt: ((T) -> Date)? = nil,
        comparing view: (T) -> T = { $0 }
    ) {
        guard new != old else { return }
        let previous = Dictionary(old.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var present = Set<T.ID>()
        for index in new.indices {
            let record = new[index]
            present.insert(record.id)
            guard let before = previous[record.id] else {
                // Late processing on an offline device cannot beat another phone's
                // deletion or correction of the same freshly generated occurrence.
                new[index].updatedAt = occurrenceTimes[record.journalKey] ?? now
                continue
            }
            var candidate = view(record)
            candidate.updatedAt = nil
            var baseline = view(before)
            baseline.updatedAt = nil
            if candidate != baseline { new[index].updatedAt = editedAt?(before) ?? now }
        }
        for record in old where !present.contains(record.id) {
            deleted[record.journalKey] = now
        }
    }

    /// The later choice wins; on a tie the ID decides, so both phones settle on the same list.
    private static func activeList(_ local: ActiveListChoice?, _ remote: ActiveListChoice?) -> ActiveListChoice? {
        guard let local, let remote else { return local ?? remote }
        if local.updatedAt != remote.updatedAt { return local.updatedAt > remote.updatedAt ? local : remote }
        return local.id.uuidString >= remote.id.uuidString ? local : remote
    }

    private static func prefersLocal(_ local: Date?, _ remote: Date?) -> Bool {
        (local ?? .distantPast) > (remote ?? .distantPast)
    }

    private static func newer<T: JournalRecord>(_ local: T, _ remote: T) -> T {
        local.changedAt > remote.changedAt ? local : remote
    }

    private static func account(_ local: FinanceAccount, _ remote: FinanceAccount) -> FinanceAccount {
        if local.changedAt != remote.changedAt { return newer(local, remote) }
        func key(_ account: FinanceAccount) -> (Int, String, String, Int64, String) {
            (account.isArchived ? 1 : 0, account.currency.rawValue, account.kind.rawValue, account.openingCents, account.name)
        }
        if key(local) != key(remote) { return key(local) > key(remote) ? local : remote }
        // The same account can be auto-created on both phones. Its earliest creation date is the shared baseline.
        guard let localDate = local.balanceAsOf else { return remote }
        guard let remoteDate = remote.balanceAsOf else { return local }
        return localDate < remoteDate ? local : remote
    }

    private static func list(_ local: ShoppingList, _ remote: ShoppingList, deleted: [String: Date]) -> ShoppingList {
        var merged = newer(local, remote)
        merged.items = records(local.items, remote.items, deleted: deleted)
        let frequency = (local.purchaseFrequency ?? [:]).merging(remote.purchaseFrequency ?? [:], uniquingKeysWith: ShoppingFrequency.merge)
        merged.purchaseFrequency = frequency.isEmpty ? nil : frequency
        if local.lastPurchaseActivity != nil || remote.lastPurchaseActivity != nil {
            merged.lastPurchaseActivity = max(local.purchaseActivity, remote.purchaseActivity)
        }
        let notes = records(local.additionalNotes ?? [], remote.additionalNotes ?? [], deleted: deleted)
        merged.additionalNotes = notes.isEmpty ? nil : notes
        return merged
    }

    private static func records<T: JournalRecord>(
        _ local: [T], _ remote: [T], deleted: [String: Date],
        merging: ((T, T) -> T)? = nil
    ) -> [T] {
        if local == remote && deleted.isEmpty { return local }
        let ours = Dictionary(local.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let theirs = Dictionary(remote.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        // The remote order, with records only this copy has placed after the record they follow here.
        // A restored item or list then keeps its place instead of moving to the end.
        var leading: [T.ID] = []
        var following: [T.ID: [T.ID]] = [:]
        var anchor: T.ID?
        for record in local {
            if theirs[record.id] != nil {
                anchor = record.id
            } else if let anchor {
                following[anchor, default: []].append(record.id)
            } else {
                leading.append(record.id)
            }
        }
        var order = leading
        order.reserveCapacity(local.count + remote.count)
        for record in remote {
            order.append(record.id)
            order += following.removeValue(forKey: record.id) ?? []
        }
        var visited = Set<T.ID>()
        var result: [T] = []
        result.reserveCapacity(max(local.count, remote.count))
        for id in order where visited.insert(id).inserted {
            let resolved: T
            switch (ours[id], theirs[id]) {
            case let (mine?, incoming?):
                resolved = mine == incoming ? mine : (merging?(mine, incoming) ?? newer(mine, incoming))
            case let (mine?, nil): resolved = mine
            case let (nil, incoming?): resolved = incoming
            case (nil, nil): continue
            }
            if let removedAt = deleted[resolved.journalKey], removedAt >= resolved.changedAt { continue }
            result.append(resolved)
        }
        return result
    }

    private static func mergedDeletions(_ local: [String: Date]?, _ remote: [String: Date]?) -> [String: Date] {
        (local ?? [:]).merging(remote ?? [:]) { max($0, $1) }
    }

    private static func mergedRates(
        _ local: [String: ExchangeRateTable]?, _ remote: [String: ExchangeRateTable]?
    ) -> [String: ExchangeRateTable]? {
        guard local != nil || remote != nil else { return nil }
        return (local ?? [:]).merging(remote ?? [:]) { $0.fillingMissingQuotes(from: $1) }
    }
}
