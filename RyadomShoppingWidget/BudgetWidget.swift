import SwiftUI
import WidgetKit

struct BudgetWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: BudgetWidgetSnapshot.kind, provider: BudgetWidgetProvider()) { entry in
            BudgetWidgetView(entry: entry)
        }
        .configurationDisplayName("Осталось в бюджете")
        .description("Остаток бюджета за месяц и быстрый ввод расхода.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryCircular])
    }
}

private struct BudgetWidgetEntry: TimelineEntry {
    let date: Date
    let month: BudgetWidgetSnapshot.Month?
    let currencyCode: String
    let appearance: BudgetWidgetSnapshot.Appearance
    let amountIsHidden: Bool

    init(date: Date, snapshot: BudgetWidgetSnapshot?, hidesAmounts: Bool) {
        self.date = date
        let summary = snapshot?.month(at: date)
        month = hidesAmounts ? summary?.hidingAmounts() : summary
        currencyCode = snapshot?.currencyCode ?? ""
        appearance = snapshot?.appearance ?? .standard
        amountIsHidden = hidesAmounts && summary?.cents != nil
    }
}

private struct BudgetWidgetProvider: TimelineProvider {
    func placeholder(in context: Context) -> BudgetWidgetEntry {
        let date = Date.now
        let example = BudgetWidgetSnapshot(currencyCode: "BYN", includesIncome: false, months: [
            BudgetWidgetSnapshot.monthKey(for: date): .init(title: .remaining, cents: 32_270, progress: 0.46)
        ], appearance: .standard)
        return BudgetWidgetEntry(date: date, snapshot: example, hidesAmounts: AmountPrivacy.isOn)
    }

    func getSnapshot(in context: Context, completion: @escaping (BudgetWidgetEntry) -> Void) {
        completion(context.isPreview ? placeholder(in: context) :
            BudgetWidgetEntry(date: .now, snapshot: snapshot(), hidesAmounts: AmountPrivacy.isOn))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<BudgetWidgetEntry>) -> Void) {
        let now = Date.now
        let snapshot = snapshot()
        let hidesAmounts = AmountPrivacy.isOn
        let entry = BudgetWidgetEntry(date: now, snapshot: snapshot, hidesAmounts: hidesAmounts)
        let calendar = Calendar(identifier: .gregorian)
        if let nextMonth = calendar.dateInterval(of: .month, for: now)?.end {
            let nextEntry = BudgetWidgetEntry(date: nextMonth, snapshot: snapshot, hidesAmounts: hidesAmounts)
            completion(Timeline(entries: [entry, nextEntry], policy: .after(nextMonth)))
        } else {
            completion(Timeline(entries: [entry], policy: .never))
        }
    }

    private func snapshot() -> BudgetWidgetSnapshot? {
        QuickJournal.directory.flatMap(BudgetWidgetSnapshot.read(from:))
    }
}

private struct BudgetWidgetView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var renderingMode
    let entry: BudgetWidgetEntry

    var body: some View {
        Group {
            switch family {
            case .accessoryCircular: circular
            case .accessoryRectangular: rectangular
            case .systemMedium: medium
            default: small
            }
        }
        .containerBackground(for: .widget) {
            if isHomeScreen { entry.appearance.background.color } else { Color.clear }
        }
        .widgetURL(ExpenseOpenRequest.url)
    }

    private var isHomeScreen: Bool { family == .systemSmall || family == .systemMedium }
    private var usesCardColors: Bool { isHomeScreen && renderingMode == .fullColor }
    private var warning: Bool { entry.month?.title == .overBudget || (entry.month?.cents ?? 0) < 0 }

    private var heading: LocalizedStringKey {
        switch entry.month?.title {
        case .remaining: "Осталось"
        case .overBudget: "Сверх бюджета"
        case .balance: "Баланс"
        case .spent: "Потрачено"
        case .income: "Доходы"
        case .setBudget, nil: "Бюджет на месяц"
        }
    }

    private var small: some View {
        VStack(alignment: .leading, spacing: 6) {
            homeSummary
            Spacer(minLength: 0)
            expenseLabel
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private var medium: some View {
        HStack(spacing: 16) {
            homeSummary.frame(maxWidth: .infinity, alignment: .leading)
            Link(destination: ExpenseOpenRequest.url) { expenseLabel }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private var homeSummary: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(heading)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(usesCardColors ? entry.appearance.foreground.color.opacity(0.78) : .secondary)
            fittedValue()
                .font(homeValueFont)
                .foregroundStyle(usesCardColors ? (warning ? entry.appearance.warning.color : entry.appearance.foreground.color) : .primary)
            if let progress = entry.month?.progress { progressBar(progress) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var homeValueFont: Font {
        switch entry.appearance.amountStyle {
        case .bold: .system(.title2, weight: .heavy)
        case .light: .system(.title2, weight: .light)
        }
    }

    private var expenseLabel: some View {
        Label("Расход", systemImage: "plus")
            .font(.caption.weight(.bold))
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .foregroundStyle(usesCardColors ? entry.appearance.buttonText.color : .primary)
            .background(usesCardColors ? entry.appearance.accent.color : Color.primary.opacity(0.16), in: Capsule())
            .accessibilityLabel("Добавить расход")
    }

    private var rectangular: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 4) {
                Text(heading).font(.caption.weight(.semibold))
                Spacer(minLength: 2)
                Image(systemName: "plus").font(.caption.weight(.bold)).widgetAccentable()
                    .accessibilityHidden(true)
            }
            fittedValue().font(.headline.weight(.bold))
            if let progress = entry.month?.progress { progressBar(progress) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Открывает форму расхода")
    }

    private var circular: some View {
        Group {
            if let progress = entry.month?.progress {
                Gauge(value: progress) {
                    Text(heading)
                } currentValueLabel: {
                    circleCenter
                }
                .gaugeStyle(.accessoryCircularCapacity)
            } else {
                ZStack {
                    AccessoryWidgetBackground()
                    circleCenter.padding(5)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(heading))
        .accessibilityValue(value())
        .accessibilityHint("Открывает форму расхода")
    }

    private var circleCenter: some View {
        VStack(spacing: 0) {
            if entry.month?.title != .setBudget {
                Text(entry.month?.title == .overBudget ? "Сверх" : heading)
                    .font(.system(size: 8, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            fittedValue(compact: true).font(.system(size: 14, weight: .bold))
            Image(systemName: "plus").font(.system(size: 8, weight: .bold)).widgetAccentable()
        }
    }

    private func fittedValue(compact: Bool = false) -> some View {
        value(compact: compact)
            .lineLimit(entry.month?.cents != nil || entry.amountIsHidden ? 1 : 2)
            .minimumScaleFactor(0.53)
    }

    private func value(compact: Bool = false) -> Text {
        let text: Text
        if entry.amountIsHidden {
            text = Text(verbatim: AmountPrivacy.mask)
        } else if let cents = entry.month?.cents {
            let signedAmount = Decimal(cents) / 100
            let amount = entry.month?.title == .overBudget ? signedAmount.magnitude : signedAmount
            if compact {
                text = Text(verbatim: amount.formatted(.number.notation(.compactName).precision(.significantDigits(1...3))))
            } else {
                let number = amount.formatted(.number.precision(.fractionLength(2)))
                text = Text(verbatim: "\(number) \(entry.currencyCode)")
            }
        } else {
            switch entry.month?.title {
            case .remaining, .overBudget, .balance, .spent, .income: text = Text("Ожидает курс")
            case .setBudget: text = Text("Задайте бюджет")
            default: text = Text("Откройте «Рядом»")
            }
        }
        return text.monospacedDigit()
    }

    private func progressBar(_ progress: Double) -> some View {
        GeometryReader { proxy in
            Capsule().fill(usesCardColors ? entry.appearance.track.color : Color.primary.opacity(0.25))
                .overlay(alignment: .leading) {
                    Capsule().fill(usesCardColors ? (warning ? entry.appearance.warning.color : entry.appearance.accent.color) : .primary)
                        .frame(width: proxy.size.width * progress)
                        .widgetAccentable()
                }
        }
        .frame(height: 4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Использовано от бюджета")
        .accessibilityValue(progress.formatted(.percent.precision(.fractionLength(0))))
    }
}
