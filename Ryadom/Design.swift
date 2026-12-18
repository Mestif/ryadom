import SwiftUI

extension Color {
    init(rgb: UInt32) {
        self.init(red: Double((rgb >> 16) & 255) / 255, green: Double((rgb >> 8) & 255) / 255, blue: Double(rgb & 255) / 255)
    }
}

extension Category {
    func tint(in palette: Palette) -> Color {
        switch self {
        case .groceries: palette.mint
        case .transport: palette.softBlue
        case .home: palette.peach
        case .family: palette.lilac
        case .health: palette.softRose
        case .other: palette.softNeutral
        }
    }
    /// Name of the colour tone, read out by VoiceOver in the category editor.
    var colorName: LocalizedStringKey {
        switch self {
        case .groceries: "Мята"
        case .transport: "Небо"
        case .home: "Персик"
        case .family: "Сирень"
        case .health: "Роза"
        case .other: "Камень"
        }
    }

    func chartColor(in palette: Palette) -> Color {
        if palette.warmCharts, let warm = FinanceCardData.warmTone(self) { return Color(rgb: warm) }
        return switch self {
        case .groceries: Color(rgb: palette.brightCharts ? 0x9BD4A4 : 0x557A53)
        case .transport: Color(rgb: palette.brightCharts ? 0x9BC7E6 : 0x638497)
        case .home: Color(rgb: palette.brightCharts ? 0xFFBD86 : 0xB4754D)
        case .family: Color(rgb: palette.brightCharts ? 0xC7ABF0 : 0x89769C)
        case .health: Color(rgb: palette.brightCharts ? 0xF0A6AE : 0xA36064)
        case .other: palette.muted
        }
    }
}

struct SymbolTile: View {
    @Environment(\.appPalette) private var palette
    let symbol: String
    var color: Color? = nil
    var size: CGFloat = 40

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.43, weight: .semibold))
            .frame(width: size, height: size)
            .foregroundStyle(palette.ink)
            .background(color ?? palette.mint, in: RoundedRectangle(cornerRadius: size * 0.32))
            .accessibilityHidden(true)
    }
}

struct Card: ViewModifier {
    @Environment(\.appPalette) private var palette
    @Environment(\.appDesign) private var design
    @Environment(\.colorScheme) private var colorScheme
    var color: Color? = nil
    var border: Bool = true

    func body(content: Content) -> some View {
        let radius = design.cardRadius
        content
            .background(color ?? palette.card, in: RoundedRectangle(cornerRadius: radius))
            .overlay {
                if border && outlined {
                    RoundedRectangle(cornerRadius: radius).strokeBorder(palette.line, lineWidth: 1)
                }
            }
            .shadow(color: border && raised ? .black.opacity(0.07) : .clear, radius: 4, y: 1)
    }

    /// «Уверенный» relies on the surface alone; «Спокойный» lifts cards with a soft shadow on light themes.
    private var outlined: Bool { design == .calmBank && colorScheme == .dark }

    private var raised: Bool { design == .calmBank && colorScheme != .dark }
}

extension AppDesign {
    var cardRadius: CGFloat { self == .calmBank ? 18 : 22 }
}

/// Colours for everything drawn on the finance card: light on the deep «Спокойный» card, dark on the light «Уверенный» one.
struct FinanceCardColors {
    /// Main text on the card.
    let ink: Color
    /// The big amount.
    let amount: Color
    /// Small labels and the period: the accent text of the card.
    let label: Color
    /// Progress and chart marks.
    let mark: Color
    /// The empty part of progress bars and rings.
    let track: Color
    /// The folded «Остальное» slice and bar.
    let rest: Color
    let buttonFill: Color
    let buttonText: Color
    let warning: Color
    /// Lines and shapes that decorate the card background.
    let decoration: Color
    /// Colour scheme for system controls on the card; `nil` keeps the app's.
    let scheme: ColorScheme?
    /// «Вечер»: the ring and legend in its warm brights.
    var warm = false

    /// The card is the deep tone: always in «Спокойный», and in «Уверенный» with «Как в теме» of «Вечер».
    static func isDeep(_ design: AppDesign, _ theme: Palette, tint: FinanceCardTint) -> Bool {
        design == .calmBank || (tint == .theme && theme.deepCardInBothDesigns)
    }

    /// The card's own colour, the one everything on it is measured against.
    static func background(_ design: AppDesign, _ theme: Palette, tint: FinanceCardTint) -> Color {
        let card = tint.applied(to: theme)
        return isDeep(design, theme, tint: tint) ? card.hero : card.heroAccent
    }

    /// `tint` is the card colour chosen for `design` («Как в теме» by default).
    static func make(_ design: AppDesign, _ theme: Palette, tint: FinanceCardTint) -> Self {
        let palette = tint.applied(to: theme)
        if isDeep(design, theme, tint: tint) {
            return .init(
                ink: palette.heroText, amount: palette.heroText, label: palette.heroAccent, mark: palette.heroAccent,
                track: palette.heroText.opacity(0.2), rest: palette.heroText.opacity(0.3),
                buttonFill: palette.heroAccent, buttonText: palette.onHeroAccent,
                warning: palette.warning, decoration: palette.heroAccent, scheme: .dark, warm: theme.warmCharts
            )
        }
        switch design {
        case .calmBank, .confident:
            return .init(
                ink: palette.onHeroAccent, amount: palette.onHeroAccent, label: palette.onHeroAccent.opacity(0.72),
                mark: palette.hero, track: palette.onHeroAccent.opacity(0.13), rest: palette.onHeroAccent.opacity(0.28),
                buttonFill: palette.hero, buttonText: palette.heroAccent,
                warning: Color(rgb: 0xA8461F), decoration: palette.onHeroAccent, scheme: .light, warm: theme.warmCharts
            )
        }
    }
}

extension FinanceCardColors {
    /// «Остальное» in the ring: a solid neutral of the card's text, not a see-through one, so it still reads as a segment.
    var ringRest: Color { scheme == .dark ? Color(rgb: 0xA9ADB3) : Color(rgb: 0x6E7178) }

    /// The «Списки» card: plain card colours of the theme, the same in both designs and with every finance card colour.
    static func listCard(_ palette: Palette, accent: Color? = nil) -> Self {
        .init(
            ink: palette.ink, amount: palette.ink, label: palette.muted, mark: accent ?? palette.action,
            track: palette.ink.opacity(0.14), rest: palette.line, buttonFill: palette.action, buttonText: palette.onAction,
            warning: palette.action, decoration: palette.line, scheme: nil, warm: palette.warmCharts
        )
    }
}

private struct FinanceCardColorsKey: EnvironmentKey {
    static let defaultValue = FinanceCardColors.make(.confident, .original, tint: .theme)
}

extension EnvironmentValues {
    var financeCardColors: FinanceCardColors {
        get { self[FinanceCardColorsKey.self] }
        set { self[FinanceCardColorsKey.self] = newValue }
    }
}

/// The main amount: a heavy or light grotesque with smaller kopecks.
struct HeadlineAmount: View {
    @Environment(\.appDesign) private var design
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .largeTitle) private var bigSize: CGFloat = 48
    @ScaledMetric(relativeTo: .largeTitle) private var smallSize: CGFloat = 34
    let cents: Int64
    let currency: Currency
    /// «Финансы» use a smaller number than «Сегодня», so the categories come into view sooner.
    var small = false

    var body: some View {
        ViewThatFits(in: .horizontal) {
            split(scale: 1).fixedSize(horizontal: true, vertical: false)
            split(scale: 0.78).fixedSize(horizontal: true, vertical: false)
            split(scale: 0.6).lineLimit(1).minimumScaleFactor(0.5)
        }
        // The digits roll to a new total, as system counters do; with Reduce Motion they change in place.
        .contentTransition(.numericText(value: Double(cents)))
        .animation(reduceMotion ? nil : .smooth(duration: 0.5).delay(0.12), value: cents)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(money(cents, in: currency))
    }

    private func split(scale: CGFloat) -> some View {
        let text = money(cents)
        let separator = appLocale.decimalSeparator ?? ","
        let light = design == .calmBank
        let whole = light ? text : (text.range(of: separator, options: .backwards).map { String(text[..<$0.lowerBound]) } ?? text)
        let rest = light ? " \(currency.rawValue)" : String(text.dropFirst(whole.count)) + " \(currency.rawValue)"
        let size = (small ? smallSize : bigSize) * scale * (light ? 0.92 : 1)
        return HStack(alignment: .firstTextBaseline, spacing: 0) {
            Text(whole)
                .font(.system(size: size, weight: light ? .light : .heavy))
                .tracking(light ? -1.2 : -2)
            Text(rest)
                .font(.system(size: size * (light ? 0.4 : 0.44), weight: light ? .regular : .bold))
        }
        .monospacedDigit()
    }
}

struct ActionPill: View {
    @Environment(\.appPalette) private var palette
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let title: LocalizedStringKey
    var icon: String? = nil
    var light = false
    /// Takes the whole row at every size, for a page's main button at the bottom.
    var wide = false
    var action: () -> Void
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        let color = light ? palette.heroAccent : palette.action
        Group {
            if !isEnabled {
                // Not yet available: an outlined capsule on the card colour with muted words, 4.5:1 to read and
                // plainly not the filled button it becomes. A faded fill read as grey on grey.
                Button(action: action) {
                    label(ActionPillColors.disabled(palette).text)
                        .padding(.horizontal, 17)
                        .frame(minHeight: Self.height)
                        .background(ActionPillColors.disabled(palette).fill, in: Capsule())
                        .overlay { Capsule().strokeBorder(ActionPillColors.disabled(palette).border, lineWidth: 1.5) }
                }
                // `.plain` fades a disabled button once more, below 4.5:1; this style draws the colours as they are.
                .buttonStyle(AsDrawnButtonStyle())
            } else if #available(iOS 26.0, *) {
                Button(action: action) { label(light ? palette.onHeroAccent : palette.onAction) }
                    .buttonStyle(.glassProminent)
                    .controlSize(.large)
                    .tint(color)
            } else {
                Button(action: action) {
                    label(light ? palette.onHeroAccent : palette.onAction)
                        .padding(.horizontal, 17)
                        .frame(minHeight: 46)
                        .background(color, in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        // Up to AX3 a one-word title such as «Напоминание» still fits on a line inside the capsule.
        .dynamicTypeSize(...DynamicTypeSize.accessibility3)
    }

    /// The large glass button is about this tall; the outlined one matches it so the page does not jump.
    private static var height: CGFloat {
        if #available(iOS 26.0, *) { 50 } else { 46 }
    }

    private func label(_ color: Color) -> some View {
        HStack(spacing: 8) {
            if let icon { Image(systemName: icon).accessibilityHidden(true).hiddenAtAccessibilitySizes() }
            Text(title).multilineTextAlignment(.center)
        }
        // At accessibility sizes the button takes the whole row, so its words are not broken.
        .frame(maxWidth: wide || dynamicTypeSize.isAccessibilitySize ? .infinity : nil)
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(color)
    }
}

/// Draws the label exactly as given: no fading when disabled, no highlight (a disabled button is never pressed).
private struct AsDrawnButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { configuration.label }
}

/// The colours of an `ActionPill` that cannot be pressed yet («Далее» before a name is typed, and the like).
enum ActionPillColors {
    struct Disabled {
        let fill: Color
        let border: Color
        let text: Color
    }

    static func disabled(_ palette: Palette) -> Disabled {
        Disabled(fill: palette.card, border: palette.muted, text: palette.muted)
    }
}

struct PageTitle: View {
    @Environment(\.appPalette) private var palette
    @Environment(\.appDesign) private var design
    let title: LocalizedStringKey
    var subtitle: Text? = nil
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            if let subtitle {
                subtitle.font(.subheadline.weight(.medium)).foregroundStyle(palette.muted)
            }
            Text(title)
                .font(.largeTitle.weight(design.headingWeight))
                .accessibilityAddTraits(.isHeader)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The one empty state of the app: the icon in the design's tile, one short phrase, and the first action when there is one
/// («Добавить расход», «Новый список», «Сбросить фильтр»…). Both designs and themes come from `Card` and `ActionPill`.
struct EmptyNotice: View {
    struct Action {
        let title: LocalizedStringKey
        var icon: String? = "plus"
        let id: String
        let perform: () -> Void
    }

    @Environment(\.appPalette) private var palette
    let title: LocalizedStringKey
    var message: LocalizedStringKey? = nil
    let symbol: String
    var action: Action? = nil
    /// The identifier of the phrase, for tests.
    var id: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 8) {
                SymbolTile(symbol: symbol)
                    .hiddenAtAccessibilitySizes()
                Text(title).font(.headline)
                if let message {
                    Text(message).font(.subheadline).foregroundStyle(palette.muted)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier(id ?? "")
            if let action {
                ActionPill(title: action.title, icon: action.icon, action: action.perform)
                    .accessibilityIdentifier(action.id)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .modifier(Card())
    }
}

struct ExpenseOverviewCard: View {
    @Environment(\.appPalette) private var palette
    @Environment(FamilyStore.self) private var store
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.financeCardTint) private var tint
    @Environment(\.appDesign) private var design
    @AppStorage(FinanceCardStyle.storageKey) private var style = FinanceCardStyle.classic
    @AppStorage(FinanceCardLayout.storageKey) private var layout = FinanceCardLayout.summary
    @AppStorage(FinanceCardHeadline.storageKey) private var headlineChoice = FinanceCardHeadline.automatic
    @AppStorage(FinanceCardSetup.storageKey) private var setup = FinanceCardSetup()
    @AppStorage(CategoryBudget.enabledKey) private var categoryBudgets = false
    @Binding var period: ExpensePeriod
    @Binding var date: Date
    @State private var rateRetry = 0
    @State private var setupOpen = false
    let editBudget: () -> Void
    let newExpense: () -> Void
    var newIncome: () -> Void = {}
    var openCurrentMonth: (() -> Void)? = nil
    /// The live preview in «Настроить карточку»: no menu and no buttons that open forms.
    var preview = false

    var body: some View {
        let interval = period.interval(containing: date)
        let totals = store.budgetTotals(in: interval)
        let amounts = totals.expenses
        let spent = totals.spent
        let pending = totals.pending
        let pendingSpending = !totals.pendingExpenses.isEmpty
        let today = ExchangeRateTable.dayKey(for: .now)
        let rateDays = Set(pending.map(\.exchangeDay)).filter { $0 <= today }.sorted(by: >)
        let budget = period == .month ? store.budget(for: date) : nil
        // «Сегодня» shows a compact version of the chosen layout: a small ring, the top categories or this week's bars.
        let compact = openCurrentMonth != nil
        let shownLayout = layout
        let headline = headlineChoice.shown(budget: budget, includesIncome: store.includesIncome, layout: shownLayout)
        VStack(alignment: .leading, spacing: compact ? 13 : 10) {
            if let openCurrentMonth {
                Button(action: openCurrentMonth) {
                    HStack(spacing: 5) {
                        Text(period.label(for: date))
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .accessibilityHidden(true)
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(colors.label)
                    .frame(minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint("Открывает «Финансы»")
                .accessibilityIdentifier("today-money")
            } else {
                periodControls
            }
            // The chosen number goes first, then the layout's chart, then the lines set up for the card, in their order.
            switch headline {
            case .remaining(let budget):
                remainingHeadline(budget, totals: totals)
            case .spent:
                // The full donut has «Потрачено» in its middle; the compact ring has no room for it.
                if shownLayout != .donut || compact { spentHeadline(spent, pending: pendingSpending) }
            case .balance:
                balanceHeadline(totals.balance)
            case .income:
                incomeHeadline(totals)
            }
            // At accessibility sizes the compact chart steps aside and the numbers stay.
            if compact {
                if !dynamicTypeSize.isAccessibilitySize { compactChart(amounts: amounts, spent: spent) }
            } else {
            switch shownLayout {
            case .summary:
                EmptyView()
            case .donut:
                CategoryDonut(
                    slices: FinanceCardData.categories(amounts, store: store),
                    total: spent,
                    totalLabel: pendingSpending ? "По известным курсам" : "Потрачено",
                    currency: store.currency
                )
            case .ranking:
                CategoryBars(slices: FinanceCardData.categories(amounts, store: store), total: spent, currency: store.currency)
            case .daily:
                if period == .day {
                    CategoryBars(slices: FinanceCardData.categories(amounts, store: store), total: spent, currency: store.currency)
                } else {
                    DailyBars(
                        days: FinanceCardData.days(amounts, in: interval, calendar: period.calendar),
                        period: period,
                        dailyBudget: budget.map { $0 / Int64(max(daysInPeriod, 1)) },
                        currency: store.currency
                    )
                }
            }
            }
            let overLimit = categoryBudgets && period == .month ? store.categoriesOverLimit(in: interval) : 0
            // Under the category bars a budget bar would read as one more category, so «Категории» leaves it out.
            let lines = setup.lines(headline: headline, hasBudget: budget != nil, includesIncome: store.includesIncome,
                                    overLimit: overLimit > 0)
                .filter { shownLayout != .ranking || $0 != .progress }
            ForEach(Array(Self.blocks(lines).enumerated()), id: \.offset) { index, block in
                switch block {
                case .amounts(let pair):
                    amountRow(pair, budget: budget, totals: totals)
                        .modifier(BudgetRule(on: design == .calmBank && index == 0, color: colors.track))
                case .progress:
                    if let budget, let remaining = totals.remaining(budget: budget) {
                        budgetProgress(budget, spent: totals.spent, overBudget: remaining < 0)
                    }
                case .overLimit:
                    categoriesOverLimit(overLimit)
                }
            }
            if !pending.isEmpty {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Ожидают курс: \(pending.count)")
                        .font(.footnote.weight(.medium))
                        .accessibilityIdentifier("pending-exchange-rates")
                    if !rateDays.isEmpty {
                        Button("Обновить курсы") { rateRetry += 1 }
                            .buttonStyle(.plain)
                            .font(.subheadline.weight(.semibold))
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                    }
                }
                .foregroundStyle(colors.label)
            }
            entryButtons
        }
        .foregroundStyle(colors.ink)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(openCurrentMonth != nil ? 18 : 16)
        .background { FinanceCardSurface(style: style) }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("finance-overview-card")
        .contentShape(.contextMenuPreview, RoundedRectangle(cornerRadius: 24))
        .contextMenu {
            if !preview {
                Button("Настроить карточку", systemImage: "slider.horizontal.3") { setupOpen = true }
            }
        }
        .accessibilityAction(named: "Настроить карточку") { if !preview { setupOpen = true } }
        .environment(\.colorScheme, colors.scheme ?? colorScheme)
        .environment(\.financeCardColors, colors)
        // Outside the card's own scheme: a light card in «Полночь» or «Вечер» must not turn the sheet light.
        .sheet(isPresented: $setupOpen) {
            NavigationStack {
                FinanceCardSetupPage()
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Готово") { setupOpen = false }.accessibilityIdentifier("close-finance-card-setup")
                        }
                    }
            }
            .presentationDragIndicator(.visible)
        }
        .task(id: RateRefresh(days: rateDays, retry: rateRetry)) {
            await store.fetchMissingRates(for: rateDays)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active, !rateDays.isEmpty { rateRetry += 1 }
        }
    }

    /// «Бюджет по категориям»: a quiet line when some categories went over their limits this month.
    @ViewBuilder
    private func categoriesOverLimit(_ count: Int) -> some View {
        if count > 0 {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                // At accessibility sizes the icon would push «Категорий» into a hyphenated break.
                Image(systemName: "exclamationmark.circle.fill")
                    .foregroundStyle(colors.warning)
                    .accessibilityHidden(true)
                    .hiddenAtAccessibilitySizes()
                Text("Категорий сверх лимита: \(count)")
            }
            .font(.footnote.weight(.medium))
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("categories-over-limit")
        }
    }

    /// The chart of «Сегодня»: one or two rows high, no period controls and no full category list.
    @ViewBuilder
    private func compactChart(amounts: [(LedgerEntry, Int64?)], spent: Int64) -> some View {
        switch layout {
        case .summary:
            EmptyView()
        case .donut:
            CategoryDonut(slices: FinanceCardData.categories(amounts, store: store, limit: 3), total: spent,
                          totalLabel: "Потрачено", currency: store.currency, compact: true)
                .accessibilityIdentifier("today-chart-donut")
        case .ranking:
            CategoryBars(slices: Array(FinanceCardData.categories(amounts, store: store, limit: 3).filter { !$0.isRest }),
                         total: spent, currency: store.currency, compact: true)
                .accessibilityIdentifier("today-chart-ranking")
        case .daily:
            let week = ExpensePeriod.week.interval(containing: .now)
            DailyBars(
                days: FinanceCardData.days(store.budgetTotals(in: week).expenses, in: week, calendar: ExpensePeriod.week.calendar),
                period: .week, dailyBudget: nil, currency: store.currency, compact: true
            )
            .accessibilityIdentifier("today-chart-daily")
        }
    }

    enum Block: Equatable {
        case amounts([FinanceCardSetup.Line]), progress, overLimit
    }

    /// Consecutive amount lines go two to a row; the bar and the over-limit note take a row each.
    static func blocks(_ lines: [FinanceCardSetup.Line]) -> [Block] {
        var blocks: [Block] = []
        for line in lines {
            if line.isAmount {
                if case .amounts(let pair) = blocks.last, pair.count == 1 {
                    blocks[blocks.count - 1] = .amounts(pair + [line])
                } else {
                    blocks.append(.amounts([line]))
                }
            } else {
                blocks.append(line == .progress ? .progress : .overLimit)
            }
        }
        return blocks
    }

    /// Two amounts at the ends of a row, one under the other when they do not fit.
    @ViewBuilder
    private func amountRow(_ pair: [FinanceCardSetup.Line], budget: Int64?, totals: BudgetTotals) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: 10) {
                ForEach(pair) { line in
                    amountLine(line, budget: budget, totals: totals).fixedSize(horizontal: true, vertical: false)
                    if line != pair.last { Spacer(minLength: 8) }
                }
                if pair.count == 1 { Spacer(minLength: 0) }
            }
            VStack(alignment: .leading, spacing: 6) {
                ForEach(pair) { line in amountLine(line, budget: budget, totals: totals) }
            }
        }
        .font(.footnote.weight(.medium))
    }

    @ViewBuilder
    private func amountLine(_ line: FinanceCardSetup.Line, budget: Int64?, totals: BudgetTotals) -> some View {
        switch line {
        case .remaining:
            if let budget { remainder(totals.remaining(budget: budget)) }
        case .spent:
            amount(totals.pendingExpenses.isEmpty ? "Потрачено" : "По известным курсам", cents: totals.spent)
                .accessibilityIdentifier("finance-spent")
        case .budget:
            if let budget {
                editableBudget(budget)
            } else if period == .month {
                setBudgetButton
            }
        case .income:
            amount(totals.pendingIncome.isEmpty ? "Доходы" : "Доходы по известным курсам", cents: totals.received)
                .accessibilityIdentifier("finance-income")
        case .balance:
            if let balance = totals.balance {
                amount("Баланс", cents: balance)
                    .accessibilityIdentifier("finance-cash-balance")
            } else {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Баланс")
                    Text("Ожидает курс")
                }
                .foregroundStyle(colors.label)
            }
        case .progress, .overLimit:
            EmptyView()
        }
    }

    private func incomeHeadline(_ totals: BudgetTotals) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(totals.pendingIncome.isEmpty ? "Доходы" : "Доходы по известным курсам").font(.caption.weight(.medium))
            headlineAmount(totals.received).foregroundStyle(colors.amount)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("finance-income-headline")
    }

    /// «+ Расход» and, while income is counted, «+ Доход»; either can be hidden in «Настроить карточку».
    @ViewBuilder
    private var entryButtons: some View {
        let expense = !setup.hidesExpenseButton
        let income = store.includesIncome && !setup.hidesIncomeButton
        if expense || income {
            // One row across the card, the two buttons sharing it equally; one above the other at accessibility sizes.
            let row = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(spacing: 10))
                : AnyLayout(HStackLayout(spacing: 10))
            row {
                if expense { FinanceEntryButton(kind: .expense, action: newExpense) }
                if income { FinanceEntryButton(kind: .income, action: newIncome) }
            }
            .allowsHitTesting(!preview)
        }
    }

    private var daysInPeriod: Int {
        let interval = period.interval(containing: date)
        return period.calendar.dateComponents([.day], from: interval.start, to: interval.end).day ?? 1
    }

    /// «Осталось» in large type; the bar of the budget used is the «Полоса прогресса» line.
    private func remainingHeadline(_ budget: Int64, totals: BudgetTotals) -> some View {
        let remaining = totals.remaining(budget: budget)
        return VStack(alignment: .leading, spacing: 2) {
            if let remaining {
                Text(remaining < 0 ? "Сверх бюджета" : "Осталось")
                    .font(.caption.weight(.medium))
                headlineAmount(abs(remaining))
            } else {
                Text("Остаток уточняется")
                    .font(.title2.weight(.semibold))
                    .accessibilityIdentifier("pending-budget-balance")
            }
        }
        .foregroundStyle((remaining ?? 0) < 0 ? colors.warning : colors.amount)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("finance-budget-remainder")
    }

    private func balanceHeadline(_ balance: Int64?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Баланс").font(.caption.weight(.medium))
            if let balance {
                headlineAmount(balance)
                    .foregroundStyle(balance < 0 ? colors.warning : colors.amount)
            } else {
                Text("Ожидает курс")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(colors.label)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("finance-balance-headline")
    }

    private func spentHeadline(_ spent: Int64, pending: Bool) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(pending ? "По известным курсам" : "Потрачено").font(.caption.weight(.medium))
            headlineAmount(spent).foregroundStyle(colors.amount)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("finance-spent-headline")
    }

    private func budgetProgress(_ budget: Int64, spent: Int64, overBudget: Bool) -> some View {
        ProgressView(value: min(Double(spent) / Double(max(budget, 1)), 1))
            .tint(overBudget ? colors.warning : colors.mark)
            // VoiceOver: «Потрачено, 277,30 BYN из 600,00 BYN» rather than a bare percentage.
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Потрачено")
            .accessibilityValue(Text("\(money(spent, in: store.currency)) из \(money(budget, in: store.currency))"))
            .accessibilityIdentifier("finance-budget-progress")
    }

    private func remainder(_ remaining: Int64?) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            if let remaining {
                Text(remaining < 0 ? "Сверх бюджета" : "Осталось")
                    .foregroundStyle(remaining < 0 ? colors.warning : colors.label)
                Text(money(abs(remaining), in: store.currency))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.4)
                    .foregroundStyle(remaining < 0 ? colors.warning : colors.ink)
            } else {
                Text("Остаток уточняется").foregroundStyle(colors.label)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var setBudgetButton: some View {
        Button(action: editBudget) {
            Text("Установить бюджет")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(colors.label)
                .frame(minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("edit-budget")
    }

    private struct RateRefresh: Equatable {
        let days: [String]
        let retry: Int
    }

    private var colors: FinanceCardColors { .make(design, palette, tint: tint) }

    private func editableBudget(_ budget: Int64) -> some View {
        Button(action: editBudget) {
            VStack(alignment: .leading, spacing: 2) {
                Label("Бюджет", systemImage: "pencil")
                    .foregroundStyle(colors.label)
                    .labelStyle(.titleAndIcon)
                Text(money(budget, in: store.currency))
                    .monospacedDigit()
            }
            .frame(minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Изменить бюджет")
        .accessibilityValue(money(budget, in: store.currency))
        .accessibilityIdentifier("edit-budget")
    }

    /// One row: the period menu on the left, the date between its arrows on the right.
    /// At accessibility sizes the menu goes above the arrows.
    private var periodControls: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(spacing: 6))
        return layout {
            periodMenu
            HStack(spacing: 0) {
                periodArrow(-1, title: "Предыдущий период", icon: "chevron.left", id: "expense-period-previous")
                Text(period.label(for: date))
                    .font(.subheadline.weight(.semibold))
                    // A week («30 нояб. — 6 дек. 2026 г.») is the longest; it shrinks a little rather than lose the year.
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? 3 : 1)
                    .minimumScaleFactor(0.65)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(colors.label)
                    .frame(maxWidth: .infinity)
                    .accessibilityIdentifier("expense-period-date")
                periodArrow(1, title: "Следующий период", icon: "chevron.right", id: "expense-period-next")
            }
        }
    }

    /// «День», «Неделя» or «Месяц» in a small capsule that opens the choice.
    private var periodMenu: some View {
        Menu {
            Picker("Период", selection: Binding(get: { period }, set: { choice in
                if choice != period { Haptics.play(.selection) }
                period = choice
            })) {
                ForEach(ExpensePeriod.allCases) { choice in
                    Text(choice.label).tag(choice)
                }
            }
        } label: {
            HStack(spacing: 4) {
                Text(period.label)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.caption2.weight(.bold))
                    .accessibilityHidden(true)
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(colors.ink)
            .padding(.horizontal, 12)
            .frame(minHeight: 34)
            .background(colors.track.opacity(0.7), in: Capsule())
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .fixedSize()
        .accessibilityLabel("Период")
        .accessibilityValue(Text(period.label))
        .accessibilityIdentifier("expense-period-menu")
    }

    private func periodArrow(_ step: Int, title: LocalizedStringKey, icon: String, id: String) -> some View {
        Button { date = period.shift(date, by: step) } label: {
            Image(systemName: icon)
                .font(.subheadline.weight(.semibold))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityIdentifier(id)
    }

    private func headlineAmount(_ cents: Int64) -> some View {
        HeadlineAmount(cents: cents, currency: store.currency, small: openCurrentMonth == nil)
    }

    private func amount(_ label: LocalizedStringKey, cents: Int64) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label).foregroundStyle(colors.label)
            Text(money(cents, in: store.currency))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.4)
        }
        .accessibilityElement(children: .combine)
    }
}

/// «Расход» and «Доход» on the finance cards. «Расход» is the main action, filled with the card's button colour;
/// «Доход» is quieter (light glass on iOS 26, an outline before). Minus and plus match the signs in the history.
private struct FinanceEntryButton: View {
    @Environment(\.appDesign) private var design
    @Environment(\.financeCardColors) private var colors
    let kind: EntryKind
    let action: () -> Void

    private var isIncome: Bool { kind == .income }
    private var id: String { isIncome ? "quick-income" : "quick-expense" }
    /// VoiceOver says what the button does: «Добавить расход», not just «Расход».
    private var title: LocalizedStringKey { isIncome ? "Добавить доход" : "Добавить расход" }
    private var shape: AnyShape {
        design == .calmBank ? AnyShape(RoundedRectangle(cornerRadius: 14)) : AnyShape(Capsule())
    }

    var body: some View {
        // Circled symbols share one frame, so both groups centre alike; icon and title sit on one baseline.
        let label = HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: isIncome ? "plus.circle.fill" : "minus.circle.fill")
                .accessibilityHidden(true)
            Text(isIncome ? "Доход" : "Расход")
        }
            .font(.subheadline.weight(design == .confident ? .bold : .semibold))
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .foregroundStyle(isIncome ? colors.buttonFill : colors.buttonText)
            .frame(maxWidth: .infinity)
        if #available(iOS 26.0, *) {
            if isIncome {
                Button(action: action) { label }
                    .buttonStyle(.glass)
                    .controlSize(.large)
                    .tint(colors.buttonFill)
                    .accessibilityLabel(title)
                    .accessibilityIdentifier(id)
            } else {
                Button(action: action) { label }
                    .buttonStyle(.glassProminent)
                    .controlSize(.large)
                    .tint(colors.buttonFill)
                    .accessibilityLabel(title)
                    .accessibilityIdentifier(id)
            }
        } else {
            Button(action: action) {
                label
                    .padding(.horizontal, 12)
                    .frame(minHeight: 46)
                    .background(isIncome ? Color.clear : colors.buttonFill, in: shape)
                    .overlay { if isIncome { shape.stroke(colors.buttonFill, lineWidth: 1.5) } }
                    .contentShape(shape)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(title)
                    .accessibilityIdentifier(id)
        }
    }
}

/// Thin rule above the budget row in «Спокойный».
private struct BudgetRule: ViewModifier {
    let on: Bool
    let color: Color

    func body(content: Content) -> some View {
        content
            .padding(.top, on ? 10 : 0)
            .overlay(alignment: .top) {
                if on { Rectangle().fill(color).frame(height: 1) }
            }
    }
}

/// The line under an operation in the history and «Операции за сегодня»: «Имя · комментарий» on one line,
/// a long comment ending in «…», so the row keeps its height. Without a comment the name alone, without a name
/// the comment alone. VoiceOver reads the whole comment.
struct EntryByline: View {
    @Environment(FamilyStore.self) private var store
    @Environment(\.appPalette) private var palette
    let entry: LedgerEntry

    var body: some View {
        if let text = Self.text(author: store.authorName(entry.authorID), note: entry.note) {
            Text(verbatim: text)
                .font(.caption)
                .foregroundStyle(palette.muted)
                .lineLimit(1)
                .truncationMode(.tail)
        }
    }

    static func text(author: String?, note: String) -> String? {
        // A comment typed on several lines still makes one line here.
        let comment = note.split(whereSeparator: \.isNewline).joined(separator: " ").cleaned
        let parts = [author, comment.isEmpty ? nil : comment].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}

struct RecordAuthor: View {
    @Environment(FamilyStore.self) private var store
    @Environment(\.appPalette) private var palette
    let id: UUID?

    var body: some View {
        if let name = store.authorName(id) {
            Text("Автор · \(name)")
                .font(.caption)
                .foregroundStyle(palette.muted)
        }
    }
}

struct ExpenseAmount: View {
    @Environment(\.appPalette) private var palette
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(FamilyStore.self) private var store
    let entry: LedgerEntry

    private var sign: String {
        switch entry.kind {
        case .expense: "−"
        case .income: "+"
        case .transfer: "↔ "
        }
    }

    var body: some View {
        // At accessibility sizes the amount sits under the title of its row, so it lines up on the left.
        VStack(alignment: dynamicTypeSize.isAccessibilitySize ? .leading : .trailing, spacing: 2) {
            Text(verbatim: "\(sign)\(money(entry.cents, in: entry.displayCurrency))")
                .font(.caption.weight(.semibold))
                .monospacedDigit()
                .amountOnOneLine()
            if let details = entry.importedDetails, let cents = details.destinationCents, let currency = details.destinationCurrency {
                Text(verbatim: "→ \(money(cents, in: currency))")
                    .font(.caption)
                    .monospacedDigit()
                    .amountOnOneLine()
            } else if entry.kind == .expense || (entry.kind == .income && store.includesIncome),
                      entry.displayCurrency != store.currency {
                if let converted = store.amountInPrimaryCurrency(for: entry) {
                    Text(verbatim: "≈ \(money(converted, in: store.currency))")
                        .font(.caption)
                        .monospacedDigit()
                        .amountOnOneLine()
                } else {
                    Text("Ожидает курс").font(.caption)
                }
            }
        }
        .foregroundStyle(entry.kind == .income && store.includesIncome ? palette.action : palette.ink)
        .multilineTextAlignment(.trailing)
        .accessibilityElement(children: .combine)
    }
}

private extension ExpensePeriod {
    var label: LocalizedStringKey {
        switch self {
        case .day: "День"
        case .week: "Неделя"
        case .month: "Месяц"
        }
    }

    func label(for date: Date) -> String {
        switch self {
        case .day:
            return date.formatted(.dateTime.day().month(.wide).year().locale(appLocale))
        case .week:
            let week = interval(containing: date)
            let formatter = DateIntervalFormatter()
            formatter.locale = appLocale
            formatter.calendar = calendar
            formatter.timeZone = calendar.timeZone
            formatter.dateTemplate = "dMMM y"
            let lastDay = calendar.date(byAdding: .day, value: -1, to: week.end) ?? week.start
            return formatter.string(from: week.start, to: lastDay)
        case .month:
            return date.formatted(.dateTime.month(.wide).year().locale(appLocale)).capitalizedFirstLetter
        }
    }
}

struct FinanceCardSurface: View {
    @Environment(\.appPalette) private var palette
    @Environment(\.appDesign) private var design
    @Environment(\.financeCardTint) private var tint
    @Environment(\.colorScheme) private var colorScheme
    let style: FinanceCardStyle
    var cornerRadius = Self.cornerRadius

    static var cornerRadius: CGFloat {
        if #available(iOS 26.0, *) { 28 } else { 25 }
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius)
        let colors = FinanceCardColors.make(design, palette, tint: tint)
        ZStack {
            base
            switch style {
            case .classic: pattern(colors)
            case .minimal: EmptyView()
            case .stitch: FinanceLogo(color: colors.decoration, opacity: 0.22)
            }
        }
        .clipShape(shape)
        .shadow(color: design == .calmBank && colorScheme != .dark ? card.hero.opacity(0.22) : .clear, radius: 12, y: 6)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// The theme's palette with the chosen card colour.
    private var card: Palette { tint.applied(to: palette) }

    @ViewBuilder
    private var base: some View {
        switch design {
        case .confident where !FinanceCardColors.isDeep(design, palette, tint: tint): card.heroAccent
        case .confident: card.hero
        case .calmBank:
            card.hero.overlay {
                LinearGradient(colors: [.clear, .white.opacity(0.1)], startPoint: .topLeading, endPoint: .bottomTrailing)
            }
        }
    }

    /// The «Классика» background in each design.
    @ViewBuilder
    private func pattern(_ colors: FinanceCardColors) -> some View {
        switch design {
        case .confident: BigStitch(color: colors.decoration)
        case .calmBank: BankCircles(color: colors.decoration)
        }
    }
}

/// A large pale stitch in the corner of the «Уверенный» card.
private struct BigStitch: View {
    let color: Color

    var body: some View {
        GeometryReader { geometry in
            let side = min(geometry.size.width * 0.62, 230)
            StitchMark()
                .stroke(color.opacity(0.08), style: StitchMark.stroke(width: side * 0.09))
                .frame(width: side, height: side)
                .position(x: geometry.size.width - side * 0.28, y: geometry.size.height - side * 0.22)
        }
    }
}

/// Two soft circles in the top corner of the «Спокойный» card.
private struct BankCircles: View {
    let color: Color

    var body: some View {
        GeometryReader { geometry in
            let side = min(geometry.size.width * 0.7, 250)
            Circle().fill(color.opacity(0.1))
                .frame(width: side, height: side)
                .position(x: geometry.size.width - side * 0.12, y: side * 0.08)
            Circle().fill(Color.white.opacity(0.05))
                .frame(width: side * 0.68, height: side * 0.68)
                .position(x: geometry.size.width - side * 0.02, y: side * 0.5)
        }
    }
}

/// The app icon in miniature: the lime «Стежок» on the icon's dark green gradient. «Вечер» draws the same mark in
/// its accent on its card graphite; the app icon itself stays as it is.
struct AppMark: View {
    @Environment(\.appPalette) private var palette
    var size: CGFloat = 28

    var body: some View {
        StitchMark()
            .stroke(palette.markStroke ?? Color(rgb: 0xDCEB9D), style: StitchMark.stroke(width: size * 0.105))
            .scaleEffect(1.12)
            .frame(width: size, height: size)
            .background(background, in: RoundedRectangle(cornerRadius: size * 0.27, style: .continuous))
    }

    private var background: AnyShapeStyle {
        if let fill = palette.markFill { return AnyShapeStyle(fill) }
        return AnyShapeStyle(LinearGradient(colors: [Color(rgb: 0x2E5A47), Color(rgb: 0x14281F)], startPoint: .top, endPoint: .bottom))
    }
}

struct StitchMark: Shape {
    func path(in rect: CGRect) -> Path {
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + x * rect.width, y: rect.minY + y * rect.height)
        }

        return Path { path in
            path.move(to: point(0.37, 0.29))
            path.addLine(to: point(0.35, 0.29))
            path.addCurve(to: point(0.17, 0.50), control1: point(0.25, 0.29), control2: point(0.17, 0.385))
            path.addCurve(to: point(0.35, 0.71), control1: point(0.17, 0.615), control2: point(0.24, 0.71))
            path.addCurve(to: point(0.50, 0.51), control1: point(0.45, 0.71), control2: point(0.485, 0.595))
            path.addCurve(to: point(0.665, 0.31), control1: point(0.525, 0.395), control2: point(0.585, 0.31))
            path.addCurve(to: point(0.83, 0.50), control1: point(0.76, 0.31), control2: point(0.83, 0.39))
            path.addCurve(to: point(0.665, 0.69), control1: point(0.83, 0.605), control2: point(0.76, 0.69))
            path.addLine(to: point(0.635, 0.69))
        }
    }

    static func stroke(width: CGFloat) -> StrokeStyle {
        StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round)
    }
}

private struct FinanceLogo: View {
    let color: Color
    var opacity = 0.34

    var body: some View {
        Canvas { context, size in
            let side = min(size.width * 0.36, size.height * 0.62, 96)
            let mark = CGRect(
                x: size.width - side * 0.9 - 5,
                y: size.height - side * 0.79 - 6,
                width: side,
                height: side
            )
            context.stroke(
                StitchMark().path(in: mark),
                with: .color(color.opacity(opacity)),
                style: StitchMark.stroke(width: max(1.3, side * 0.046))
            )
        }
    }
}

struct BalanceContours: View {
    @Environment(\.appPalette) private var palette
    var color: Color? = nil
    var opacity = 0.13
    var body: some View {
        Canvas { context, size in
            let anchor = CGPoint(x: size.width * 0.82, y: size.height * 0.38)
            for index in 0..<13 {
                let layer = Double(index)
                let horizontal = 21 + layer * 10
                let vertical = 39 + layer * 11
                let loop = Path { line in
                    for segment in 0...124 {
                        let angle = Double(segment) * .pi / 62
                        let wave = 1 + 0.18 * cos(angle * 3 + layer * 0.11) + 0.10 * sin(angle * 5 - layer * 0.12)
                        let phi = angle + 0.34
                        let position = CGPoint(
                            x: anchor.x + cos(phi) * horizontal * wave + layer * 4,
                            y: anchor.y + sin(phi) * vertical * wave - layer * 2
                        )
                        if segment == 0 { line.move(to: position) } else { line.addLine(to: position) }
                    }
                    line.closeSubpath()
                }
                context.stroke(loop, with: .color((color ?? palette.heroAccent).opacity(opacity)), lineWidth: 1)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
