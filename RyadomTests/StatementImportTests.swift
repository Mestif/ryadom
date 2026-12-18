import Foundation
import PDFKit
import Testing
import UIKit
@testable import Ryadom

@Suite("Импорт выписок")
struct StatementImportTests {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    let suite = "ryadom-tests-\(UUID().uuidString)"
    var defaults: UserDefaults { UserDefaults(suiteName: suite)! }
    var storage: JournalStorage { JournalStorage(url: directory.appendingPathComponent("journal.json"), delay: 0) }

    private func day(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 12, _ minute: Int = 0) -> Date {
        Calendar.current.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    private func parse(_ text: String, currency: Currency = .byn) throws -> (StatementTable, StatementMapping, StatementParseResult) {
        let table = try StatementReader.table(fromCSV: text)
        let mapping = StatementParser.guessMapping(table)
        let rule = StatementParser.guessSignRule(table, mapping)
        return (table, mapping, StatementParser.operations(in: table, mapping: mapping, rule: rule, currency: currency))
    }

    @Test func bankCSVInWindows1251WithPreamble() throws {
        let text = """
        Выписка по счёту BY00 0000;Валюта;BYN;Владелец;Иван
        Период: 01.11.2026 – 30.11.2026;;;;
        Дата операции;Описание;Сумма;Валюта;Остаток
        03.11.2026 09:14;Евроопт Минск;-48,20;BYN;1 951,80
        05.11.2026;Зарплата;2 400,00;BYN;4 339,40
        07.11.2026 13:30;"Аптека; ночная";-1 023,75;EUR;3 315,65
        Итого;;-1 071,95;;
        """
        let data = try #require(text.data(using: .windowsCP1251))
        let table = try StatementReader.read(data, pdf: false)
        #expect(table.headers == ["Дата операции", "Описание", "Сумма", "Валюта", "Остаток"])
        let mapping = StatementParser.guessMapping(table)
        #expect(mapping.date == 0 && mapping.description == 1 && mapping.amount == 2 && mapping.currency == 3)
        let result = StatementParser.operations(in: table, mapping: mapping, rule: .minusIsExpense, currency: .byn)
        #expect(result.operations.map(\.cents) == [4820, 240_000, 102_375])
        #expect(result.operations.map(\.kind) == [.expense, .income, .expense])
        #expect(result.operations.map(\.currency) == [.byn, .byn, .eur])
        #expect(result.operations[0].date == day(2026, 11, 3, 9, 14))
        #expect(result.operations[1].details.dateOnly == true)
        #expect(result.operations[2].note == "Аптека; ночная")
        #expect(result.operations[0].details.fields == ["Остаток": "1 951,80"])
        #expect(result.skipped == 0)
    }

    @Test func appExportWithCommasQuotesAndSeparateColumns() throws {
        let text = """
        Date,Payee,Category,Money Out,Money In,Notes
        2026-12-01,"Coffee, Inc.",Кафе,4.50,,"said ""hi\"\"\"
        2026-12-02,Employer,,,"1,250.00",
        2026-12-03,Shop,Продукты,12.00,,
        """
        let (_, mapping, result) = try parse(text, currency: .usd)
        #expect(mapping.usesSplitAmounts && mapping.category == 2 && mapping.description == 1)
        #expect(result.operations.map(\.cents) == [450, 125_000, 1200])
        #expect(result.operations.map(\.kind) == [.expense, .income, .expense])
        #expect(result.operations.map(\.category) == ["Кафе", nil, "Продукты"])
        #expect(result.operations[0].note == "Coffee, Inc.")
        #expect(result.operations[0].details.fields?["Notes"] == "said \"hi\"")
        #expect(result.operations.allSatisfy { $0.currency == .usd })
    }

    @Test func amountsInEveryCommonNotation() {
        let cases: [(String, String?)] = [
            ("-48,20", "-48.2"), ("1 234,56", "1234.56"), ("1\u{00a0}234,56 BYN", "1234.56"), ("1,234.56", "1234.56"),
            ("1.234,56", "1234.56"), ("(12.50)", "-12.5"), ("12.50-", "-12.5"), ("\u{2212}7,00", "-7"), ("+3", "3"),
            ("$4.99", "4.99"), ("15 руб.", "15"), ("1,234", "1234"), ("Евроопт", nil), ("", nil), ("4 шт.", nil)
        ]
        for (text, expected) in cases {
            #expect(StatementParser.amount(text) == expected.flatMap { Decimal(string: $0) }, "\(text)")
        }
    }

    /// Wallet amounts reach the Apple Pay action as formatted text that carries the currency.
    @Test func walletAmountTextCarriesItsCurrency() {
        let cases: [(String, String, Currency)] = [
            ("12,40 BYN", "12.4", .byn), ("12,40\u{00a0}Br", "12.4", .byn), ("€3.50", "3.5", .eur),
            ("USD 1,234.00", "1234", .usd), ("1\u{202f}250,00 ₽", "1250", .rub)
        ]
        for (text, amount, currency) in cases {
            #expect(StatementParser.amount(text) == Decimal(string: amount), "\(text)")
            #expect(StatementParser.currency(in: text) == currency, "\(text)")
        }
        #expect(StatementParser.currency(in: "12,40") == nil)
    }

    @Test func monthFirstDatesAreRecognizedFromTheFile() throws {
        let text = """
        Date;Amount;Description
        12/25/2026;-10.00;Gift
        01/02/2026;-5.00;Bus
        """
        let (_, _, result) = try parse(text)
        #expect(result.operations.map(\.date) == [day(2026, 12, 25), day(2026, 1, 2)])
        let dayFirst = try parse("Дата;Сумма\n25.12.2026;-1\n01/02/2026;-2")
        #expect(dayFirst.2.operations.last?.date == day(2026, 2, 1))
    }

    @Test func positiveOnlyAmountsAreExpensesUnlessTheTypeSaysSo() throws {
        let text = """
        Дата;Тип;Сумма;Комментарий
        01.12.2026;Расход;30;Такси
        02.12.2026;Доход;500;Подработка
        """
        let (_, mapping, result) = try parse(text)
        #expect(mapping.kind == 1)
        #expect(result.operations.map(\.kind) == [.expense, .income])
    }

    @Test func pdfLinesWithContinuationsAndBalance() throws {
        let lines = [
            "ООО Банк. Выписка по карте",
            "Дата Описание Сумма Остаток",
            "01.12.2026 10:15 Евроопт Минск -48,20 1 951,80",
            "покупка по карте *1234",
            "02.12.2026 Зачисление зарплаты 2 400,00 4 351,80 BYN",
            "03.12.2026 Яндекс Go",
            "-12,40 4 339,40",
            "Страница 1 из 1",
        ]
        let table = try StatementReader.table(fromLines: lines)
        let mapping = StatementParser.guessMapping(table)
        let result = StatementParser.operations(in: table, mapping: mapping, rule: .minusIsExpense, currency: .byn)
        #expect(result.operations.map(\.cents) == [4820, 240_000, 1240])
        #expect(result.operations.map(\.kind) == [.expense, .income, .expense])
        #expect(result.operations[0].note == "Евроопт Минск покупка по карте *1234")
        #expect(result.operations[2].note == "Яндекс Go")
    }

    @Test func renderedPDFIsReadBack() throws {
        let renderer = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 595, height: 842))
        let data = renderer.pdfData { context in
            context.beginPage()
            let text = "Выписка\n01.12.2026 Магазин -15,30 984,70\n02.12.2026 Кафе -7,50 977,20\n"
            (text as NSString).draw(in: CGRect(x: 40, y: 40, width: 515, height: 700), withAttributes: [.font: UIFont.systemFont(ofSize: 12)])
        }
        let table = try StatementReader.read(data, pdf: true)
        let result = StatementParser.operations(in: table, mapping: StatementParser.guessMapping(table), rule: .minusIsExpense, currency: .byn)
        #expect(result.operations.map(\.cents) == [1530, 750])
        #expect(result.operations.map(\.note) == ["Магазин", "Кафе"])

        let empty = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 100, height: 100)).pdfData { $0.beginPage() }
        #expect(throws: StatementReadError.noTextInPDF) { try StatementReader.read(empty, pdf: true) }
    }

    @Test func importingTheSameFileTwiceAddsNothing() throws {
        let text = "Дата;Описание;Сумма\n01.12.2026;Евроопт;-10,00\n01.12.2026;Евроопт;-10,00\n"
        let operations = try parse(text).2.operations
        #expect(Set(operations.map(\.id)).count == 2)
        #expect(try parse(text).2.operations.map(\.id) == operations.map(\.id))

        let store = FamilyStore(defaults: defaults, storage: storage)
        #expect(try store.importOperations(operations, fallbackCategoryID: Category.other.rawValue, skippingSimilar: false) == 2)
        #expect(try store.importOperations(operations, fallbackCategoryID: Category.other.rawValue, skippingSimilar: false) == 0)
        #expect(store.importPreview(operations, skippingSimilar: false).alreadyAdded == 2)
    }

    @Test func similarEntriesAreSkippedAndCategoriesFollowTheDescription() throws {
        let store = FamilyStore(defaults: defaults, storage: storage)
        store.save(LedgerEntry(cents: 1000, categoryID: Category.groceries.rawValue, date: day(2026, 11, 20, 9), note: "EVROOPT MINSK 1234"))
        store.save(LedgerEntry(cents: 450, categoryID: Category.family.rawValue, date: day(2026, 12, 1, 8), note: "Кофе"))

        let text = """
        Дата;Описание;Сумма
        01.12.2026 18:00;Кофейня;-4,50
        02.12.2026;Evroopt Minsk 5678;-25,00
        03.12.2026;Новое место;-7,00
        """
        let operations = try parse(text).2.operations
        let preview = store.importPreview(operations, skippingSimilar: true)
        #expect(preview.similar == 1 && preview.new.count == 2)
        #expect(store.importPreview(operations, skippingSimilar: false).new.count == 3)

        #expect(try store.importOperations(operations, fallbackCategoryID: Category.home.rawValue, skippingSimilar: true) == 2)
        let added = store.entries.filter { $0.importedDetails != nil }.sorted { $0.date < $1.date }
        #expect(added.map(\.categoryID) == [Category.groceries.rawValue, Category.home.rawValue])
    }

    @Test func categoryNamedInTheFileIsFoundOrCreated() throws {
        let store = FamilyStore(defaults: defaults, storage: storage)
        let text = "Date,Category,Amount\n2026-12-01,продукты,-3\n2026-12-02,Кино,-9\n2026-12-03,кино,-4\n"
        let operations = try parse(text).2.operations
        #expect(try store.importOperations(operations, fallbackCategoryID: Category.other.rawValue, skippingSimilar: true) == 3)
        let cinema = try #require(store.categories.first { $0.title == "Кино" })
        #expect(store.entries.map(\.categoryID).sorted() == [Category.groceries.rawValue, cinema.id, cinema.id].sorted())
        #expect(store.categories.count { $0.title.lowercased() == "кино" } == 1)
    }

    @Test func incomeCategoryUsesItsOwnCategoryNamesAcrossAppLanguages() throws {
        let store = FamilyStore(defaults: defaults, storage: storage)
        let text = """
        Date,Category,Amount
        2026-12-01,Salary,100
        2026-12-02,Regalo,50
        2026-12-03,Продукты,20
        2026-12-04,,10
        2026-12-05,продукты,-5
        """
        let operations = try parse(text).2.operations
        #expect(try store.importOperations(operations, fallbackCategoryID: Category.home.rawValue, skippingSimilar: false) == 5)
        let categories = store.entries.sorted { $0.date < $1.date }.map(\.categoryID)
        #expect(categories == [IncomeCategory.salary.rawValue, IncomeCategory.gift.rawValue,
                               IncomeCategory.other.rawValue, IncomeCategory.other.rawValue, Category.groceries.rawValue])
        #expect(store.data.customCategories == nil)
    }
}
