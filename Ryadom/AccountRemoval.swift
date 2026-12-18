import Foundation

struct AccountRemovalSummary {
    var operations = 0
    var transfers = 0

    var isEmpty: Bool { operations == 0 && transfers == 0 }

    init(accountID: UUID, entries: [LedgerEntry]) {
        for entry in entries {
            if entry.kind == .transfer {
                if entry.accountID == accountID || entry.transfer?.destinationID == accountID { transfers += 1 }
            } else if entry.accountID == accountID {
                operations += 1
            }
        }
    }
}

extension FamilyData {
    /// Also used after merging. An offline phone might have recorded another operation on the removed account.
    func applyingAccountRemovals() -> Self {
        let removed = removedAccountIDs
        guard !removed.isEmpty else { return self }
        var result = self
        let originals = accounts ?? []
        var remaining = originals.filter { !removed.contains($0.id) }
        if remaining.isEmpty {
            // Both phones can choose a different primary and then remove the old one while offline.
            var suffix = 0
            var id = StatementParser.stableID("replacement-primary|\(suffix)")
            while removed.contains(id) {
                suffix += 1
                id = StatementParser.stableID("replacement-primary|\(suffix)")
            }
            let createdAt = accountRemovals?.values.filter { !$0.isRestored }.map(\.changedAt).max()
            remaining = [FinanceAccount(id: id, name: "", kind: .card, currency: currency ?? .byn,
                                        openingCents: 0, updatedAt: .distantPast, balanceAsOf: createdAt)]
        }
        result.accounts = remaining
        let known = Set(remaining.map(\.id))
        let sorted = remaining.sorted { $0.id.uuidString < $1.id.uuidString }
        let preferred = sorted.first { $0.id == accountSettings?.primaryID && !$0.isArchived }
            ?? sorted.first { !$0.isArchived } ?? sorted.first

        func replacement(for removedID: UUID) -> UUID? {
            var candidate = removedID
            var visited = Set<UUID>()
            while removed.contains(candidate), visited.insert(candidate).inserted,
                  let next = accountRemovals?[candidate.uuidString]?.replacementID {
                candidate = next
            }
            return known.contains(candidate) ? candidate : preferred?.id
        }

        if let primary = accountSettings?.primaryID, removed.contains(primary) {
            let next = replacement(for: primary)
            result.accountSettings?.primaryID = remaining.first { $0.id == next && !$0.isArchived }?.id ?? preferred?.id ?? primary
        }

        result.entries = entries.compactMap { entry in
            if entry.kind == .transfer {
                if entry.accountID.map(removed.contains) == true || entry.transfer.map({ removed.contains($0.destinationID) }) == true {
                    return nil
                }
            } else if let source = entry.accountID, removed.contains(source) {
                var moved = entry
                moved.accountID = replacement(for: source)
                moved.accountBalanceExcluded = true
                return moved
            }
            return entry
        }
        return result
    }
}

extension FamilyStore {
    func canDeleteAccount(_ id: UUID) -> Bool {
        usesAccounts && !journalNeedsRecovery && primaryAccount?.id != id && accounts.contains { $0.id == id }
    }

    func accountRemovalSummary(_ id: UUID) -> AccountRemovalSummary {
        AccountRemovalSummary(accountID: id, entries: data.entries)
    }

    func deleteEmptyAccount(_ id: UUID) -> Deletion? {
        guard accountRemovalSummary(id).isEmpty,
              let replacement = primaryAccount,
              let accounts = data.accounts, let index = accounts.firstIndex(where: { $0.id == id }),
              deleteAccount(id, movingTo: replacement.id) else { return nil }
        return Deletion(record: .account(accounts[index], index: index))
    }

    @discardableResult
    func deleteAccount(_ id: UUID, movingTo replacementID: UUID) -> Bool {
        guard canDeleteAccount(id), id != replacementID,
              activeAccounts.contains(where: { $0.id == replacementID }) else { return false }
        update { journal in
            let old = journal.accountRemovals?[id.uuidString]?.changedAt ?? .distantPast
            let time = max(.now, Date(timeIntervalSinceReferenceDate: old.timeIntervalSinceReferenceDate.nextUp))
            var removals = journal.accountRemovals ?? [:]
            removals[id.uuidString] = AccountRemoval(replacementID: replacementID, changedAt: time)
            journal.accountRemovals = removals
            journal = journal.applyingAccountRemovals()
        }
        return true
    }
}
