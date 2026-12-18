import SwiftUI

/// A monthly spending limit for one expense category: the option «Бюджет по категориям».
/// The limit applies to every month until the family changes it. The monthly budget stays the main one.
struct CategoryLimit: Identifiable, Codable, Equatable {
    var categoryID: String
    /// The main currency the limit was set in. Another main currency has its own limits, as monthly budgets do.
    var currency: String
    var cents: Int64
    var updatedAt: Date?

    /// The same on every phone, so two phones that limit one category merge into one record.
    var id: String { "limit-\(currency)-\(categoryID)" }
}

enum CategoryBudget {
    /// The option is per phone and off by default. The limits themselves travel with the family journal.
    static let enabledKey = "ryadom.categoryBudgets"

    /// Limits are monthly; a day or a week shows the categories as before.
    static func applies(to interval: DateInterval) -> Bool {
        ExpensePeriod.month.interval(containing: interval.start) == interval
    }
}

extension FamilyStore {
    /// Limits in the main currency by category ID. Limits of deleted categories are left out.
    var monthlyCategoryLimits: [String: Int64] {
        let currency = currency.rawValue
        let existing = Set(categories.map(\.id))
        let limits = (data.categoryLimits ?? []).filter { $0.currency == currency && existing.contains($0.categoryID) }
        return Dictionary(limits.map { ($0.categoryID, $0.cents) }, uniquingKeysWith: { first, _ in first })
    }

    /// Spending by category in the main currency. Entries waiting for an exchange rate are not counted yet.
    func spendingByCategory(in interval: DateInterval) -> [String: Int64] {
        expenses(in: interval).reduce(into: [:]) { totals, entry in
            guard let amount = amountInPrimaryCurrency(for: entry) else { return }
            totals[category(for: entry.categoryID).id, default: 0] += amount
        }
    }

    func categoriesOverLimit(in interval: DateInterval) -> Int {
        let limits = monthlyCategoryLimits
        guard !limits.isEmpty else { return 0 }
        let spent = spendingByCategory(in: interval)
        return limits.filter { (spent[$0.key] ?? 0) > $0.value }.count
    }
}

extension Palette {
    /// Over-limit text and bars on a page: the light warning tone on a dark page, rust on a light one, as on the light card.
    func overLimit(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? warning : Color(rgb: 0xA8461F)
    }
}

/// «Осталось 27,50 BYN из 100,00 BYN» or «Сверх лимита на 12,40 BYN (лимит 100,00 BYN)» under a category.
struct CategoryLimitCaption: View {
    @Environment(\.appPalette) private var palette
    @Environment(\.colorScheme) private var colorScheme
    let spent: Int64
    let limit: Int64
    let currency: Currency

    var body: some View {
        let rest = limit - spent
        Group {
            if rest >= 0 {
                Text("Осталось \(money(rest, in: currency)) из \(money(limit, in: currency))")
                    .foregroundStyle(palette.muted)
            } else {
                Text("Сверх лимита на \(money(-rest, in: currency)) (лимит \(money(limit, in: currency)))")
                    .foregroundStyle(palette.overLimit(colorScheme))
            }
        }
        .font(.caption)
        .monospacedDigit()
        .multilineTextAlignment(.leading)
    }
}

/// The switch in Settings and, once it is on, the way to the limits.
struct CategoryBudgetSettings: View {
    @Environment(\.appPalette) private var palette
    @Environment(FamilyStore.self) private var store
    @AppStorage(CategoryBudget.enabledKey) private var enabled = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Toggle(isOn: $enabled) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Бюджет по категориям").font(.headline)
                    Text("Лимит на каждую категорию в месяц. Главным остаётся общий бюджет месяца.")
                        .font(.subheadline)
                        .foregroundStyle(palette.muted)
                }
            }
            .padding(12)
            .accessibilityIdentifier("category-budgets-toggle")
            if enabled {
                Divider().padding(.leading, 12)
                NavigationLink { CategoryLimitsPage() } label: {
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Лимиты категорий").font(.headline)
                            let count = store.monthlyCategoryLimits.count
                            Group {
                                if count > 0 { Text("Задано лимитов: \(count)") } else { Text("Пока не заданы") }
                            }
                            .font(.caption)
                            .foregroundStyle(palette.muted)
                        }
                        Spacer(minLength: 4)
                        Image(systemName: "chevron.right").font(.caption).accessibilityHidden(true)
                    }
                    .padding(12)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("open-category-limits")
            }
        }
        .modifier(Card())
    }
}

/// A limit field for every expense category. Changes are saved when the page closes.
struct CategoryLimitsPage: View {
    @Environment(\.appPalette) private var palette
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.dismiss) private var dismiss
    @Environment(FamilyStore.self) private var store
    @FocusState private var focused: String?
    @State private var drafts: [String: String] = [:]
    @State private var loaded = false
    /// The category whose field gets the keyboard, when the page opens from its row.
    var focus: String? = nil
    /// The month whose budget the sum of limits is compared with.
    var month: Date = .now
    var inSheet = false

    var body: some View {
        Form {
            Section {
                ForEach(store.categories) { category in
                    row(category)
                }
            } footer: {
                footer
            }
        }
        .scrollContentBackground(.hidden)
        .background(palette.paper.ignoresSafeArea())
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle("Лимиты категорий")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if inSheet {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Готово") {
                        save()
                        dismiss()
                    }
                    .accessibilityIdentifier("close-category-limits")
                }
            }
        }
        .task {
            guard !loaded else { return }
            loaded = true
            drafts = store.monthlyCategoryLimits.mapValues { money($0, grouped: false) }
            focused = focus
        }
        .onDisappear(perform: save)
    }

    private func row(_ category: ExpenseCategory) -> some View {
        let large = dynamicTypeSize.isAccessibilitySize
        let line = dynamicTypeSize.stack(spacing: 6)
        return VStack(alignment: .leading, spacing: 4) {
            line {
                HStack(spacing: 10) {
                    SymbolTile(symbol: category.displayIcon, color: category.style.tint(in: palette), size: 31)
                        .hiddenAtAccessibilitySizes()
                    Text(category.title)
                }
                Spacer(minLength: 8)
                HStack(spacing: 6) {
                    TextField("Без лимита", text: draft(for: category.id))
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(large ? .leading : .trailing)
                        .focused($focused, equals: category.id)
                        .accessibilityLabel(Text("Лимит: \(category.title)"))
                        .accessibilityIdentifier("category-limit-\(category.id)")
                    Text(store.currency.rawValue).foregroundStyle(palette.muted)
                }
                .frame(maxWidth: large ? .infinity : 170)
            }
            if isInvalid(drafts[category.id]) {
                Text("Проверьте сумму")
                    .font(.caption)
                    .foregroundStyle(palette.overLimit(colorScheme))
            }
        }
    }

    @ViewBuilder
    private var footer: some View {
        let total = draftLimits.values.compactMap { $0 }.reduce(0, +)
        VStack(alignment: .leading, spacing: 6) {
            Text("Лимит действует каждый месяц, пока его не измените. Пустое поле — без лимита.")
            if total > 0 {
                Text("Сумма лимитов: \(money(total, in: store.currency))")
                    .monospacedDigit()
                    .accessibilityIdentifier("category-limits-total")
            }
            if let budget = store.budget(for: month), total > budget {
                Text("Лимиты в сумме больше бюджета месяца на \(money(total - budget, in: store.currency)). Главным остаётся общий бюджет.")
                    .foregroundStyle(palette.overLimit(colorScheme))
                    .accessibilityIdentifier("category-limits-over-budget")
            }
        }
    }

    private func draft(for id: String) -> Binding<String> {
        Binding(get: { drafts[id] ?? "" }, set: { drafts[id] = $0 })
    }

    private func isInvalid(_ text: String?) -> Bool {
        guard let text = text?.cleaned, !text.isEmpty else { return false }
        return parseMoney(text) == nil
    }

    /// The limit each field asks for: `nil` for an empty field. Fields with a mistake keep the saved limit.
    private var draftLimits: [String: Int64?] {
        var limits: [String: Int64?] = store.monthlyCategoryLimits.mapValues { $0 }
        for (id, text) in drafts where !isInvalid(text) {
            limits[id] = text.cleaned.isEmpty ? Int64?.none : parseMoney(text)
        }
        return limits
    }

    private func save() {
        guard loaded else { return }
        let saved = store.monthlyCategoryLimits
        let changes = draftLimits.filter { saved[$0.key] != $0.value }
        if !changes.isEmpty { store.setCategoryLimits(changes) }
    }
}
