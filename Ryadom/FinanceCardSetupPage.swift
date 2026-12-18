import SwiftUI

/// «Настроить карточку»: the headline, the smaller lines (on or off, dragged into order) and the buttons of the
/// finance card on this phone. «Сегодня» and «Финансы» share it, the widget follows the headline.
/// Rows are painted with the theme's card colour: the system's white or grey rows would show through in
/// «Полночь» and «Вечер».
struct FinanceCardSetupPage: View {
    @Environment(FamilyStore.self) private var store
    @Environment(\.appPalette) private var palette
    @AppStorage(FinanceCardHeadline.storageKey) private var headline = FinanceCardHeadline.automatic
    @AppStorage(FinanceCardSetup.storageKey) private var setup = FinanceCardSetup()

    var body: some View {
        let current = headline.effective(includesIncome: store.includesIncome)
        List {
            Section {
                ExpenseOverviewCard(period: .constant(.month), date: .constant(.now), editBudget: {}, newExpense: {},
                                    preview: true)
                    .allowsHitTesting(false)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Образец карточки")
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
            }

            Section("Главное число") {
                ForEach(FinanceCardHeadline.choices(includesIncome: store.includesIncome)) { choice in
                    Button { headline = choice } label: {
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(choice.title).font(.subheadline.weight(current == choice ? .semibold : .regular))
                                Text(choice.detail)
                                    .font(.caption)
                                    .foregroundStyle(palette.muted)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .multilineTextAlignment(.leading)
                            Spacer(minLength: 8)
                            Image(systemName: "checkmark")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(palette.action)
                                .opacity(current == choice ? 1 : 0)
                                .accessibilityHidden(true)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(current == choice ? .isSelected : [])
                    .accessibilityIdentifier("finance-headline-\(choice.id)")
                }
            }
            .listRowBackground(palette.card)

            Section {
                ForEach(setup.order) { line in
                    Toggle(isOn: Binding(get: { setup.shows(line) }, set: { setup.set(line, shown: $0) })) {
                        Text(line.title)
                    }
                    .tint(palette.action)
                    .accessibilityIdentifier("finance-line-\(line.id)")
                }
                .onMove { setup.move(fromOffsets: $0, toOffset: $1) }
            } header: {
                Text("Строки карточки")
            } footer: {
                Text("Перетащите строку, чтобы поменять порядок. Строка без данных не показывается: без бюджета — «Осталось» и полоса, без учёта доходов — «Доходы» и «Баланс».")
            }
            .listRowBackground(palette.card)

            Section {
                Toggle("Кнопка «Расход»", isOn: Binding(get: { !setup.hidesExpenseButton }, set: { setup.hidesExpenseButton = !$0 }))
                    .tint(palette.action)
                    .accessibilityIdentifier("finance-button-expense")
                Toggle("Кнопка «Доход»", isOn: Binding(get: { !setup.hidesIncomeButton }, set: { setup.hidesIncomeButton = !$0 }))
                    .tint(palette.action)
                    .accessibilityIdentifier("finance-button-income")
            } header: {
                Text("Кнопки")
            } footer: {
                Text("«Доход» появляется, когда включено «Учитывать доходы».")
            }
            .listRowBackground(palette.card)

            Section {
                Button("Вернуть как было") {
                    headline = .automatic
                    setup = FinanceCardSetup()
                }
                .disabled(headline == .automatic && setup == FinanceCardSetup())
                .accessibilityIdentifier("finance-card-reset")
            }
            .listRowBackground(palette.card)
        }
        .environment(\.editMode, .constant(.active))
        .scrollContentBackground(.hidden)
        .background(palette.paper.ignoresSafeArea())
        .foregroundStyle(palette.ink)
        .navigationTitle("Карточка финансов")
        .navigationBarTitleDisplayMode(.inline)
    }
}
