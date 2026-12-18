import Charts
import SwiftUI

// MARK: Figures

/// One calendar month in the main currency, counted as on the finance card: expenses always, income only with
/// «Учитывать доходы», transfers never. Entries in another currency still waiting for a rate are not counted yet.
struct MonthFigures: Identifiable, Equatable {
    let month: Date
    let spent: Int64
    let received: Int64
    let pending: [LedgerEntry]
    var id: Date { month }
    var isEmpty: Bool { spent == 0 && received == 0 && pending.isEmpty }
}

struct YearReport: Equatable {
    let year: Int
    let months: [MonthFigures]
    /// Months the average is taken over: from the first recorded month (or January) up to this month.
    let countedMonths: Int

    var spent: Int64 { months.reduce(0) { $0 + $1.spent } }
    var received: Int64 { months.reduce(0) { $0 + $1.received } }
    var pending: [LedgerEntry] { months.flatMap(\.pending) }
    var isEmpty: Bool { months.allSatisfy(\.isEmpty) }
    var averageSpent: Int64? {
        countedMonths > 0 && spent > 0 ? Int64((Double(spent) / Double(countedMonths)).rounded()) : nil
    }
    var priciestMonth: MonthFigures? {
        months.filter { $0.spent > 0 }.max { $0.spent == $1.spent ? $0.month > $1.month : $0.spent < $1.spent }
    }

    /// Spending against the same month a year earlier, as a fraction; `nil` when that month had none.
    func change(of month: MonthFigures, against lastYear: YearReport?) -> Double? {
        guard let lastYear, month.spent > 0,
              let before = lastYear.months.first(where: {
                  ExpensePeriod.month.calendar.component(.month, from: $0.month) == ExpensePeriod.month.calendar.component(.month, from: month.month)
              }), before.spent > 0 else { return nil }
        return Double(month.spent - before.spent) / Double(before.spent)
    }
}

/// The bars of the year: the priciest month in the accent, the rest a lighter step of it,
/// the month still running half-filled. Both steps stand 3:1 from the card in every theme.
enum YearChartColors {
    static let otherMonths = 0.62
    static func bar(_ palette: Palette, priciest: Bool) -> Color {
        priciest ? palette.action : palette.action.opacity(otherMonths)
    }
}

/// Spending of one category in a month and in the month before.
struct CategoryChange: Identifiable, Equatable {
    let categoryID: String
    let current: Int64
    let previous: Int64
    var id: String { categoryID }
    var difference: Int64 { current - previous }
    /// The change against the month before; `nil` when there was nothing to compare with.
    var change: Double? { previous > 0 ? Double(difference) / Double(previous) : nil }
}

struct MonthComparison: Equatable {
    let current: MonthFigures
    let previous: MonthFigures
    /// The biggest spending of the month first, then what was spent only the month before.
    let categories: [CategoryChange]
}

extension FamilyStore {
    func monthFigures(_ date: Date) -> MonthFigures {
        let interval = ExpensePeriod.month.interval(containing: date)
        let totals = budgetTotals(in: interval)
        return MonthFigures(month: interval.start, spent: totals.spent, received: totals.received, pending: totals.pending)
    }

    /// The oldest and newest entries the reports count.
    private var reportedDates: (first: Date, last: Date)? {
        let counted: (LedgerEntry) -> Bool = { $0.kind == .expense || ($0.kind == .income && self.includesIncome) }
        guard let last = entries.first(where: counted), let first = entries.last(where: counted) else { return nil }
        return (first.date, last.date)
    }

    /// From the year of the first counted entry to this year (or a later one, if something is dated ahead).
    func reportYears(now: Date = .now) -> ClosedRange<Int> {
        let calendar = ExpensePeriod.month.calendar
        let current = calendar.component(.year, from: now)
        guard let dates = reportedDates else { return current...current }
        return min(calendar.component(.year, from: dates.first), current)...max(calendar.component(.year, from: dates.last), current)
    }

    /// The months «Сравнение месяцев» can show: from the first counted month to this month.
    func reportMonths(now: Date = .now) -> ClosedRange<Date> {
        let current = ExpensePeriod.month.interval(containing: now).start
        guard let dates = reportedDates else { return current...current }
        let first = ExpensePeriod.month.interval(containing: dates.first).start
        let last = ExpensePeriod.month.interval(containing: dates.last).start
        return min(first, current)...max(last, current)
    }

    func yearReport(_ year: Int, now: Date = .now) -> YearReport {
        let calendar = ExpensePeriod.month.calendar
        let january = calendar.date(from: DateComponents(year: year, month: 1, day: 1)) ?? now
        let months = (0..<12).map { monthFigures(ExpensePeriod.month.shift(january, by: $0)) }
        let range = reportMonths(now: now)
        let counted = months.filter { range.contains($0.month) }.count
        return YearReport(year: year, months: months, countedMonths: counted)
    }

    func monthComparison(_ date: Date) -> MonthComparison {
        let current = ExpensePeriod.month.interval(containing: date)
        let previous = ExpensePeriod.month.interval(containing: ExpensePeriod.month.shift(current.start, by: -1))
        let now = spendingByCategory(in: current)
        let before = spendingByCategory(in: previous)
        let order = Dictionary(categories.enumerated().map { ($1.id, $0) }, uniquingKeysWith: { first, _ in first })
        let changes = Set(now.keys).union(before.keys)
            .map { CategoryChange(categoryID: $0, current: now[$0] ?? 0, previous: before[$0] ?? 0) }
            .sorted {
                if $0.current != $1.current { return $0.current > $1.current }
                if $0.previous != $1.previous { return $0.previous > $1.previous }
                return (order[$0.categoryID] ?? .max) < (order[$1.categoryID] ?? .max)
            }
        return MonthComparison(current: monthFigures(current.start), previous: monthFigures(previous.start), categories: changes)
    }
}

// MARK: Entry on «Финансы»

/// The one row on «Финансы» that opens «Отчёты».
struct ReportsLink: View {
    @Environment(\.appPalette) private var palette
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var open = false
    @State private var openFullScreen = false

    var body: some View {
        // A wide iPad window gets «Отчёты» over the whole screen, so its two columns fit; elsewhere it is a sheet.
        Button { if sizeClass == .regular { openFullScreen = true } else { open = true } } label: {
            HStack(spacing: 10) {
                SymbolTile(symbol: "chart.bar.doc.horizontal", color: palette.softBlue)
                    .hiddenAtAccessibilitySizes()
                VStack(alignment: .leading, spacing: 2) {
                    Text("Отчёты").font(.headline)
                    Text("Год по месяцам и сравнение с прошлым месяцем")
                        .font(.caption)
                        .foregroundStyle(palette.muted)
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.right").font(.caption).accessibilityHidden(true)
            }
            .padding(12)
            .modifier(Card())
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("open-reports")
        .sheet(isPresented: $open) { ReportsPage() }
        .fullScreenCover(isPresented: $openFullScreen) { ReportsPage() }
    }
}

// MARK: «Отчёты»

struct ReportsPage: View {
    enum Route: Hashable {
        case month(Date)
        case category(String, month: Date)

        var month: Date {
            switch self {
            case .month(let month), .category(_, let month): month
            }
        }

        var categoryID: String? {
            if case .category(let id, _) = self { id } else { nil }
        }
    }

    @Environment(FamilyStore.self) private var store
    @Environment(\.appPalette) private var palette
    @Environment(\.appDesign) private var design
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.dismiss) private var dismiss
    @State private var path: [Route] = []
    @State private var year = ExpensePeriod.month.calendar.component(.year, from: .now)
    @State private var comparedMonth = ExpensePeriod.month.interval(containing: .now).start
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var width: CGFloat = 0

    var body: some View {
        let report = store.yearReport(year)
        let comparison = store.monthComparison(comparedMonth)
        let today = ExchangeRateTable.dayKey(for: .now)
        let rateDays = Set((report.pending + comparison.current.pending + comparison.previous.pending).map(\.exchangeDay))
            .filter { $0 <= today }.sorted(by: >)
        NavigationStack(path: $path) {
            ScrollView {
                Group {
                    if FinanceColumns.fit(width: width, sizeClass: sizeClass) {
                        HStack(alignment: .top, spacing: 28) {
                            yearSection(report)
                                .frame(maxWidth: 560, alignment: .leading)
                                .accessibilityElement(children: .contain)
                                .accessibilityIdentifier("reports-year-column")
                            comparisonSection(comparison)
                                .frame(maxWidth: 560, alignment: .leading)
                                .accessibilityElement(children: .contain)
                                .accessibilityIdentifier("reports-comparison-column")
                        }
                        .frame(maxWidth: 1160, alignment: .top)
                    } else {
                        VStack(alignment: .leading, spacing: 24) {
                            yearSection(report)
                            comparisonSection(comparison)
                        }
                        .frame(maxWidth: 560, alignment: .leading)
                    }
                }
                .padding(18)
                .frame(maxWidth: .infinity)
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .background(palette.paper.ignoresSafeArea())
            .foregroundStyle(palette.ink)
            .navigationTitle("Отчёты")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Готово") { dismiss() }.accessibilityIdentifier("close-reports")
                }
            }
            .navigationDestination(for: Route.self) { ReportHistoryPage(route: $0) }
            .task(id: rateDays) { await store.fetchMissingRates(for: rateDays) }
        }
    }

    // MARK: Year

    private func yearSection(_ report: YearReport) -> some View {
        let years = store.reportYears()
        return VStack(alignment: .leading, spacing: 12) {
            stepper(
                title: Text(verbatim: String(report.year)),
                previous: years.contains(report.year - 1) ? { year -= 1 } : nil,
                next: years.contains(report.year + 1) ? { year += 1 } : nil,
                previousLabel: "Предыдущий год", nextLabel: "Следующий год", id: "report-year"
            )
            if report.isEmpty {
                EmptyNotice(title: "За этот год операций нет", symbol: "chart.bar", id: "empty-report-year")
            } else {
                VStack(alignment: .leading, spacing: 16) {
                    yearTotals(report)
                    YearChart(report: report, includesIncome: store.includesIncome, currency: store.currency) { month in
                        path.append(.month(month))
                    }
                    pendingNote(report.pending.count)
                }
                .padding(16)
                .modifier(Card())
                monthList(report)
            }
        }
    }

    private func yearTotals(_ report: YearReport) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Расходы за год").font(.caption.weight(.medium)).foregroundStyle(palette.muted)
                Text(money(report.spent, in: store.currency))
                    .font(.title.weight(.bold))
                    .monospacedDigit()
                    .amountOnOneLine()
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("report-year-spent")
            if store.includesIncome {
                figure("Доходы", Text(verbatim: "+\(money(report.received, in: store.currency))"), id: "report-year-income")
                figure("Баланс", Text(verbatim: signed(report.received - report.spent)), id: "report-year-balance")
            }
            if let average = report.averageSpent {
                figure("В среднем за месяц", Text(money(average, in: store.currency)), id: "report-year-average")
            }
            if let priciest = report.priciestMonth {
                figure("Самый затратный месяц",
                       Text(verbatim: "\(monthName(priciest.month)) · \(money(priciest.spent, in: store.currency))"),
                       id: "report-year-priciest")
            }
        }
    }

    private func monthList(_ report: YearReport) -> some View {
        let shown = report.months.filter { !$0.isEmpty }
        let lastYear = store.reportYears().contains(report.year - 1) ? store.yearReport(report.year - 1) : nil
        return VStack(spacing: 0) {
            ForEach(shown) { month in
                if month.id != shown.first?.id { Divider().padding(.leading, 14) }
                Button { path.append(.month(month.month)) } label: {
                    let row = dynamicTypeSize.stack(spacing: 2)
                    row {
                        Text(monthName(month.month)).font(.subheadline.weight(.semibold))
                        Spacer(minLength: 4)
                        VStack(alignment: dynamicTypeSize.isAccessibilitySize ? .leading : .trailing, spacing: 2) {
                            HStack(spacing: 6) {
                                if let change = report.change(of: month, against: lastYear) {
                                    yearChange(change)
                                }
                                Text(money(month.spent, in: store.currency))
                                    .font(.subheadline.weight(.semibold))
                                    .monospacedDigit()
                                    .amountOnOneLine()
                            }
                            if store.includesIncome, month.received > 0 {
                                Text(verbatim: "+\(money(month.received, in: store.currency))")
                                    .font(.caption)
                                    .monospacedDigit()
                                    .foregroundStyle(palette.muted)
                                    .amountOnOneLine()
                            }
                        }
                        Image(systemName: "chevron.right").font(.caption).accessibilityHidden(true).hiddenAtAccessibilitySizes()
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 5)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(monthLabel(month, change: report.change(of: month, against: lastYear)))
                .accessibilityHint("Открывает операции месяца")
                .accessibilityAddTraits(.isButton)
                .accessibilityIdentifier("report-month")
            }
        }
        .modifier(Card())
    }

    private func monthLabel(_ month: MonthFigures, change: Double?) -> Text {
        let spent = money(month.spent, in: store.currency)
        let base = store.includesIncome && month.received > 0
            ? Text("\(monthName(month.month)): расходы \(spent), доходы \(money(month.received, in: store.currency))")
            : Text("\(monthName(month.month)): расходы \(spent)")
        guard let change else { return base }
        let percent = abs(change).formatted(.percent.precision(.fractionLength(0)).locale(appLocale))
        return base + Text(verbatim: ", ") + (change >= 0 ? Text("больше прошлого года на \(percent)") : Text("меньше прошлого года на \(percent)"))
    }

    /// «↑ 12 %» against the same month last year: more spent reads in the warning tone, less in the muted one.
    private func yearChange(_ change: Double) -> some View {
        let percent = abs(change).formatted(.percent.precision(.fractionLength(0)).locale(appLocale))
        return Label {
            Text(verbatim: percent)
        } icon: {
            Image(systemName: change >= 0 ? "arrow.up" : "arrow.down")
        }
        .labelStyle(CompactChangeLabelStyle())
        .font(.caption.weight(.medium))
        .monospacedDigit()
        .foregroundStyle(palette.muted)
        .accessibilityIdentifier("report-month-change")
    }

    // MARK: Comparison

    private func comparisonSection(_ comparison: MonthComparison) -> some View {
        let months = store.reportMonths()
        let month = comparison.current.month
        let earlier = ExpensePeriod.month.shift(month, by: -1)
        let later = ExpensePeriod.month.shift(month, by: 1)
        return VStack(alignment: .leading, spacing: 12) {
            Text("Сравнение месяцев")
                .font(.title3.weight(design.sectionWeight))
                .accessibilityAddTraits(.isHeader)
                .headingTypeSize()
            stepper(
                title: Text("\(monthName(month)) против \(genitiveMonth(comparison.previous.month))"),
                previous: months.contains(earlier) ? { comparedMonth = earlier } : nil,
                next: months.contains(later) ? { comparedMonth = later } : nil,
                previousLabel: "Предыдущий месяц", nextLabel: "Следующий месяц", id: "report-compared-month"
            )
            if comparison.categories.isEmpty && comparison.current.received == 0 && comparison.previous.received == 0 {
                EmptyNotice(title: "В этих месяцах расходов нет", symbol: "arrow.left.arrow.right", id: "empty-report-comparison")
            } else {
                VStack(alignment: .leading, spacing: 14) {
                    comparisonTotal("Расходы", current: comparison.current.spent, previous: comparison.previous.spent,
                                    growthIsBad: true, id: "report-compare-spent")
                    if store.includesIncome {
                        Divider()
                        comparisonTotal("Доходы", current: comparison.current.received, previous: comparison.previous.received,
                                        growthIsBad: false, id: "report-compare-income")
                    }
                    if ExpensePeriod.month.interval(containing: month).contains(.now) {
                        Text("Месяц ещё идёт, а прошлый уже закончился.")
                            .font(.caption)
                            .foregroundStyle(palette.muted)
                    }
                    pendingNote(comparison.current.pending.count + comparison.previous.pending.count)
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .modifier(Card())
                if !comparison.categories.isEmpty {
                    VStack(spacing: 0) {
                        ForEach(comparison.categories) { change in
                            if change.id != comparison.categories.first?.id {
                                Divider().padding(.leading, dynamicTypeSize.isAccessibilitySize ? 14 : 64)
                            }
                            categoryRow(change, month: month, previousMonth: comparison.previous.month)
                        }
                    }
                    .modifier(Card())
                }
            }
        }
    }

    private func comparisonTotal(_ title: LocalizedStringKey, current: Int64, previous: Int64, growthIsBad: Bool,
                                 id: String) -> some View {
        let change = CategoryChange(categoryID: id, current: current, previous: previous)
        return VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption.weight(.medium)).foregroundStyle(palette.muted)
            Text(money(current, in: store.currency))
                .font(.title2.weight(.bold))
                .monospacedDigit()
                .amountOnOneLine()
            Text("Было: \(unbroken(money(previous, in: store.currency)))")
                .font(.footnote)
                .foregroundStyle(palette.muted)
            ChangeLabel(change: change, currency: store.currency, growthIsBad: growthIsBad)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(id)
    }

    private func categoryRow(_ change: CategoryChange, month: Date, previousMonth: Date) -> some View {
        let category = store.category(for: change.categoryID)
        return Button { path.append(.category(change.categoryID, month: month)) } label: {
            let row = dynamicTypeSize.stack(spacing: dynamicTypeSize.isAccessibilitySize ? 4 : 10)
            row {
                SymbolTile(symbol: category.displayIcon, color: category.style.tint(in: palette))
                    .hiddenAtAccessibilitySizes()
                VStack(alignment: .leading, spacing: 3) {
                    Text(category.title).font(.subheadline.weight(.semibold))
                    Text("было \(unbroken(money(change.previous, in: store.currency)))")
                        .font(.caption)
                        .foregroundStyle(palette.muted)
                }
                Spacer(minLength: 4)
                VStack(alignment: dynamicTypeSize.isAccessibilitySize ? .leading : .trailing, spacing: 2) {
                    Text(money(change.current, in: store.currency))
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()
                        .amountOnOneLine()
                    ChangeLabel(change: change, currency: store.currency, growthIsBad: true)
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Открывает операции категории за месяц")
        .accessibilityIdentifier("report-category-\(change.categoryID)")
    }

    // MARK: Parts

    private func stepper(title: Text, previous: (() -> Void)?, next: (() -> Void)?,
                         previousLabel: LocalizedStringKey, nextLabel: LocalizedStringKey, id: String) -> some View {
        HStack(spacing: 6) {
            arrow("chevron.left", label: previousLabel, action: previous)
                .accessibilityIdentifier("\(id)-previous")
            title
                .font(.headline.weight(design.headingWeight))
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .accessibilityAddTraits(.isHeader)
                .headingTypeSize()
                .accessibilityIdentifier(id)
            arrow("chevron.right", label: nextLabel, action: next)
                .accessibilityIdentifier("\(id)-next")
        }
    }

    private func arrow(_ symbol: String, label: LocalizedStringKey, action: (() -> Void)?) -> some View {
        Button { action?() } label: {
            Image(systemName: symbol)
                .font(.body.weight(.semibold))
                .frame(width: 44, height: 44)
                .background(palette.card, in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(palette.ink)
        .opacity(action == nil ? 0.35 : 1)
        .disabled(action == nil)
        .accessibilityLabel(label)
    }

    private func figure(_ title: LocalizedStringKey, _ value: Text, id: String) -> some View {
        let row = dynamicTypeSize.stack(spacing: 2)
        return row {
            Text(title).font(.subheadline).foregroundStyle(palette.muted)
            Spacer(minLength: 8)
            value.font(.subheadline.weight(.semibold)).monospacedDigit().amountOnOneLine()
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(id)
    }

    @ViewBuilder private func pendingNote(_ count: Int) -> some View {
        if count > 0 {
            Text("Операций в другой валюте ждут курса: \(count). Они попадут в итоги, когда курс загрузится.")
                .font(.caption)
                .foregroundStyle(palette.muted)
                .accessibilityIdentifier("report-pending-rates")
        }
    }

    /// Keeps «240,00 BYN» together when it sits inside a sentence that wraps.
    private func unbroken(_ amount: String) -> String {
        amount.replacingOccurrences(of: " ", with: "\u{00A0}")
    }

    private func signed(_ cents: Int64) -> String {
        "\(cents < 0 ? "−" : "+")\(money(abs(cents), in: store.currency))"
    }
}

/// «Март», «March»: a month on its own.
func monthName(_ date: Date) -> String {
    date.formatted(.dateTime.month(.wide).locale(appLocale)).capitalizedFirstLetter
}

/// The month as it reads after «против»: «ноября» in Russian, the plain name elsewhere.
private func genitiveMonth(_ date: Date) -> String {
    let formatter = DateFormatter()
    formatter.locale = appLocale
    formatter.dateFormat = "MMMM"
    return formatter.string(from: date)
}

// MARK: Change

/// «+20,00 BYN · +20 %» with an arrow. More spending is highlighted; anything else stays quiet.
private struct ChangeLabel: View {
    @Environment(\.appPalette) private var palette
    @Environment(\.colorScheme) private var colorScheme
    let change: CategoryChange
    let currency: Currency
    let growthIsBad: Bool

    var body: some View {
        let difference = change.difference
        let color = difference > 0 && growthIsBad ? palette.overLimit(colorScheme) : palette.muted
        Group {
            if difference == 0 {
                Text("Без изменений").font(.footnote.weight(.semibold))
            } else {
                // On one line when it fits: «↑ +20,00 BYN · +20 %».
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 4) {
                        arrow
                        Text(verbatim: amount).font(.footnote.weight(.semibold))
                        Text(verbatim: "·").font(.caption)
                        share.font(.caption)
                    }
                    .fixedSize()
                    VStack(alignment: .leading, spacing: 1) {
                        HStack(spacing: 4) {
                            arrow
                            Text(verbatim: amount).font(.footnote.weight(.semibold)).amountOnOneLine()
                        }
                        share.font(.caption)
                    }
                }
                .monospacedDigit()
            }
        }
        .foregroundStyle(color)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }

    private var arrow: some View {
        Image(systemName: change.difference > 0 ? "arrow.up" : "arrow.down")
            .font(.caption2.weight(.bold))
            .accessibilityHidden(true)
    }

    private var amount: String {
        let difference = change.difference
        return "\(difference > 0 ? "+" : "−")\(money(abs(difference), in: currency))"
    }

    /// «+20 %»; «новая трата» when the month before had none; nothing when both months are empty.
    @ViewBuilder private var share: some View {
        if let value = change.change {
            let style = FloatingPointFormatStyle<Double>.Percent(locale: appLocale).precision(.fractionLength(0))
            Text(verbatim: value.formatted(style.sign(strategy: value == 0 ? .never : .always())))
        } else if change.current > 0 {
            Text("новая трата")
        }
    }

    private var spoken: Text {
        let difference = change.difference
        let value = money(abs(difference), in: currency)
        if difference == 0 { return Text("Без изменений") }
        guard let ratio = change.change else { return Text("Новая трата: \(value)") }
        let percent = abs(ratio).formatted(FloatingPointFormatStyle<Double>.Percent(locale: appLocale).precision(.fractionLength(0)))
        return difference > 0 ? Text("Больше на \(value), \(percent)") : Text("Меньше на \(value), \(percent)")
    }
}

// MARK: Chart

/// Twelve months of the year: spending, and income next to it with «Учитывать доходы». A tap on a month opens it.
private struct YearChart: View {
    @Environment(\.appPalette) private var palette
    let report: YearReport
    let includesIncome: Bool
    let currency: Currency
    let open: (Date) -> Void

    private var incomeColor: Color { Color(rgb: palette.brightCharts ? 0x9BD4A4 : 0x638497) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Chart {
                ForEach(report.months) { month in
                    let priciest = month.id == report.priciestMonth?.id
                    let running = month.id == currentMonth
                    BarMark(x: .value("Месяц", month.month, unit: .month),
                            y: .value("Сумма", Double(month.spent) / 100))
                        .foregroundStyle(YearChartColors.bar(palette, priciest: priciest))
                        .opacity(running ? 0.55 : 1)
                        .position(by: .value("Вид", "spent"))
                        .cornerRadius(3)
                        .annotation(position: .top, spacing: 2) {
                            if priciest {
                                Text(roundedMoney(month.spent, in: currency))
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(palette.ink)
                                    .fixedSize()
                            }
                        }
                        .accessibilityLabel(Text(monthName(month.month)))
                        .accessibilityValue(barValue(month, priciest: priciest, running: running))
                    if includesIncome {
                        BarMark(x: .value("Месяц", month.month, unit: .month),
                                y: .value("Сумма", Double(month.received) / 100))
                            .foregroundStyle(incomeColor)
                            .position(by: .value("Вид", "received"))
                            .cornerRadius(3)
                            .accessibilityLabel(Text("\(monthName(month.month)), доходы"))
                            .accessibilityValue(money(month.received, in: currency))
                    }
                }
                // The monthly average: a thin dashed line, named on the chart.
                if let average = report.averageSpent {
                    RuleMark(y: .value("В среднем", Double(average) / 100))
                        .foregroundStyle(palette.muted)
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
                        .annotation(position: .top, alignment: .leading, spacing: 1) {
                            Text("в среднем")
                                .font(.caption2)
                                .foregroundStyle(palette.muted)
                        }
                        .accessibilityLabel(Text("В среднем за месяц"))
                        .accessibilityValue(money(average, in: currency))
                }
            }
            .chartLegend(.hidden)
            .chartXAxis {
                AxisMarks(values: .stride(by: .month)) { value in
                    AxisValueLabel(centered: true) {
                        if let date = value.as(Date.self) {
                            Text(date.formatted(.dateTime.month(.narrow).locale(appLocale)))
                                .font(.caption2)
                                .foregroundStyle(palette.muted)
                        }
                    }
                }
            }
            .chartYAxis {
                AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) { value in
                    AxisGridLine().foregroundStyle(palette.line)
                    AxisValueLabel {
                        if let amount = value.as(Double.self) {
                            Text(amount.formatted(.number.notation(.compactName).locale(appLocale)))
                                .font(.caption2)
                                .foregroundStyle(palette.muted)
                        }
                    }
                }
            }
            .chartOverlay { proxy in
                GeometryReader { geometry in
                    Rectangle().fill(.clear).contentShape(Rectangle())
                        .gesture(SpatialTapGesture().onEnded { tap in
                            guard let frame = proxy.plotFrame else { return }
                            let x = tap.location.x - geometry[frame].origin.x
                            if let date: Date = proxy.value(atX: x) {
                                open(ExpensePeriod.month.interval(containing: date).start)
                            }
                        })
                }
                .accessibilityHidden(true)
            }
            .frame(height: 180)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .accessibilityChartDescriptor(YearChartDescriptor(report: report, includesIncome: includesIncome, currency: currency))
            .accessibilityIdentifier("report-chart")
            legend
        }
    }

    /// The month still running in the year on screen.
    private var currentMonth: Date? {
        let now = ExpensePeriod.month.interval(containing: .now).start
        return report.months.contains { $0.id == now } ? now : nil
    }

    /// «245 BYN, самый затратный» / «…, месяц ещё идёт».
    private func barValue(_ month: MonthFigures, priciest: Bool, running: Bool) -> Text {
        let amount = money(month.spent, in: currency)
        switch (priciest, running) {
        case (true, true): return Text("\(amount), самый затратный, месяц ещё идёт")
        case (true, false): return Text("\(amount), самый затратный")
        case (false, true): return Text("\(amount), месяц ещё идёт")
        case (false, false): return Text(verbatim: amount)
        }
    }

    private var legend: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 14) { legendKeys }
            VStack(alignment: .leading, spacing: 4) { legendKeys }
        }
        .font(.caption)
        .foregroundStyle(palette.muted)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .accessibilityHidden(true)
    }

    @ViewBuilder private var legendKeys: some View {
        if report.priciestMonth != nil { key(palette.action, "Самый затратный") }
        if currentMonth != nil { key(palette.action.opacity(YearChartColors.otherMonths * 0.55), "Месяц ещё идёт") }
        if includesIncome { key(incomeColor, "Доходы") }
    }

    private func key(_ color: Color, _ title: LocalizedStringKey) -> some View {
        HStack(spacing: 5) {
            RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 10, height: 10)
            Text(title)
        }
    }
}

private struct CompactChangeLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 2) {
            configuration.icon.imageScale(.small)
            configuration.title
        }
    }
}

/// What VoiceOver's audio graph and chart summary read for the year.
private struct YearChartDescriptor: AXChartDescriptorRepresentable {
    let report: YearReport
    let includesIncome: Bool
    let currency: Currency

    func makeChartDescriptor() -> AXChartDescriptor {
        let names = report.months.map { monthName($0.month) }
        let top = report.months.map { Double(max($0.spent, includesIncome ? $0.received : 0)) / 100 }.max() ?? 0
        let xAxis = AXCategoricalDataAxisDescriptor(title: String(localized: "Месяц"), categoryOrder: names)
        let yAxis = AXNumericDataAxisDescriptor(title: String(localized: "Сумма, \(currency.rawValue)"),
                                                range: 0...max(top, 1), gridlinePositions: []) { value in
            money(Int64((value * 100).rounded()), in: currency)
        }
        var series = [AXDataSeriesDescriptor(name: String(localized: "Расходы"), isContinuous: false,
                                             dataPoints: zip(names, report.months).map { AXDataPoint(x: $0, y: Double($1.spent) / 100) })]
        if includesIncome {
            series.append(AXDataSeriesDescriptor(name: String(localized: "Доходы"), isContinuous: false,
                                                 dataPoints: zip(names, report.months).map { AXDataPoint(x: $0, y: Double($1.received) / 100) }))
        }
        return AXChartDescriptor(title: String(localized: "Расходы по месяцам за \(String(report.year))"), summary: nil,
                                 xAxis: xAxis, yAxis: yAxis, additionalAxes: [], series: series)
    }
}

// MARK: History of a month or a category

private struct ReportHistoryPage: View {
    @Environment(FamilyStore.self) private var store
    @Environment(\.appPalette) private var palette
    @Environment(\.appDesign) private var design
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let route: ReportsPage.Route
    @State private var editing: LedgerEntry?

    var body: some View {
        let interval = ExpensePeriod.month.interval(containing: route.month)
        let category = route.categoryID.map { store.category(for: $0) }
        // The same operations the report counted: no transfers, income only with «Учитывать доходы».
        let shown = store.history(in: interval, categoryID: route.categoryID, matching: OperationSearch(""))
            .filter { $0.kind == .expense || ($0.kind == .income && store.includesIncome && route.categoryID == nil) }
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                summary(shown, interval: interval)
                    .padding(.bottom, 16)
                if shown.isEmpty {
                    EmptyNotice(title: "В этом месяце таких операций нет", symbol: "list.bullet.rectangle", id: "empty-report-month")
                } else {
                    ForEach(shown) { entry in
                        row(entry, first: entry.id == shown.first?.id, last: entry.id == shown.last?.id)
                    }
                }
            }
            .frame(maxWidth: 560, alignment: .leading)
            .padding(18)
            .frame(maxWidth: .infinity)
        }
        .background(palette.paper.ignoresSafeArea())
        .foregroundStyle(palette.ink)
        .navigationTitle(category?.title ?? monthName(interval.start))
        .navigationBarTitleDisplayMode(.inline)
        .deletionUndo()
        .sheet(item: $editing) { entry in
            EntryDetails(entry: entry).presentationDragIndicator(.visible)
        }
    }

    private func summary(_ shown: [LedgerEntry], interval: DateInterval) -> some View {
        let figures = store.monthFigures(interval.start)
        let spent = route.categoryID.map { store.spendingByCategory(in: interval)[$0] ?? 0 } ?? figures.spent
        return VStack(alignment: .leading, spacing: 4) {
            Text(interval.start.formatted(.dateTime.month(.wide).year().locale(appLocale)).capitalizedFirstLetter)
                .font(.caption.weight(.medium))
                .foregroundStyle(palette.muted)
            Text(money(spent, in: store.currency))
                .font(.title2.weight(.bold))
                .monospacedDigit()
                .amountOnOneLine()
            if route.categoryID == nil, store.includesIncome, figures.received > 0 {
                Text("Доходы: \(money(figures.received, in: store.currency))")
                    .font(.footnote)
                    .foregroundStyle(palette.muted)
            }
            Text("Операций · \(shown.count)")
                .font(.footnote)
                .foregroundStyle(palette.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .modifier(Card())
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("report-history-summary")
    }

    private func row(_ entry: LedgerEntry, first: Bool, last: Bool) -> some View {
        let radius = design.cardRadius
        let shape = UnevenRoundedRectangle(
            topLeadingRadius: first ? radius : 0, bottomLeadingRadius: last ? radius : 0,
            bottomTrailingRadius: last ? radius : 0, topTrailingRadius: first ? radius : 0
        )
        let category = store.category(for: entry.categoryID)
        return VStack(spacing: 0) {
            Button { editing = entry } label: {
                let row = dynamicTypeSize.stack(spacing: dynamicTypeSize.isAccessibilitySize ? 2 : 10)
                row {
                    SymbolTile(symbol: category.displayIcon, color: category.style.tint(in: palette))
                        .hiddenAtAccessibilitySizes()
                    VStack(alignment: .leading, spacing: 4) {
                        Text(entry.note.isEmpty ? category.title : entry.note)
                            .font(.subheadline.weight(.semibold))
                        Text(entry.note.isEmpty ? calendarLabel(entry.date) : "\(category.title) · \(calendarLabel(entry.date))")
                            .font(.caption).foregroundStyle(palette.muted)
                        if entry.kind != .expense { Text(entry.kind.title).font(.caption).foregroundStyle(palette.muted) }
                        RecordAuthor(id: entry.authorID)
                    }
                    Spacer(minLength: 4)
                    ExpenseAmount(entry: entry)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .contentShape(Rectangle())
                .accessibilityElement(children: .combine)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("report-operation")
            if !last { Divider().padding(.leading, dynamicTypeSize.isAccessibilitySize ? 12 : 60) }
        }
        .background(palette.card, in: shape)
    }
}

// MARK: UI test samples

enum ReportSamples {
    /// Fourteen months of spending for `-ryadom-ui-reports`. This month against the last: groceries 120,00 against
    /// 100,00, transport 45,00 against 60,00, health new at 30,00 and home gone from 80,00. A salary comes on the
    /// first of every month and a transfer this month; neither is spending.
    static func entries(now: Date = .now) -> [LedgerEntry] {
        let thisMonth = ExpensePeriod.month.interval(containing: now).start
        let latest = now.addingTimeInterval(-60)
        func day(_ monthsBack: Int, _ day: Int) -> Date {
            min(ExpensePeriod.month.shift(thisMonth, by: -monthsBack).addingTimeInterval(Double(day - 1) * 86_400 + 9 * 3_600), latest)
        }
        func expense(_ cents: Int64, _ category: Category, _ date: Date, _ note: String = "") -> LedgerEntry {
            LedgerEntry(cents: cents, categoryID: category.rawValue, date: date, note: note)
        }
        var entries = [
            expense(12_000, .groceries, day(0, 1), String(localized: "Продукты на неделю")),
            expense(4_500, .transport, day(0, 1)),
            expense(3_000, .health, day(0, 1), String(localized: "Аптека")),
            LedgerEntry(cents: 50_000, kind: .transfer, categoryID: Category.other.rawValue, date: day(0, 1)),
            expense(10_000, .groceries, day(1, 3)),
            expense(6_000, .transport, day(1, 9)),
            expense(8_000, .home, day(1, 15), String(localized: "Для дома"))
        ]
        for monthsBack in 2...13 {
            entries.append(expense(9_000 + Int64(monthsBack) * 500, .groceries, day(monthsBack, 4)))
            entries.append(expense(4_000, .transport, day(monthsBack, 12)))
            if monthsBack % 3 == 0 { entries.append(expense(7_000, .home, day(monthsBack, 20))) }
        }
        for monthsBack in 0...13 {
            entries.append(LedgerEntry(cents: 150_000, kind: .income, categoryID: IncomeCategory.salary.rawValue,
                                       date: day(monthsBack, 1), note: String(localized: "Зарплата")))
        }
        return entries
    }
}
