import Foundation
import Testing
@testable import Ryadom

@Suite("Счета и переводы")
struct FinanceAccountTests {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("ryadom-accounts-\(UUID())")

    @Test func optionalAccountsKeepHistoryAndUseTheSelectedPrimaryForNewOperations() throws {
        let store = makeStore()
        defer { try? FileManager.default.removeItem(at: folder) }
        let older = LedgerEntry(cents: 500, categoryID: "home")
        #expect(!store.usesAccounts)
        #expect(store.data.accounts == nil)
        #expect(store.save(older))
        #expect(store.entries[0].accountID == nil)

        store.setUsesAccounts(true)
        let main = try #require(store.primaryAccount)
        #expect(store.history(in: nil, categoryID: nil, accountID: main.id, matching: OperationSearch("")).isEmpty)
        #expect(store.accountBalances().amounts[main.id] == 0)
        let cash = try add("Наличные дома", currency: .byn, opening: 10_000, to: store)
        store.setPrimaryAccount(cash.id)
        let income = LedgerEntry(cents: 1_000, kind: .income, categoryID: IncomeCategory.other.rawValue)
        #expect(store.save(income))
        #expect(store.entries.first { $0.id == income.id }?.accountID == cash.id)
        #expect(store.accountBalances().amounts[cash.id] == 11_000)
        store.archiveAccount(cash.id)
        #expect(store.activeAccounts.contains { $0.id == cash.id })
        store.archiveAccount(main.id)
        #expect(!store.activeAccounts.contains { $0.id == main.id })

        store.setUsesAccounts(false)
        let saved = try #require(store.entries.first { $0.id == income.id })
        var edit = income
        edit.note = "Доплата"
        #expect(store.save(edit))
        #expect(store.entries.first { $0.id == income.id }?.accountID == saved.accountID)
        #expect(store.flush())
        let reopened = makeStore()
        #expect(!reopened.usesAccounts)
        reopened.setUsesAccounts(true)
        #expect(reopened.primaryAccount?.id == cash.id)
        #expect(reopened.accountBalances().amounts[main.id] == 0)
        #expect(reopened.accountBalances().amounts[cash.id] == 11_000)
    }

    @Test func transferPostsTwoAmountsWithoutChangingBudgetAndDeletesAsOneEntry() throws {
        let store = makeStore()
        defer { try? FileManager.default.removeItem(at: folder) }
        store.setUsesAccounts(true)
        store.setIncludesIncome(true)
        let main = try #require(store.primaryAccount)
        let savings = try add("Вклад", currency: .eur, opening: 25_000, to: store)
        let expense = LedgerEntry(cents: 100, categoryID: "home")
        #expect(store.save(expense))
        let day = expense.date
        let month = ExpensePeriod.month.interval(containing: day)
        store.setBudget(25_000, for: day)
        let before = store.budgetTotals(in: month)

        let transfer = LedgerEntry(cents: 35_500, kind: .transfer, categoryID: "other", date: day, currency: .byn,
                                   accountID: main.id, transfer: AccountTransfer(destinationID: savings.id, cents: 10_000, currency: .eur))
        #expect(store.save(transfer))
        #expect(store.accountBalances().amounts == [main.id: -35_600, savings.id: 35_000])
        let totals = store.budgetTotals(in: month)
        #expect(totals.spent == before.spent && totals.received == before.received)
        #expect(totals.pending.isEmpty)
        #expect(totals.remaining(budget: 25_000) == 24_900)
        #expect(!store.canChangeCurrency(of: savings.id))

        var invalid = transfer
        invalid.id = UUID()
        invalid.transfer = AccountTransfer(destinationID: main.id, cents: 35_500, currency: .byn)
        #expect(!store.save(invalid))
        #expect(store.entries.count == 2)

        let deletion = try #require(store.deleteEntry(transfer.id))
        #expect(store.accountBalances().amounts == [main.id: -100, savings.id: 25_000])
        store.restore(deletion)
        #expect(store.accountBalances().amounts == [main.id: -35_600, savings.id: 35_000])
        store.archiveAccount(savings.id)
        #expect(store.accountBalances().amounts[main.id] == -100)
        #expect(store.accountBalances().amounts[savings.id] == 35_000)
    }

    @Test @MainActor func editingLoadedAccountUpdatesCachedBalanceAndSurvivesExchangeWithAnOlderCopy() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let id = FinanceAccount.originalID
        var old = FamilyData.empty
        let oldAccount = FinanceAccount(id: id, name: "", kind: .card, currency: .byn, openingCents: 20_000,
                                        updatedAt: .now.addingTimeInterval(60))
        old.accounts = [oldAccount]
        old.accountSettings = AccountSettings(enabled: true, primaryID: id)
        old.entries = [LedgerEntry(cents: 1_500, categoryID: "home", date: .now.addingTimeInterval(-60), accountID: id)]
        for name in ["journal.json", "other.json"] {
            #expect(JournalStorage(url: folder.appendingPathComponent(name)).write(old))
        }
        let store = makeStore()
        let otherPhone = makeStore("other.json")
        #expect(store.accountBalances().amounts[id] == 18_500)
        #expect(otherPhone.accountBalances().amounts[id] == 18_500)
        let account = try #require(store.primaryAccount)
        let corrected = try #require(FinanceAccount.parseBalance("−1\u{202F}200,50"))
        #expect(corrected == -120_050)
        #expect(store.saveAccount(replacing: account, name: account.title, kind: .card, currency: .byn, balanceCents: corrected))
        #expect(store.primaryAccount?.name == "")
        #expect(store.accountBalances().amounts[id] == corrected)

        let engine = FolderSync()
        let file = folder.appendingPathComponent("Ryadom-journal.json")
        let connected = try await engine.exchange(at: file, connection: FolderConnection(name: "Family", bookmark: Data()),
                                                  local: old, localChanged: true, adoptInitialJournal: false)
        #expect(try version(of: file) == 10)
        let write = try await engine.exchange(at: file, connection: connected.connection, local: store.data,
                                              localChanged: true, adoptInitialJournal: false)
        #expect(write.journal?.accounts?.first?.openingCents == corrected)
        let receive = try await engine.exchange(at: file, connection: connected.connection, local: otherPhone.data,
                                                localChanged: false, adoptInitialJournal: false)
        await otherPhone.applySyncedData(try #require(receive.journal))
        #expect(otherPhone.accountBalances().amounts[id] == corrected)
        #expect(otherPhone.flush())
        #expect(makeStore("other.json").accountBalances().amounts[id] == corrected)
        #expect(try version(of: file) == 12)
    }

    @Test func openingEditSurvivesMatchingLegacyNamesAndKeepsChangesReceivedWhileTheFormWasOpen() throws {
        let store = makeStore()
        defer { try? FileManager.default.removeItem(at: folder) }
        store.setUsesAccounts(true)
        let account = try add("Сбережения", currency: .byn, opening: 1_000, to: store)
        let other = try add("Резерв", currency: .byn, opening: 2_000, to: store)
        store.update { data in
            // Offline renames and an exchange can leave two accounts with the same name.
            data.accounts = data.accounts?.map { item in
                var item = item
                if item.id == other.id { item.name = account.name }
                if item.id == account.id { item.kind = .deposit }
                return item
            }
        }
        #expect(store.saveAccount(replacing: account, name: account.title, kind: account.kind,
                                  currency: account.currency, balanceCents: 3_000))
        #expect(store.accountBalances().amounts[account.id] == 3_000)
        #expect(store.accountBalances().amounts[other.id] == 2_000)
        #expect(store.accounts.first { $0.id == account.id }?.kind == .deposit)
        #expect(FinanceAccount.parseBalance("9 999 999,99") == FinanceAccount.maximumOpeningCents)
        #expect(FinanceAccount.parseBalance("10 000 000") == nil)
        #expect(FinanceAccount.parseBalance("12 34,50") == nil)
    }

    @Test func foreignOperationUsesHistoricalRateForItsAccountBalance() throws {
        let store = makeStore()
        defer { try? FileManager.default.removeItem(at: folder) }
        store.setUsesAccounts(true)
        let primary = try #require(store.primaryAccount)
        let date = Date()
        let day = ExchangeRateTable.dayKey(for: date)
        var expense = LedgerEntry(cents: 1_000, categoryID: "home", date: date, currency: .eur)
        #expect(store.save(expense))
        #expect(store.accountBalances().amounts[primary.id] == nil)
        #expect(store.accountBalances().rateDays == [day])
        expense.exchangeRates = ExchangeRateTable(day: day, quotes: ["BYN": 3.5])
        #expect(store.save(expense))
        #expect(store.accountBalances().amounts[primary.id] == -3_500)
    }

    @Test func statementMatchingScopesDuplicatesAndRetainsLegacyIDs() throws {
        let store = makeStore()
        defer { try? FileManager.default.removeItem(at: folder) }
        let visa = try parse("Visa")
        let cashStatement = try parse("Наличные")
        #expect(visa.id != cashStatement.id)
        #expect(visa.details.account == "Visa")
        var otherZone = Calendar(identifier: .gregorian)
        otherZone.timeZone = TimeZone(secondsFromGMT: 9 * 3600)!
        #expect(try parse("Visa", calendar: otherZone).id == visa.id)
        let legacyID = try #require(visa.legacyID)
        let imported = ImportedFinanceDetails(account: " ", destinationAccount: nil, destinationCents: nil,
                                              destinationCurrency: nil, fields: ["Account": "Visa"], dateOnly: nil)
        #expect(store.save(LedgerEntry(id: legacyID, cents: visa.cents, categoryID: "home", date: visa.date,
                                      currency: visa.currency, importedDetails: imported)))

        store.setUsesAccounts(true)
        #expect(store.accounts.count == 1)
        #expect(store.entries.first?.accountID == nil)
        let destination = try add("Деньги дома", currency: .byn, opening: 0, to: store)
        let source = try #require(cashStatement.details.sourceAccount(in: .byn))
        let choices = [source.id: destination.id]
        #expect(try store.importOperations([visa, cashStatement], fallbackCategoryID: "other", skippingSimilar: true, accountChoices: choices) == 1)
        #expect(store.entries.first { $0.id == cashStatement.id }?.accountID == destination.id)
        #expect(try store.importOperations([cashStatement], fallbackCategoryID: "other", skippingSimilar: false) == 0)
        #expect(store.accounts.count == 2)
    }

    @Test func legacyImportStaysInHistoryWhenSettingTheBalanceAndDeletingAnAccount() throws {
        let store = makeStore()
        defer { _ = store.flush(); try? FileManager.default.removeItem(at: folder) }
        let now = Date().addingTimeInterval(-120)
        let earlier = now.addingTimeInterval(-86_400)
        let legacy = ImportedFinanceDetails(account: "Старая карта", destinationAccount: nil, destinationCents: nil,
                                            destinationCurrency: nil, fields: nil, dateOnly: nil)
        let oldExpense = LedgerEntry(cents: 95_000, categoryID: "home", date: earlier, importedDetails: legacy)
        let oldIncome = LedgerEntry(cents: 200_000, kind: .income, categoryID: "other", date: earlier, importedDetails: legacy)
        #expect(store.save(oldExpense))
        #expect(store.save(oldIncome))

        store.setUsesAccounts(true, now: earlier.addingTimeInterval(60))
        let primary = try #require(store.primaryAccount)
        #expect(store.accounts.count == 1)
        #expect(store.accountBalances().amounts[primary.id] == 0)
        let beforeCreation = LedgerEntry(cents: 500, categoryID: "home", date: earlier, accountID: primary.id)
        let beforeCorrection = LedgerEntry(cents: 700, categoryID: "home", date: now.addingTimeInterval(-60), accountID: primary.id)
        #expect(store.save(beforeCreation))
        #expect(store.save(beforeCorrection))
        #expect(store.accountBalances().amounts[primary.id] == -700)

        #expect(store.saveAccount(replacing: primary, name: primary.title, kind: primary.kind, currency: .byn,
                                  balanceCents: 12_345, now: now))
        func total() -> Int64? {
            AccountBalanceSummary(accounts: store.activeAccounts, amounts: store.accountBalances().amounts,
                                  currency: .byn, now: now, rates: { _ in nil }).cents
        }
        #expect(total() == 12_345)
        let afterCorrection = LedgerEntry(cents: 345, categoryID: "home", date: now.addingTimeInterval(30), accountID: primary.id)
        #expect(store.save(afterCorrection))
        #expect(total() == 12_000)

        #expect(store.saveAccount(name: "Старая карта", kind: .card, currency: .byn, balanceCents: 6_000, now: now))
        let other = try #require(store.activeAccounts.first { $0.id != primary.id })
        let otherExpense = LedgerEntry(cents: 1_000, categoryID: "home", date: now.addingTimeInterval(30), accountID: other.id)
        #expect(store.save(otherExpense))
        let unnamedStatement = try parse("")
        #expect(try store.importOperations([unnamedStatement], fallbackCategoryID: "home", skippingSimilar: false) == 1)
        #expect(store.entries.first { $0.id == unnamedStatement.id }?.accountID == nil)
        #expect(total() == 17_000)
        #expect(store.deleteAccount(other.id, movingTo: primary.id))
        #expect(total() == 12_000)
        #expect(store.entries.count == 7)
        #expect(store.entries.first { $0.id == oldIncome.id }?.accountID == nil)
        #expect(store.entries.first { $0.id == otherExpense.id }?.accountBalanceExcluded == true)

        let adjusted = try #require(store.primaryAccount)
        let secondTime = now.addingTimeInterval(60)
        #expect(store.saveAccount(replacing: adjusted, name: adjusted.title, kind: adjusted.kind, currency: .byn,
                                  balanceCents: 8_765, now: secondTime))
        #expect(total() == 8_765)
        let lateHistory = LedgerEntry(cents: 100, categoryID: "home", date: now.addingTimeInterval(45), accountID: primary.id)
        #expect(store.save(lateHistory))
        #expect(total() == 8_765)
        let newer = LedgerEntry(cents: 765, categoryID: "home", date: secondTime.addingTimeInterval(30), accountID: primary.id)
        #expect(store.save(newer))
        #expect(total() == 8_000)
    }

    @Test func oldArchiveStaysUnassignedAndCsvRoundTripKeepsTransferDetails() throws {
        let store = makeStore()
        defer { try? FileManager.default.removeItem(at: folder) }
        let payload = #"""
        {"version":1,"transactions":[{"id":"43E17EF2-13A3-4E27-B59B-6AF27C9CE39A","kind":"transfer",
        "cents":35500,"date":"2026-09-10T12:00:00Z","currency":"BYN","category":"Перевод",
        "details":{"account":"Visa","destinationAccount":"Вклад","destinationCents":10000,"destinationCurrency":"EUR"}}]}
        """#
        let archive = try FinanceHistoryArchive.decode(Data(payload.utf8))
        #expect(try store.importOperations(archive.operations, fallbackCategoryID: "other", skippingSimilar: false) == 1)
        #expect(store.data.accounts == nil)
        store.setUsesAccounts(true)
        #expect(store.accounts.count == 1)
        #expect(store.entries.first?.accountID == nil)
        #expect(store.entries.first?.transfer == nil)

        let fresh = makeStore("fresh.json")
        fresh.setUsesAccounts(true)
        let table = try StatementReader.read(OperationExport.csv(store.entries, store: store), pdf: false)
        let rows = StatementParser.operations(in: table, mapping: StatementParser.guessMapping(table), rule: .minusIsExpense, currency: .byn)
        #expect(try fresh.importOperations(rows.operations, fallbackCategoryID: "other", skippingSimilar: true) == 1)
        let visa = try #require(fresh.accounts.first { $0.name == "Visa" })
        let deposit = try #require(fresh.accounts.first { $0.name == "Вклад" })
        let transfer = try #require(fresh.entries.first?.transfer)
        #expect(transfer == AccountTransfer(destinationID: deposit.id, cents: 10_000, currency: .eur))
        #expect(fresh.accountBalances().amounts[visa.id] == 0)
        #expect(fresh.accountBalances().amounts[deposit.id] == 0)
    }

    @Test func statementTransferKeepsItsIDWithTheOptionOff() throws {
        let csv = """
        Date;Type;Amount;Currency;Account;Destination account;Amount received;Currency received
        10.09.2026;Transfer;35;BYN;Visa;Savings;10;EUR
        """
        let table = try StatementReader.read(Data(csv.utf8), pdf: false)
        let mapping = StatementParser.guessMapping(table)
        let enabled = StatementParser.operations(in: table, mapping: mapping, rule: .allExpenses, currency: .byn, recognizesTransfers: true)
        let disabled = StatementParser.operations(in: table, mapping: mapping, rule: .allExpenses, currency: .byn)
        let transfer = try #require(enabled.operations.first)
        #expect(transfer.id == disabled.operations.first?.id)
        #expect(transfer.kind == .transfer)
        #expect(transfer.details.destinationCents == 1_000)
        #expect(transfer.details.destinationCurrency == .eur)
        #expect(disabled.operations.first?.kind == .expense)
    }

    @Test func importWarnsWhenBothSidesMapToOneAccountAndTheTransferCanBeRepaired() throws {
        let store = makeStore()
        defer { try? FileManager.default.removeItem(at: folder) }
        store.setUsesAccounts(true)
        let main = try #require(store.primaryAccount)
        let savings = try add("Savings", currency: .byn, opening: 2_000, to: store)
        let details = ImportedFinanceDetails(account: "Visa", destinationAccount: "Savings", destinationCents: 500,
                                              destinationCurrency: .byn, fields: nil, dateOnly: nil)
        let operation = StatementOperation(id: UUID(), kind: .transfer, cents: 500, currency: .byn, date: .now,
                                           note: "Transfer", category: nil, details: details)
        let source = try #require(details.sourceAccount(in: .byn))
        let destination = try #require(details.receivingAccount(in: .byn))
        let choices = [source.id: main.id, destination.id: main.id]
        #expect(store.importPreview([operation], skippingSimilar: false, accountChoices: choices).unresolvedTransfers == 1)
        #expect(try store.importOperations([operation], fallbackCategoryID: "other", skippingSimilar: false,
                                          accountChoices: choices) == 1)
        #expect(store.accountBalances().unresolvedTransfers == 1)
        #expect(store.accountBalances().amounts[savings.id] == 2_000)

        var corrected = try #require(store.entries.first)
        corrected.transfer = AccountTransfer(destinationID: savings.id, cents: 500, currency: .byn)
        #expect(store.save(corrected))
        #expect(store.entries.count == 1)
        #expect(store.entries.first?.importedDetails == details)
        #expect(store.accountBalances().unresolvedTransfers == 0)
        #expect(store.accountBalances().amounts[main.id] == -500)
        #expect(store.accountBalances().amounts[savings.id] == 2_500)
        #expect(parseMoney("10000000000,00", maximumCents: FinanceHistoryArchive.maximumCents) == FinanceHistoryArchive.maximumCents)
        #expect(parseMoney("10000000000,01", maximumCents: FinanceHistoryArchive.maximumCents) == nil)
    }

    @Test func labeledStatementAccountAppliesToRowsInCsvAndPdf() throws {
        let csv = "Account: Visa;;;\nDate;Description;Amount;Currency\n10.09.2026;Taxi;-10,00;BYN\n"
        let tables = [
            try StatementReader.read(Data(csv.utf8), pdf: false),
            try StatementReader.table(fromLines: ["Счёт: Visa", "10.09.2026 Taxi -10,00 BYN"])
        ]
        for table in tables {
            let mapping = StatementParser.guessMapping(table)
            let parsed = StatementParser.operations(in: table, mapping: mapping, rule: .minusIsExpense, currency: .byn)
            #expect(parsed.operations.first?.details.account == "Visa")
        }
    }

    @Test func twoOfflineImportsAndAccountEditsConvergeWithoutDuplicates() throws {
        let phoneA = makeStore("a.json")
        let phoneB = makeStore("b.json")
        defer { try? FileManager.default.removeItem(at: folder) }
        let row = try parse("Visa")
        phoneA.setUsesAccounts(true)
        phoneB.setUsesAccounts(true)
        let visa = try add("VISA", currency: .byn, opening: 20_000, to: phoneA)
        for phone in [phoneA, phoneB] {
            #expect(try phone.importOperations([row], fallbackCategoryID: "other", skippingSimilar: false) == 1)
        }
        let merged = JournalMerge.combine(local: phoneA.data, remote: phoneB.data)
        #expect(merged == JournalMerge.combine(local: phoneB.data, remote: phoneA.data))
        #expect(merged.entries.count == 1)
        #expect(merged.entries.first?.accountID == visa.id)
        #expect(merged.accounts?.count == 2)
        #expect(merged.accounts?.first { $0.id == visa.id }?.openingCents == 20_000)

        let beforeArchive = phoneA.data
        phoneA.archiveAccount(visa.id)
        let archived = JournalMerge.combine(local: phoneA.data, remote: beforeArchive)
        #expect(archived.accounts?.first { $0.id == visa.id }?.isArchived == true)
        #expect(archived.entries.first?.accountID == visa.id)
    }

    @Test func changingPrimaryOnAnotherPhoneDoesNotReenableAccounts() throws {
        let store = makeStore()
        defer { try? FileManager.default.removeItem(at: folder) }
        store.setUsesAccounts(true)
        let savings = try add("Сбережения", currency: .eur, opening: 0, to: store)
        let baseline = store.data
        var off = baseline
        off.accountSettings?.enabled = false
        JournalMerge.stamp(&off, comparedTo: baseline, at: Date().addingTimeInterval(10))
        var changedPrimary = baseline
        changedPrimary.accountSettings?.primaryID = savings.id
        JournalMerge.stamp(&changedPrimary, comparedTo: baseline, at: Date().addingTimeInterval(20))
        let merged = JournalMerge.combine(local: off, remote: changedPrimary)
        #expect(merged == JournalMerge.combine(local: changedPrimary, remote: off))
        #expect(merged.accountSettings?.enabled == false)
        #expect(merged.accountSettings?.primaryID == savings.id)
    }

    @Test func folderKeepsOldVersionUntilDatedAccountsAreUsedAndPreservesThemWhenDisabled() async throws {
        let store = makeStore()
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appendingPathComponent("Ryadom-journal.json")
        let engine = FolderSync()
        let connection = FolderConnection(name: "Family", bookmark: Data())
        let first = try await engine.exchange(at: file, connection: connection, local: store.data, localChanged: true, adoptInitialJournal: false)
        #expect(try version(of: file) == 6)

        store.setCategoryLimits(["home": 20_000])
        let limits = try await engine.exchange(at: file, connection: first.connection, local: store.data, localChanged: true, adoptInitialJournal: false)
        #expect(try version(of: file) == 9)

        store.setUsesAccounts(true)
        let primary = try #require(store.primaryAccount)
        let deposit = try add("Вклад", currency: .eur, opening: 5_000, to: store)
        #expect(store.save(LedgerEntry(cents: 1_000, kind: .transfer, categoryID: "other", currency: .byn, accountID: primary.id,
                                      transfer: AccountTransfer(destinationID: deposit.id, cents: 300, currency: .eur))))
        store.setUsesAccounts(false)
        let written = try await engine.exchange(at: file, connection: limits.connection, local: store.data, localChanged: true, adoptInitialJournal: false)
        #expect(try version(of: file) == 12)
        let joining = FolderConnection(name: "Family", bookmark: Data(), requiresExistingJournal: true)
        let otherPhone = try await engine.exchange(at: file, connection: joining, local: .empty, localChanged: false, adoptInitialJournal: true)
        #expect(otherPhone.journal == written.journal)
        #expect(otherPhone.journal?.accountSettings?.enabled == false)
        #expect(otherPhone.journal?.entries.first?.transfer?.cents == 300)
        #expect(otherPhone.journal?.categoryLimits?.first?.cents == 20_000)
    }

    private func makeStore(_ name: String = "journal.json") -> FamilyStore {
        FamilyStore(defaults: UserDefaults(suiteName: "accounts-\(UUID())")!,
                    storage: JournalStorage(url: folder.appendingPathComponent(name)))
    }

    private func add(_ name: String, currency: Currency, opening: Int64, to store: FamilyStore) throws -> FinanceAccount {
        #expect(store.saveAccount(name: name, kind: .cash, currency: currency, balanceCents: opening))
        return try #require(store.accounts.first { $0.name == name })
    }

    private func parse(_ name: String, calendar: Calendar = .current) throws -> StatementOperation {
        let table = try StatementReader.read(Data("Date;Amount;Currency;Description;Account\n10.09.2026;-10;BYN;Taxi;\(name)\n".utf8), pdf: false)
        let parsed = StatementParser.operations(in: table, mapping: StatementParser.guessMapping(table), rule: .minusIsExpense,
                                                currency: .byn, calendar: calendar)
        return try #require(parsed.operations.first)
    }

    private func version(of file: URL) throws -> Int? {
        let json = try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any]
        return json?["version"] as? Int
    }
}
