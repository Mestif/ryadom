import Foundation
import SwiftUI
import UniformTypeIdentifiers

struct ImportedFinanceDetails: Codable, Equatable {
    let account: String?
    let destinationAccount: String?
    let destinationCents: Int64?
    let destinationCurrency: Currency?
    let fields: [String: String]?
    let dateOnly: Bool?

    /// Whether there is anything to show under «Исходные данные».
    var hasRows: Bool { account != nil || destinationAccount != nil || !(fields ?? [:]).isEmpty }
}

struct FinanceHistoryArchive: Decodable {
    struct Transaction: Decodable, Identifiable {
        let id: UUID
        let kind: EntryKind
        let cents: Int64
        let date: Date
        let currency: Currency
        let category: String
        let note: String?
        let details: ImportedFinanceDetails
    }

    static let sizeLimit = 16_000_000
    static let maximumCents: Int64 = 1_000_000_000_000
    let version: Int
    let transactions: [Transaction]

    enum Failure: Error {
        case invalidArchive, journalTooLarge
    }

    static func decode(_ bytes: Data) throws -> Self {
        guard bytes.count <= sizeLimit else { throw Failure.invalidArchive }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let archive = try decoder.decode(Self.self, from: bytes)
        guard archive.version == 1, !archive.transactions.isEmpty,
              Set(archive.transactions.map(\.id)).count == archive.transactions.count,
              archive.transactions.allSatisfy({ row in
                  (1...maximumCents).contains(row.cents)
                      && !row.category.cleaned.isEmpty
                      && (row.details.destinationCents == nil) == (row.details.destinationCurrency == nil)
                      && row.details.destinationCents.map { (1...maximumCents).contains($0) } != false
              }) else { throw Failure.invalidArchive }
        return archive
    }

    /// The archive's transactions in the form every import uses.
    var operations: [StatementOperation] {
        transactions.map { transaction in
            StatementOperation(
                id: transaction.id, kind: transaction.kind, cents: transaction.cents, currency: transaction.currency,
                date: transaction.date, note: transaction.note ?? "", category: transaction.category, details: transaction.details
            )
        }
    }
}

struct EntryDetails: View {
    @Environment(FamilyStore.self) private var store
    let entry: LedgerEntry

    var body: some View {
        if (entry.kind == .income && entry.importedDetails != nil && !store.includesIncome)
            || (entry.kind == .transfer && (!store.usesAccounts || entry.transfer == nil)) {
            ImportedFinanceEntryPage(entry: entry, details: entry.importedDetails)
        } else {
            EntryEditor(entry: entry)
        }
    }
}

private struct ImportedFinanceEntryPage: View {
    @Environment(\.appPalette) private var palette
    @Environment(\.dismiss) private var dismiss
    @Environment(FamilyStore.self) private var store
    @State private var editingTransfer = false
    let entry: LedgerEntry
    let details: ImportedFinanceDetails?

    private func displayDate(for entry: LedgerEntry) -> String {
        let day = Date.FormatStyle.dateTime.day().month().year().locale(appLocale)
        return entry.date.formatted(details?.dateOnly == true ? day : day.hour().minute())
    }

    var body: some View {
        let saved = store.data.entries.first { $0.id == entry.id } ?? entry
        let directory = AccountDirectory(store.accounts)
        let transfer = saved.transfer
        NavigationStack {
            Form {
                LabeledContent("Сумма") { ExpenseAmount(entry: saved) }
                if saved.kind == .transfer, let transfer {
                    LabeledContent("Сумма зачисления", value: money(transfer.cents, in: transfer.currency))
                }
                LabeledContent("Дата", value: displayDate(for: saved))
                if !saved.note.isEmpty { LabeledContent("Комментарий", value: saved.note) }
                if store.usesAccounts, entry.kind == .income {
                    let accountID = saved.accountID
                    EntryAccountPicker(title: "Счёт", accounts: store.accounts.filter { !$0.isArchived || $0.id == accountID },
                        selection: Binding(get: { accountID }, set: { if let id = $0 { store.assignAccount(id, to: entry.id) } }))
                        .listPickerAtAccessibilitySizes()
                }
                if let details { ImportedFinanceDetailsRows(details: details) }
                if store.usesAccounts, saved.kind == .transfer {
                    Button("Редактировать перевод", systemImage: "square.and.pencil") { editingTransfer = true }
                        .accessibilityIdentifier("edit-imported-transfer")
                }
            }
            .scrollContentBackground(.hidden)
            .background(palette.paper.ignoresSafeArea())
            .navigationTitle(entry.kind.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Готово") { dismiss() } } }
            .sheet(isPresented: $editingTransfer) {
                let destinationID = store.importedReceivingAccountID(for: saved, in: directory)
                EntryEditor(entry: saved, importedDestinationID: destinationID,
                            importedReceivedCents: transfer?.cents ?? saved.importedDetails?.receivedCents(debit: saved.cents, currency: saved.displayCurrency))
                    .presentationDragIndicator(.visible)
            }
        }
    }
}

struct ImportedFinanceDetailsRows: View {
    let details: ImportedFinanceDetails

    var body: some View {
        if let account = details.account { LabeledContent("Счёт", value: account) }
        if let destination = details.destinationAccount { LabeledContent("Счёт получателя", value: destination) }
        if let fields = details.fields {
            ForEach(fields.keys.sorted(), id: \.self) { key in
                LabeledContent(key, value: fields[key] ?? "")
            }
        }
    }
}

extension EntryKind {
    var title: LocalizedStringKey {
        switch self {
        case .expense: "Расход"
        case .income: "Доход"
        case .transfer: "Перевод"
        }
    }
}
