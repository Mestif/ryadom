import SwiftUI

struct AccountsPage: View {
    @Environment(FamilyStore.self) private var store
    @Environment(\.appPalette) private var palette
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var adding = false
    @State private var editing: FinanceAccount?
    @State private var removing: FinanceAccount?
    @State private var transferring = false

    var body: some View {
        let balances = store.accountBalances()
        let activeAccounts = store.activeAccounts
        List {
            Section {
                ForEach(activeAccounts) { account in
                    row(account, cents: balances.amounts[account.id])
                }
                Button("Добавить счёт", systemImage: "plus") { adding = true }
                    .accessibilityIdentifier("add-account")
            }
            if activeAccounts.count >= 2 {
                Section {
                    Button("Новый перевод", systemImage: "arrow.left.arrow.right") { transferring = true }
                        .accessibilityIdentifier("new-transfer")
                }
            } else if activeAccounts.count == 1 {
                Section {
                    Text("Для перевода нужен второй счёт.")
                        .font(.subheadline)
                        .foregroundStyle(palette.muted)
                        .accessibilityIdentifier("second-account-transfer-hint")
                }
            }
            let archived = store.accounts.filter(\.isArchived)
            if !archived.isEmpty {
                Section("Архив счетов") {
                    ForEach(archived) { account in
                        row(account, cents: balances.amounts[account.id])
                    }
                }
            }
            if balances.unresolvedTransfers > 0 {
                Section {
                    Text("Переводы, не учтённые в остатках: \(balances.unresolvedTransfers)")
                        .foregroundStyle(palette.muted)
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(palette.paper.ignoresSafeArea())
        .navigationTitle("Счета")
        .navigationBarTitleDisplayMode(.inline)
        .deletionUndo(.accounts)
        .task(id: balances.rateDays) { await store.fetchMissingRates(for: balances.rateDays) }
        .sheet(isPresented: $adding) { AccountEditor(currency: store.currency) }
        .sheet(item: $editing) { account in
            AccountEditor(account: account, currency: account.currency, currentBalance: store.accountBalances().amounts[account.id])
        }
        .sheet(item: $removing) { account in
            AccountRemovalPage(account: account) { removing = nil }
        }
        .sheet(isPresented: $transferring) { EntryEditor(initialKind: .transfer) }
    }

    private func row(_ account: FinanceAccount, cents: Int64?) -> some View {
        Button {
            editing = account
        } label: {
            accountLabel(account, cents: cents)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("account-\(account.title)")
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            if store.canDeleteAccount(account.id) {
                Button("Удалить счёт", systemImage: "trash", role: .destructive) {
                    if let deletion = store.deleteEmptyAccount(account.id) { store.offerUndo(deletion) }
                    else { removing = account }
                }
                .accessibilityIdentifier("swipe-delete-account")
                if !account.isArchived {
                    Button("Архивировать счёт", systemImage: "archivebox") { store.archiveAccount(account.id) }
                        .tint(palette.action)
                }
            }
        }
    }

    private func accountLabel(_ account: FinanceAccount, cents: Int64?) -> some View {
        let header = dynamicTypeSize.stack(spacing: 6, rowAlignment: .firstTextBaseline)
        let type = account.kind.title
        let details = account.id == store.primaryAccount?.id ? type + " · " + String(localized: "Основной") : type
        return VStack(alignment: .leading, spacing: 6) {
            header {
                Label(account.title, systemImage: account.kind.icon)
                    .font(.headline)
                    .titleOnlyAtAccessibilitySizes()
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                Text(details)
                    .font(.subheadline)
                    .foregroundStyle(palette.muted)
                    .fixedSize(horizontal: !dynamicTypeSize.isAccessibilitySize, vertical: false)
            }
            if let cents {
                Text(money(cents, in: account.currency))
                    .font(.title2.weight(.semibold))
                    .monospacedDigit()
                    .amountOnOneLine()
            } else {
                Text("Ожидает курс").foregroundStyle(palette.muted)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

private struct AccountEditor: View {
    @Environment(FamilyStore.self) private var store
    @Environment(\.appPalette) private var palette
    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var kind: FinanceAccountKind
    @State private var currency: Currency
    @State private var balance: String
    @State private var balanceEdited = false
    @State private var failed = false
    @State private var removing = false
    @State private var didRemoveAccount = false
    @FocusState private var balanceFocused: Bool
    let account: FinanceAccount?

    init(account: FinanceAccount? = nil, currency: Currency, currentBalance: Int64? = nil) {
        self.account = account
        _name = State(initialValue: account?.title ?? "")
        _kind = State(initialValue: account?.kind ?? .card)
        _currency = State(initialValue: currency)
        _balance = State(initialValue: currentBalance.map { money($0, grouped: false) } ?? "")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Название", text: $name)
                        .accessibilityIdentifier("account-name")
                    Picker("Тип счёта", selection: $kind) {
                        ForEach(FinanceAccountKind.allCases) { Text($0.title).tag($0) }
                    }
                    .listPickerAtAccessibilitySizes()
                    Picker("Валюта", selection: $currency) {
                        ForEach(Currency.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .listPickerAtAccessibilitySizes()
                    .disabled(account.map { !store.canChangeCurrency(of: $0.id) } ?? false)
                }
                Section {
                    HStack {
                        TextField("Остаток", text: Binding(get: { balance }, set: {
                            balance = $0
                            balanceEdited = true
                        }))
                            .keyboardType(.numbersAndPunctuation)
                            .focused($balanceFocused)
                            .accessibilityIdentifier("account-balance")
                        if !balance.isEmpty {
                            Button("Очистить сумму", systemImage: "xmark.circle.fill") {
                                balance = ""
                                balanceEdited = true
                                balanceFocused = true
                            }
                            .labelStyle(.iconOnly)
                            .buttonStyle(.borderless)
                            .accessibilityIdentifier("clear-account-balance")
                        }
                    }
                } footer: {
                    if setsBalance && balanceCents == nil {
                        Text("Проверьте сумму").foregroundStyle(palette.warning)
                    } else {
                        Text("Укажите сумму на счёте сейчас. Последующие операции будут менять этот остаток.")
                    }
                }
                if let account {
                    let isPrimary = account.id == store.primaryAccount?.id
                    Section {
                        if !account.isArchived, !isPrimary {
                            Button("Сделать основным") {
                                if save() { store.setPrimaryAccount(account.id); dismiss() }
                            }
                            .disabled(!canSave)
                            Button("Архивировать счёт", role: .destructive) {
                                store.archiveAccount(account.id)
                                dismiss()
                            }
                        }
                        Button("Удалить счёт", role: .destructive) {
                            if let deletion = store.deleteEmptyAccount(account.id) {
                                store.offerUndo(deletion)
                                dismiss()
                            } else {
                                removing = true
                            }
                        }
                        .disabled(!store.canDeleteAccount(account.id))
                        .accessibilityIdentifier("delete-account")
                    } footer: {
                        if isPrimary { Text("Чтобы удалить этот счёт, сначала назначьте другой основным.") }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(palette.paper.ignoresSafeArea())
            .navigationTitle(account == nil ? "Новый счёт" : "Редактировать счёт")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Сохранить") { if save() { dismiss() } }
                        .disabled(!canSave)
                        .accessibilityIdentifier("save-account")
                }
            }
            .alert("Не удалось сохранить счёт", isPresented: $failed) {
                Button("Готово", role: .cancel) {}
            } message: {
                Text("Проверьте, свободно ли название для этой валюты.")
            }
            .sheet(isPresented: $removing, onDismiss: { if didRemoveAccount { dismiss() } }) {
                if let account {
                    AccountRemovalPage(account: account) {
                        didRemoveAccount = true
                        removing = false
                    }
                }
            }
        }
    }

    private var balanceCents: Int64? { FinanceAccount.parseBalance(balance) }

    private var setsBalance: Bool { account == nil || balanceEdited }

    private var canSave: Bool { !name.cleaned.isEmpty && (!setsBalance || balanceCents != nil) }

    private func save() -> Bool {
        guard canSave else { return false }
        let replacement = setsBalance ? balanceCents : nil
        let saved = store.saveAccount(replacing: account, name: name, kind: kind, currency: currency, balanceCents: replacement)
        failed = !saved
        return saved
    }
}

private struct AccountRemovalPage: View {
    @Environment(FamilyStore.self) private var store
    @Environment(\.appPalette) private var palette
    @Environment(\.dismiss) private var dismiss
    @State private var selection: UUID?
    let account: FinanceAccount
    let didRemove: () -> Void

    var body: some View {
        let summary = store.accountRemovalSummary(account.id)
        let destinations = store.activeAccounts.filter { $0.id != account.id }
        let target = destinations.contains { $0.id == selection } ? selection : store.primaryAccount?.id
        let canRemove = store.canDeleteAccount(account.id) && destinations.contains { $0.id == target }
        NavigationStack {
            Form {
                Section {
                    EntryAccountPicker(title: "Перенести операции на счёт", accounts: destinations,
                                       selection: Binding(get: { target }, set: { selection = $0 }))
                        .listPickerAtAccessibilitySizes()
                        .accessibilityIdentifier("account-removal-destination")
                } header: {
                    Text(account.title)
                } footer: {
                    Text("Перенесённые операции останутся в истории. Итог пересчитается без удалённого счёта.")
                }
                if summary.transfers > 0 {
                    Section {
                        Text("Связанные переводы будут удалены с обоих счетов: \(summary.transfers)")
                    }
                }
                if !canRemove {
                    Text("Чтобы удалить этот счёт, сначала назначьте другой основным.")
                        .foregroundStyle(palette.muted)
                }
                Button("Удалить счёт", role: .destructive) {
                    if let target, store.deleteAccount(account.id, movingTo: target) { didRemove() }
                }
                .disabled(!canRemove)
                .accessibilityIdentifier("confirm-account-removal")
            }
            .scrollContentBackground(.hidden)
            .background(palette.paper.ignoresSafeArea())
            .navigationTitle("Удалить счёт")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } } }
        }
    }
}

struct EntryAccountPicker: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.appPalette) private var palette
    let title: LocalizedStringKey
    let accounts: [FinanceAccount]
    @Binding var selection: UUID?

    var body: some View {
        if dynamicTypeSize.isAccessibilitySize {
            // The system menu button keeps one line and cut «Карта · BYN» in half at AX5;
            // this one wraps the title and the chosen account and opens the same choice.
            Menu {
                picker.pickerStyle(.inline)
            } label: {
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title).font(.subheadline).foregroundStyle(palette.muted)
                        Text(chosen).foregroundStyle(palette.action)
                    }
                    .multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(palette.action)
                        .accessibilityHidden(true)
                }
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
            }
            .accessibilityLabel(title)
            .accessibilityValue(chosen)
        } else {
            picker
        }
    }

    private var picker: some View {
        Picker(title, selection: $selection) {
            if selection == nil { Text("Выбрать счёт").tag(UUID?.none) }
            ForEach(accounts) { account in
                Text(name(account)).tag(Optional(account.id))
            }
        }
    }

    private var chosen: String {
        accounts.first { $0.id == selection }.map(name) ?? String(localized: "Выбрать счёт")
    }

    private func name(_ account: FinanceAccount) -> String {
        "\(account.title) · \(account.currency.rawValue)"
    }
}
