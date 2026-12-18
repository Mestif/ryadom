import Foundation
import Testing
@testable import Ryadom

/// «Экспорт CSV»: a file Excel opens in Russian, and «Импорт операций» reads it back without duplicates.
struct OperationExportTests {
    private let file = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID()).json")
    private let freshFile = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID()).json")
    private let suite = "operation-export-\(UUID())"

    @Test func exportThenImportAddsNothingAndRestoresAFreshJournal() throws {
        let defaults = UserDefaults(suiteName: suite)!
        defer {
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: file)
            try? FileManager.default.removeItem(at: freshFile)
        }
        let store = FamilyStore(defaults: defaults, storage: JournalStorage(url: file))
        store.setMyName("Мама")
        let day = ExchangeRateTable.dayKey(for: at(240))
        let entries = [
            LedgerEntry(cents: 123_456, categoryID: "groceries", date: at(60), note: "Магазин \"Корона\"; чек\nвторая строка\r\nтретья"),
            LedgerEntry(cents: 600_000, kind: .income, categoryID: IncomeCategory.salary.rawValue, date: at(120), note: "Зарплата"),
            LedgerEntry(cents: 5_000, kind: .transfer, categoryID: "other", date: at(180), note: "=SUM(A1)"),
            LedgerEntry(cents: 1_240, categoryID: "transport", date: at(240), note: "Taxi", currency: .eur,
                        exchangeRates: ExchangeRateTable(day: day, quotes: ["BYN": 3.5])),
            LedgerEntry(cents: 999, categoryID: "home", date: at(300), note: "Лампа",
                        importedDetails: ImportedFinanceDetails(account: "Карта *1234", destinationAccount: nil, destinationCents: nil,
                                                                destinationCurrency: nil, fields: nil, dateOnly: true))
        ]
        for entry in entries { store.save(entry) }

        let data = OperationExport.csv(store.entries, store: store)
        #expect(data.starts(with: [0xEF, 0xBB, 0xBF]), "UTF-8 with BOM for Excel")
        let text = try #require(String(data: data.dropFirst(3), encoding: .utf8))
        #expect(text.contains(";1234,56;BYN;1234,56;"), "«;» between columns, a comma before kopecks")
        #expect(text.contains(";12,40;EUR;43,40;"), "The amount in the main currency when the rate is known")
        #expect(text.contains("'=SUM(A1)"), "A formula is shown as text")
        #expect(text.contains("Карта *1234") && text.contains("Мама"))

        let table = try StatementReader.read(data, pdf: false)
        let mapping = StatementParser.guessMapping(table)
        #expect(mapping.id == 9)
        let parsed = StatementParser.operations(in: table, mapping: mapping, rule: StatementParser.guessSignRule(table, mapping), currency: .byn)
        #expect(parsed.skipped == 0 && parsed.unknownCurrency == 0)
        #expect(Set(parsed.operations.map(\.id)) == Set(store.entries.map(\.id)))
        for operation in parsed.operations {
            let entry = try #require(store.entries.first { $0.id == operation.id })
            #expect(operation.kind == entry.kind)
            #expect(operation.cents == entry.cents)
            #expect(operation.currency == entry.displayCurrency)
            #expect(operation.note == entry.note)
            if entry.importedDetails?.dateOnly != true { #expect(operation.date == entry.date) }
        }

        // The same journal: everything is already there.
        let preview = store.importPreview(parsed.operations, skippingSimilar: false)
        #expect(preview.alreadyAdded == entries.count && preview.new.isEmpty)
        #expect(try store.importOperations(parsed.operations, fallbackCategoryID: "other", skippingSimilar: false) == 0)
        #expect(store.entries.count == entries.count)

        // A fresh journal gets the same records once.
        let fresh = FamilyStore(defaults: defaults, storage: JournalStorage(url: freshFile))
        #expect(try fresh.importOperations(parsed.operations, fallbackCategoryID: "other", skippingSimilar: true) == entries.count)
        #expect(Set(fresh.entries.map(\.id)) == Set(store.entries.map(\.id)))
        #expect(fresh.entries.first { $0.id == entries[2].id }?.kind == .transfer)
        #expect(fresh.entries.first { $0.id == entries[0].id }?.categoryID == "groceries")
        #expect(fresh.entries.first { $0.id == entries[1].id }?.categoryID == IncomeCategory.salary.rawValue)
        #expect(fresh.data.customCategories == nil)
        #expect(try fresh.importOperations(parsed.operations, fallbackCategoryID: "other", skippingSimilar: true) == 0)
    }

    @Test func periodsAndNames() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Minsk")!
        let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 3, hour: 10))!
        let from = calendar.date(from: DateComponents(year: 2026, month: 11, day: 1, hour: 18))!

        #expect(ExportPeriod.thisMonth.fileName(now: now, from: from, to: now, calendar: calendar).hasSuffix("-2026-12.csv"))
        #expect(ExportPeriod.lastMonth.fileName(now: now, from: from, to: now, calendar: calendar).hasSuffix("-2026-11.csv"))
        #expect(ExportPeriod.thisYear.fileName(now: now, from: from, to: now, calendar: calendar).hasSuffix("-2026.csv"))
        #expect(ExportPeriod.custom.fileName(now: now, from: from, to: now, calendar: calendar).hasSuffix("-2026-11-01–2026-12-03.csv"))
        #expect(ExportPeriod.all.interval(now: now, from: from, to: now, calendar: calendar) == nil)

        let custom = ExportPeriod.custom.interval(now: now, from: now, to: from, calendar: calendar)!
        #expect(custom.start == calendar.startOfDay(for: from), "Either order, whole days")
        #expect(custom.end == calendar.date(from: DateComponents(year: 2026, month: 12, day: 4)))
        #expect(OperationExport.amount(123_456) == "1234,56")
        #expect(OperationExport.amount(5) == "0,05")
    }
}
