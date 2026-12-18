import Charts
import SwiftUI

/// Spending of one category in the selected period, or the folded rest.
struct CategorySpending: Identifiable, Equatable {
    static let restID = "ryadom.rest"

    let id: String
    let title: String
    let icon: String
    let cents: Int64
    /// The category's colour tone, as in «Расходы по категориям»; `nil` for the folded rest.
    var style: Category? = nil

    var isRest: Bool { id == Self.restID }
}

/// Spending of one calendar day in the selected period.
struct DaySpending: Identifiable, Equatable {
    let day: Date
    let cents: Int64
    var id: Date { day }
}

enum FinanceCardData {
    /// «40 %» of the period's spending; empty when nothing was spent.
    static func share(_ cents: Int64, of total: Int64) -> String {
        guard total > 0 else { return "" }
        return (Double(cents) / Double(total)).formatted(.percent.precision(.fractionLength(0)).locale(appLocale))
    }

    /// What VoiceOver says for a ring segment after its category: the amount and its share, «120,00 BYN, 40 %».
    static func spokenSlice(_ slice: CategorySpending, of total: Int64, in currency: Currency) -> String {
        let share = share(slice.cents, of: total)
        return share.isEmpty ? money(slice.cents, in: currency) : "\(money(slice.cents, in: currency)), \(share)"
    }

    /// The largest categories first; everything past `limit` is folded into «Остальное».
    static func categories(_ amounts: [(LedgerEntry, Int64?)], store: FamilyStore, limit: Int = 4) -> [CategorySpending] {
        var totals: [String: Int64] = [:]
        for (entry, cents) in amounts {
            guard let cents, cents > 0 else { continue }
            totals[store.category(for: entry.categoryID).id, default: 0] += cents
        }
        let ranked = totals
            .sorted { $0.value == $1.value ? $0.key < $1.key : $0.value > $1.value }
            .map { id, cents in
                let category = store.category(for: id)
                return CategorySpending(id: id, title: category.title, icon: category.displayIcon, cents: cents, style: category.style)
            }
        guard ranked.count > limit + 1 else { return ranked }
        let rest = ranked.dropFirst(limit).reduce(0) { $0 + $1.cents }
        return Array(ranked.prefix(limit))
            + [CategorySpending(id: CategorySpending.restID, title: String(localized: "Остальное"), icon: "ellipsis", cents: rest)]
    }

    /// One value per day of the interval, empty days included.
    static func days(_ amounts: [(LedgerEntry, Int64?)], in interval: DateInterval, calendar: Calendar) -> [DaySpending] {
        var totals: [Date: Int64] = [:]
        for (entry, cents) in amounts {
            guard let cents else { continue }
            totals[calendar.startOfDay(for: entry.date), default: 0] += cents
        }
        var result: [DaySpending] = []
        var day = calendar.startOfDay(for: interval.start)
        while day < interval.end {
            result.append(DaySpending(day: day, cents: totals[day] ?? 0))
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }
        return result
    }

    /// Ordinal steps of the card accent: the biggest slice is the strongest.
    /// Checked against all three themes' card surfaces; the folded rest stays neutral.
    static let accentSteps: [Double] = [1, 0.72, 0.5, 0.34]

    static func fill(for slice: CategorySpending, at index: Int, colors: FinanceCardColors) -> Color {
        // A fifth category only appears when nothing is folded, so it takes the neutral step.
        guard !slice.isRest, index < accentSteps.count else { return colors.rest }
        return colors.mark.opacity(accentSteps[index])
    }

    /// The ring and its legend: each category in its own colour, the folded rest neutral.
    static func ringFill(for slice: CategorySpending, colors: FinanceCardColors) -> Color {
        guard let style = slice.style, !slice.isRest else { return colors.ringRest }
        if colors.warm, colors.scheme == .dark, let warm = warmTone(style) { return Color(rgb: warm) }
        return ringColor(style, onDarkCard: colors.scheme == .dark)
    }

    /// «Вечер»: the brights of its palette, 3:1 on its card and its deep card colours; «Другое» stays a quiet sand.
    static func warmTone(_ style: Category) -> UInt32? {
        switch style {
        case .groceries: 0xB8BB26
        case .transport: 0x83A598
        case .home: 0xFE8019
        case .family: 0xD3869B
        case .health: 0xFB4934
        case .other: nil
        }
    }

    /// The tones of «Расходы по категориям», made deeper on the light «Уверенный» card and brighter on the deep
    /// «Спокойный» one, so every segment stands 3:1 from the card in every colour and theme.
    static func ringColor(_ style: Category, onDarkCard: Bool) -> Color {
        switch style {
        case .groceries: Color(rgb: onDarkCard ? 0x9BD4A4 : 0x3D6A3B)
        case .transport: Color(rgb: onDarkCard ? 0x9BC7E6 : 0x3A6680)
        case .home: Color(rgb: onDarkCard ? 0xFFBD86 : 0x93532B)
        case .family: Color(rgb: onDarkCard ? 0xC7ABF0 : 0x6A5388)
        case .health: Color(rgb: onDarkCard ? 0xF0A6AE : 0x8E434A)
        case .other: Color(rgb: onDarkCard ? 0xD9D3CA : 0x5E5953)
        }
    }
}

/// Whole units for chart labels, where kopecks only add noise.
func roundedMoney(_ cents: Int64, in currency: Currency) -> String {
    let units = (Decimal(cents) / 100).formatted(.number.precision(.fractionLength(0)).locale(appLocale))
    return "\(units) \(currency.rawValue)"
}

/// Donut of the largest categories with the spent total in the middle and a legend beside it.
struct CategoryDonut: View {
    @Environment(\.financeCardColors) private var colors
    @Environment(\.appDesign) private var design
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let slices: [CategorySpending]
    let total: Int64
    let totalLabel: LocalizedStringKey
    let currency: Currency
    /// «Сегодня»: a small ring without the total inside, the card shows it as the headline.
    var compact = false

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 14))
            : AnyLayout(HStackLayout(alignment: .center, spacing: compact ? 14 : 16))
        layout {
            donut.frame(width: compact ? 64 : 136, height: compact ? 64 : 136)
            CategoryLegend(slices: slices, total: total, currency: currency)
        }
    }

    private var centerFont: Font {
        switch design {
        case .calmBank: .title2.weight(.light)
        case .confident: .title2.weight(.heavy)
        }
    }

    private var donut: some View {
        ZStack {
            if slices.isEmpty {
                Circle()
                    .strokeBorder(colors.track, lineWidth: compact ? 11 : 22)
            } else {
                Chart(Array(slices.enumerated()), id: \.element.id) { index, slice in
                    SectorMark(
                        angle: .value("Сумма", slice.cents),
                        innerRadius: .ratio(0.66),
                        angularInset: 1.2
                    )
                    .cornerRadius(3)
                    .foregroundStyle(FinanceCardData.ringFill(for: slice, colors: colors))
                    .accessibilityLabel(slice.title)
                    .accessibilityValue(FinanceCardData.spokenSlice(slice, of: total, in: currency))
                }
                .chartLegend(.hidden)
            }
            if !compact {
            VStack(spacing: 1) {
                Text(totalLabel)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(colors.label)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text((Decimal(total) / 100).formatted(.number.precision(.fractionLength(0)).locale(appLocale)))
                    .font(centerFont)
                    .foregroundStyle(colors.amount)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                Text(currency.rawValue)
                    .font(.caption2.weight(.semibold))
            }
            .frame(width: 84)
            // The ring keeps its size, so the words inside it stop growing; the card repeats the total below in full size.
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .accessibilityElement(children: .combine)
            }
        }
    }
}

/// Names and amounts beside the donut; the swatch carries the slice color, the text stays white.
struct CategoryLegend: View {
    @Environment(\.financeCardColors) private var colors
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let slices: [CategorySpending]
    let total: Int64
    let currency: Currency

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            if slices.isEmpty {
                Text("Пока нет расходов")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(colors.ink.opacity(0.75))
            }
            // At accessibility sizes the amount goes under the name, so neither is cut short.
            let row = dynamicTypeSize.stack(spacing: 0, rowAlignment: .firstTextBaseline)
            ForEach(Array(slices.enumerated()), id: \.element.id) { index, slice in
                row {
                    HStack(alignment: .firstTextBaseline, spacing: 7) {
                        Circle()
                            .fill(FinanceCardData.ringFill(for: slice, colors: colors))
                            .frame(width: 10, height: 10)
                            .accessibilityHidden(true)
                        Text(slice.title)
                            .font(.footnote.weight(.medium))
                            .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                    }
                    Spacer(minLength: 4)
                    Text(roundedMoney(slice.cents, in: currency))
                        .font(.footnote)
                        .monospacedDigit()
                        .amountOnOneLine()
                        .foregroundStyle(colors.ink.opacity(0.8))
                        .padding(.leading, dynamicTypeSize.isAccessibilitySize ? 17 : 0)
                }
                .accessibilityElement(children: .combine)
                .accessibilityValue(share(slice))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func share(_ slice: CategorySpending) -> String {
        FinanceCardData.share(slice.cents, of: total)
    }
}

/// Ranked horizontal bars, one hue: length carries the amount, the label names the category.
struct CategoryBars: View {
    @Environment(\.financeCardColors) private var colors
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let slices: [CategorySpending]
    let total: Int64
    let currency: Currency
    /// «Сегодня»: the top categories with thin bars, closer together.
    var compact = false

    var body: some View {
        let largest = max(slices.map(\.cents).max() ?? 1, 1)
        VStack(alignment: .leading, spacing: compact ? 6 : 10) {
            if slices.isEmpty {
                Text("Пока нет расходов")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(colors.ink.opacity(0.75))
            }
            ForEach(slices) { slice in
                VStack(alignment: .leading, spacing: 4) {
                    // At accessibility sizes the icon steps aside and the amount goes under the name.
                    let row = dynamicTypeSize.stack(spacing: 0, rowAlignment: .firstTextBaseline)
                    row {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Image(systemName: slice.icon)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(colors.label)
                                .frame(width: 18)
                                .accessibilityHidden(true)
                                .hiddenAtAccessibilitySizes()
                            Text(slice.title)
                                .font(.footnote.weight(.medium))
                                .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                        }
                        Spacer(minLength: 4)
                        Text(roundedMoney(slice.cents, in: currency))
                            .font(.footnote)
                            .monospacedDigit()
                            .amountOnOneLine()
                    }
                    GeometryReader { geometry in
                        ZStack(alignment: .leading) {
                            Capsule().fill(colors.track)
                            Capsule()
                                .fill(slice.isRest ? colors.rest : colors.mark)
                                .frame(width: max(6, geometry.size.width * Double(slice.cents) / Double(largest)))
                        }
                    }
                    .frame(height: compact ? 4 : 6)
                    .accessibilityHidden(true)
                }
                .accessibilityElement(children: .combine)
                .accessibilityValue(share(slice))
            }
        }
    }

    private func share(_ slice: CategorySpending) -> String {
        FinanceCardData.share(slice.cents, of: total)
    }
}

/// Spending per day of the week or month; today is the strong bar, the dashed line is the daily share of the budget.
struct DailyBars: View {
    @Environment(\.financeCardColors) private var colors
    let days: [DaySpending]
    let period: ExpensePeriod
    let dailyBudget: Int64?
    let currency: Currency
    /// «Сегодня»: this week's bars, low.
    var compact = false

    var body: some View {
        let calendar = period.calendar
        let today = calendar.startOfDay(for: .now)
        VStack(alignment: .leading, spacing: 6) {
            if days.allSatisfy({ $0.cents == 0 }) {
                Text("Пока нет расходов")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(colors.ink.opacity(0.75))
            } else {
                chart(today: today, calendar: calendar)
            }
            if let dailyBudget {
                HStack(spacing: 6) {
                    Rectangle()
                        .fill(.clear)
                        .frame(width: 14, height: 1)
                        .overlay { Line().stroke(colors.ink.opacity(0.6), style: StrokeStyle(lineWidth: 1, dash: [3, 3])) }
                        .accessibilityHidden(true)
                    Text("Бюджет на день · \(roundedMoney(dailyBudget, in: currency))")
                        .font(.caption)
                        .foregroundStyle(colors.ink.opacity(0.8))
                }
            }
        }
    }

    private func chart(today: Date, calendar: Calendar) -> some View {
        Chart {
            ForEach(days) { day in
                BarMark(
                    x: .value("День", day.day, unit: .day),
                    y: .value("Сумма", Double(day.cents) / 100),
                    width: .ratio(0.72)
                )
                .cornerRadius(2)
                .foregroundStyle(day.day == today ? colors.mark : colors.mark.opacity(0.55))
                .accessibilityLabel(day.day.formatted(.dateTime.day().month(.wide).locale(appLocale)))
                .accessibilityValue(money(day.cents, in: currency))
            }
            if let dailyBudget {
                RuleMark(y: .value("Бюджет на день", Double(dailyBudget) / 100))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
                    .foregroundStyle(colors.ink.opacity(0.6))
                    .accessibilityLabel("Бюджет на день")
                    .accessibilityValue(money(dailyBudget, in: currency))
            }
        }
        .chartYAxis(.hidden)
        .chartXAxis {
            AxisMarks(values: ticks(calendar: calendar)) { value in
                AxisValueLabel {
                    if let date = value.as(Date.self) {
                        Text(label(for: date))
                            .font(.caption2)
                            .foregroundStyle(colors.ink.opacity(0.7))
                    }
                }
            }
        }
        .frame(height: compact ? 44 : 96)
    }

    private func ticks(calendar: Calendar) -> [Date] {
        guard period == .month else { return days.map(\.day) }
        return days.enumerated().filter { $0.offset % 7 == 0 }.map(\.element.day)
    }

    private func label(for date: Date) -> String {
        period == .month
            ? date.formatted(.dateTime.day().locale(appLocale))
            : date.formatted(.dateTime.weekday(.abbreviated).locale(appLocale))
    }

    private struct Line: Shape {
        func path(in rect: CGRect) -> Path {
            Path { path in
                path.move(to: CGPoint(x: rect.minX, y: rect.midY))
                path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
            }
        }
    }
}
