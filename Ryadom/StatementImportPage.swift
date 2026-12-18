import SwiftUI
import UniformTypeIdentifiers

/// Adds operations from a bank statement or another finance app's export: CSV, PDF with text,
/// or the JSON prepared from «Финансы».
struct StatementImportPage: View {
    @Environment(FamilyStore.self) private var store
    @Environment(\.appPalette) private var palette
    @State private var choosingFile = false
    @State private var fileName: String?
    @State private var table: StatementTable?
    /// Operations from a JSON archive need no column choice.
    @State private var archived: [StatementOperation]?
    @State private var mapping = StatementMapping()
    @State private var rule = StatementSignRule.minusIsExpense
    @State private var fallbackCurrency = Currency.byn
    @State private var fallbackCategoryID = Category.other.rawValue
    @State private var skippingSimilar = true
    @State private var accountChoices: [UUID: UUID] = [:]
    @State private var parsed = StatementParseResult()
    @State private var preview = StatementImportPreview()
    @State private var importedCount: Int?
    @State private var problem: LocalizedStringKey?

    var body: some View {
        Form {
            fileSection
            if let table { columns(table) }
            if table != nil || archived != nil {
                rules
                if store.usesAccounts { accountMapping }
                check
            }
            if let importedCount {
                Section {
                    Label("Добавлено операций: \(importedCount)", systemImage: "checkmark.circle")
                        .accessibilityIdentifier("statement-import-success")
                }
            }
            if let problem {
                Section {
                    Text(problem).foregroundStyle(palette.warning)
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(palette.paper.ignoresSafeArea())
        .navigationTitle("Импорт операций")
        .navigationBarTitleDisplayMode(.inline)
        .fileImporter(
            isPresented: $choosingFile,
            allowedContentTypes: [.commaSeparatedText, .tabSeparatedText, .delimitedText, .plainText, .pdf, .json]
        ) { result in
            do {
                let url = try result.get()
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? .max
                guard size <= StatementReader.sizeLimit else { throw StatementReadError.tooLarge }
                load(try Data(contentsOf: url), name: url.lastPathComponent)
            } catch {
                show(error)
            }
        }
        .onAppear {
            fallbackCurrency = store.currency
            if ProcessInfo.processInfo.arguments.contains("-ryadom-ui-statement"), table == nil {
                load(Data(Self.uiSample.utf8), name: "statement.csv")
            }
        }
        .onChange(of: mapping) { refresh() }
        .onChange(of: rule) { refresh() }
        .onChange(of: fallbackCurrency) { refresh() }
        .onChange(of: skippingSimilar) { refresh() }
        .onChange(of: accountChoices) { refresh() }
        .onChange(of: store.usesAccounts) { refresh() }
    }

    // MARK: Sections

    private var fileSection: some View {
        Section {
            if let fileName {
                LabeledContent("Файл", value: fileName)
                if let table { LabeledContent("Строк в таблице", value: table.rows.count.formatted()) }
            }
            Button(fileName == nil ? "Выбрать файл" : "Выбрать другой файл") { choosingFile = true }
                .accessibilityIdentifier("statement-import-select")
        } footer: {
            Text("Подойдёт выписка банка или экспорт из приложения учёта: CSV или PDF с текстом. Перенос из «Финансов» в JSON тоже читается.")
        }
    }

    private func columns(_ table: StatementTable) -> some View {
        Section {
            column("Дата", \.date, in: table, optional: false)
            column("Время", \.time, in: table)
            Toggle("Расход и доход в разных столбцах", isOn: splitAmounts(table))
            if mapping.usesSplitAmounts {
                column("Расход", \.expense, in: table)
                column("Доход", \.income, in: table)
            } else {
                column("Сумма", \.amount, in: table, optional: false)
                column("Тип операции", \.kind, in: table)
            }
            column("Валюта", \.currency, in: table)
            column("Описание", \.description, in: table)
            column("Категория", \.category, in: table)
            if store.usesAccounts {
                column("Счёт", \.account, in: table)
                column("Счёт получателя", \.destinationAccount, in: table)
                column("Сумма зачисления", \.destinationAmount, in: table)
                column("Валюта зачисления", \.destinationCurrency, in: table)
            }
        } header: {
            Text("Столбцы")
        } footer: {
            Text(table.source == .pdf
                ? "Из PDF берутся строки с датой и суммой. Если сумм в строке несколько, выберите ту, что относится к операции, а не остаток."
                : "Столбцы угаданы по заголовкам. Поправьте, если что-то не так: рядом с названием — значение из первой строки.")
        }
    }

    @ViewBuilder private var accountMapping: some View {
        let sources = statementAccounts
        if !sources.isEmpty {
            Section("Сопоставление счетов") {
                ForEach(sources) { source in
                    let match = store.statementAccountMatch(source)
                    Picker(selection: Binding(
                        get: { accountChoices[source.id] },
                        set: { accountChoices[source.id] = $0 }
                    )) {
                        if let match {
                            Text("Авто · \(match.title)").tag(UUID?.none)
                        } else {
                            Text("Создать счёт").tag(UUID?.none)
                        }
                        ForEach(store.activeAccounts.filter { $0.currency == source.currency }) { account in
                            Text(account.title).tag(Optional(account.id))
                        }
                    } label: {
                        Text("\(source.name) · \(source.currency.rawValue)")
                    }
                    .listPickerAtAccessibilitySizes()
                }
            }
        }
    }

    private var statementAccounts: [StatementAccount] {
        var seen = Set<UUID>()
        var accounts: [StatementAccount] = []
        for operation in archived ?? parsed.operations {
            let source = operation.details.sourceAccount(in: operation.currency)
            let destination = operation.kind == .transfer ? operation.details.receivingAccount(in: operation.currency) : nil
            for account in [source, destination].compactMap({ $0 }) where seen.insert(account.id).inserted {
                accounts.append(account)
            }
        }
        return accounts
    }

    private var rules: some View {
        Section {
            if table != nil, !mapping.usesSplitAmounts, mapping.kind == nil {
                Picker("Знак суммы", selection: $rule) {
                    Text("Минус — расход").tag(StatementSignRule.minusIsExpense)
                    Text("Все суммы — расходы").tag(StatementSignRule.allExpenses)
                    Text("Плюс — расход").tag(StatementSignRule.plusIsExpense)
                }
                .listPickerAtAccessibilitySizes()
                .accessibilityIdentifier("statement-import-sign")
            }
            if table != nil {
                Picker("Валюта, если не указана", selection: $fallbackCurrency) {
                    ForEach(Currency.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .listPickerAtAccessibilitySizes()
            }
            if table != nil, mapping.category == nil {
                Picker("Категория", selection: $fallbackCategoryID) {
                    if store.isExpenseCategoryHidden(fallbackCategoryID) {
                        Text("Автоматически").tag(fallbackCategoryID)
                    }
                    ForEach(store.visibleExpenseCategories) { Text($0.title).tag($0.id) }
                }
                .listPickerAtAccessibilitySizes()
            }
            Toggle("Пропускать похожие", isOn: $skippingSimilar)
                .accessibilityIdentifier("statement-import-similar")
        } header: {
            Text("Как добавить")
        } footer: {
            Text(mapping.category == nil && table != nil
                ? "Операция получит категорию прошлой операции с тем же описанием, а если такой нет — выбранную. Похожие — с той же датой, суммой и валютой, что уже есть в журнале, например внесённые вручную."
                : "Похожие — с той же датой, суммой и валютой, что уже есть в журнале, например внесённые вручную.")
        }
    }

    @ViewBuilder private var check: some View {
        let operations = archived ?? parsed.operations
        Section("Проверка") {
            if table != nil, mapping.date == nil {
                Text("Выберите столбец с датой.").foregroundStyle(palette.warning)
            } else if table != nil, !mapping.usesSplitAmounts, mapping.amount == nil {
                Text("Выберите столбец с суммой.").foregroundStyle(palette.warning)
            } else if operations.isEmpty {
                Text("Не нашлось операций с датой и суммой. Проверьте столбцы.").foregroundStyle(palette.warning)
            }
            if let first = operations.map(\.date).min(), let last = operations.map(\.date).max() {
                LabeledContent("Период", value: "\(first.formatted(.dateTime.day().month().year().locale(appLocale))) – \(last.formatted(.dateTime.day().month().year().locale(appLocale)))")
            }
            if !operations.isEmpty {
                LabeledContent("Операций найдено", value: operations.count.formatted())
                    .accessibilityIdentifier("statement-import-found")
                LabeledContent("Расходов", value: operations.count { $0.kind == .expense }.formatted())
                LabeledContent("Доходов", value: operations.count { $0.kind == .income }.formatted())
                if store.usesAccounts {
                    let transfers = operations.count { $0.kind == .transfer }
                    if transfers > 0 { LabeledContent("Переводов", value: transfers.formatted()) }
                }
            }
            if parsed.skipped > 0 { LabeledContent("Строк без суммы или даты", value: parsed.skipped.formatted()) }
            if parsed.unknownCurrency > 0 { LabeledContent("В неизвестной валюте", value: parsed.unknownCurrency.formatted()) }
            if preview.alreadyAdded > 0 { LabeledContent("Уже добавлены", value: preview.alreadyAdded.formatted()) }
            if preview.similar > 0 { LabeledContent("Похожи на внесённые", value: preview.similar.formatted()) }
            if preview.unresolvedTransfers > 0 {
                Text("Переводы, не учтённые в остатках: \(preview.unresolvedTransfers)")
                    .foregroundStyle(palette.muted)
            }
            ForEach(preview.new.prefix(5)) { operation in
                OperationPreviewRow(operation: operation)
            }
            Button("Добавить операций: \(preview.new.count)") { add() }
                .disabled(preview.new.isEmpty)
                .accessibilityIdentifier("statement-import-commit")
        }
    }

    private func column(_ title: LocalizedStringKey, _ path: WritableKeyPath<StatementMapping, Int?>, in table: StatementTable, optional: Bool = true) -> some View {
        Picker(title, selection: Binding(get: { mapping[keyPath: path] }, set: { mapping[keyPath: path] = $0 })) {
            if optional || mapping[keyPath: path] == nil { Text("Нет").tag(Int?.none) }
            ForEach(table.headers.indices, id: \.self) { index in
                Text(label(table, index)).tag(Int?.some(index))
            }
        }
        .listPickerAtAccessibilitySizes()
    }

    private func label(_ table: StatementTable, _ index: Int) -> String {
        let name = table.headers[index].isEmpty ? String(localized: "Столбец \(index + 1)") : table.headers[index]
        guard let sample = table.sample(index) else { return name }
        return "\(name) · \(sample.prefix(24))"
    }

    private func splitAmounts(_ table: StatementTable) -> Binding<Bool> {
        Binding {
            mapping.usesSplitAmounts
        } set: { split in
            if split {
                let guessed = StatementParser.guessMapping(table)
                mapping.expense = guessed.expense ?? mapping.amount ?? 0
                mapping.income = guessed.income ?? mapping.amount ?? 0
                mapping.amount = nil
            } else {
                mapping.amount = mapping.expense ?? mapping.income
                mapping.expense = nil
                mapping.income = nil
            }
        }
    }

    // MARK: Actions

    private func load(_ data: Data, name: String) {
        accountChoices = [:]
        importedCount = nil
        problem = nil
        fileName = name
        let lowered = name.lowercased()
        if lowered.hasSuffix(".json") {
            do {
                archived = try FinanceHistoryArchive.decode(data).operations
                table = nil
                parsed = StatementParseResult()
                refresh()
            } catch {
                show(error)
            }
            return
        }
        do {
            let isPDF = lowered.hasSuffix(".pdf") || data.starts(with: Array("%PDF".utf8))
            let table = try StatementReader.read(data, pdf: isPDF)
            archived = nil
            self.table = table
            mapping = StatementParser.guessMapping(table)
            rule = StatementParser.guessSignRule(table, mapping)
            refresh()
        } catch {
            show(error)
        }
    }

    private func refresh() {
        if let table {
            parsed = StatementParser.operations(in: table, mapping: mapping, rule: rule, currency: fallbackCurrency,
                                                recognizesTransfers: store.usesAccounts)
        }
        preview = store.importPreview(archived ?? parsed.operations, skippingSimilar: skippingSimilar, accountChoices: accountChoices)
    }

    private func show(_ error: Error) {
        table = nil
        archived = nil
        parsed = StatementParseResult()
        preview = StatementImportPreview()
        importedCount = nil
        switch error {
        case StatementReadError.noTextInPDF:
            problem = "В этом PDF нет текста — похоже, это скан. Скачайте выписку как CSV или PDF с текстом."
        case StatementReadError.tooLarge:
            problem = "Файл больше 16 МБ."
        default:
            problem = "Не удалось найти операции в файле."
        }
    }

    private func add() {
        do {
            importedCount = try store.importOperations(
                archived ?? parsed.operations, fallbackCategoryID: fallbackCategoryID, skippingSimilar: skippingSimilar,
                accountChoices: accountChoices
            )
            problem = nil
            refresh()
        } catch {
            problem = "Операций слишком много для семейного журнала."
        }
    }

    /// A statement for UI tests and screenshots: a bank-style CSV with a preamble, semicolons and comma decimals.
    static let uiSample = """
    Выписка по счёту BY00 0000 0000 0000;;;;
    Период: 01.11.2026 – 30.11.2026;;;;
    Дата операции;Описание;Сумма;Валюта;Остаток
    03.11.2026 09:14;Евроопт Минск;-48,20;BYN;1 951,80
    04.11.2026 18:02;Яндекс Go;-12,40;BYN;1 939,40
    05.11.2026;Зарплата;2 400,00;BYN;4 339,40
    07.11.2026 13:30;Аптека Белфармация;-23,75;BYN;4 315,65
    10.11.2026 20:11;Bolt Food;-31,90;BYN;4 283,75
    12.11.2026 08:45;Евроопт Минск;-64,10;BYN;4 219,65
    """
}

private struct OperationPreviewRow: View {
    let operation: StatementOperation

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(operation.note.isEmpty ? String(localized: "Без описания") : operation.note)
                    .lineLimit(1)
                Text(operation.date.formatted(.dateTime.day().month().year().locale(appLocale)))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            Text(verbatim: "\(operation.kind == .expense ? "−" : "+")\(money(operation.cents, in: operation.currency))")
                .font(.callout.weight(.medium))
                .monospacedDigit()
        }
        .accessibilityElement(children: .combine)
    }
}
