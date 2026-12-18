import SwiftUI

/// One coming charge of a recurring expense: «Ближайшие списания» on «Финансы».
struct UpcomingCharge: Identifiable, Equatable {
    let payment: RecurringPayment
    let day: PaymentDay
    /// The start of the day in the payment's own time zone.
    let date: Date

    var id: String { "\(payment.id.uuidString)-\(day.year)-\(day.month)-\(day.day)" }

    /// Whole days from today in the payment's time zone: 0 is today.
    func daysAhead(from now: Date) -> Int {
        let calendar = payment.calendar
        guard let today = PaymentDay(now, in: calendar).date(in: calendar) else { return 0 }
        return calendar.dateComponents([.day], from: today, to: date).day ?? 0
    }
}

extension FamilyStore {
    /// The nearest charges of recurring expenses that are not paused or finished, soonest first, from today up to
    /// the same date next month inclusive (the owner's choice: a monthly subscription is not repeated into spring).
    /// A charge already turned into an operation or a payment to review is not «coming» any more.
    func upcomingCharges(now: Date = .now, limit: Int = 5) -> [UpcomingCharge] {
        let charges = recurringPayments.filter { $0.kind == .expense }.flatMap { payment -> [UpcomingCharge] in
            let calendar = payment.calendar
            guard let today = PaymentDay(now, in: calendar).date(in: calendar),
                  let last = calendar.date(byAdding: .month, value: 1, to: today) else { return [] }
            return upcomingRecurringDays(for: payment, now: now, limit: limit).compactMap { day in
                guard let date = day.date(in: calendar), date <= last else { return nil }
                return UpcomingCharge(payment: payment, day: day, date: date)
            }
        }
        return Array(charges.sorted { ($0.date, $0.id) < ($1.date, $1.id) }.prefix(limit))
    }

    /// What recurring expenses still charge from today to the end of this month, per currency, the main currency first.
    func chargesUntilMonthEnd(now: Date = .now) -> [(currency: Currency, cents: Int64)] {
        let end = ExpensePeriod.month.interval(containing: now).end
        var totals: [Currency: Int64] = [:]
        for payment in recurringPayments where payment.kind == .expense {
            // A weekly payment charges at most five times in a month.
            for day in upcomingRecurringDays(for: payment, now: now, limit: 6) {
                guard let date = day.date(in: payment.calendar), date < end else { break }
                totals[payment.currency, default: 0] += payment.cents
            }
        }
        let main = currency
        return totals.map { (currency: $0.key, cents: $0.value) }
            .sorted { ($0.currency == main ? 0 : 1, $0.currency.rawValue) < ($1.currency == main ? 0 : 1, $1.currency.rawValue) }
    }
}

extension RecurringPayment {
    /// Templates for UI tests (`-ryadom-ui-recurring`): monthly charges in 3 and 10 days, a weekly one in another
    /// currency from tomorrow, and a paused expense and an income that the block leaves out.
    static func uiSamples(currency: Currency, now: Date = .now) -> [RecurringPayment] {
        let calendar = Calendar(identifier: .gregorian)
        func template(_ note: String, cents: Int64, in currency: Currency, category: String, daysAhead: Int,
                      frequency: Frequency = .monthly, kind: EntryKind = .expense, paused: Bool = false) -> RecurringPayment {
            let start = calendar.date(byAdding: .day, value: daysAhead, to: now) ?? now
            return RecurringPayment(cents: cents, currency: currency, categoryID: category, note: note, kind: kind,
                                    frequency: frequency, monthlyDay: calendar.component(.day, from: start),
                                    start: PaymentDay(start, in: calendar), timeZoneID: calendar.timeZone.identifier,
                                    paused: paused)
        }
        return [
            template(String(localized: "Интернет"), cents: 2_500, in: currency, category: Category.home.rawValue, daysAhead: 3),
            template(String(localized: "Музыка"), cents: 999, in: currency, category: Category.other.rawValue, daysAhead: 10),
            template(String(localized: "Облако"), cents: 299, in: currency == .eur ? .usd : .eur, category: Category.other.rawValue,
                     daysAhead: 1, frequency: .weekly),
            template("", cents: 6_000, in: currency, category: Category.health.rawValue, daysAhead: 2, paused: true),
            template(String(localized: "Зарплата"), cents: 150_000, in: currency, category: IncomeCategory.salary.rawValue,
                     daysAhead: 4, kind: .income)
        ]
    }
}

/// «Ближайшие списания»: the next charges of recurring expenses and what is left to pay this month.
/// Shown only while some recurring expense charges within a month from today. A row opens its template, «Все» the list of templates.
struct UpcomingChargesCard: View {
    @Environment(\.appDesign) private var design
    @Environment(\.appPalette) private var palette
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(FamilyStore.self) private var store
    @State private var editing: RecurringPayment?
    @State private var showsAll = false

    var body: some View {
        // The page decides whether the card is shown; here the day can change while it is open, and the counters with it.
        TimelineView(.everyMinute) { context in
            let charges = store.upcomingCharges(now: context.date)
            if !charges.isEmpty {
                card(charges, now: context.date)
            }
        }
        .sheet(item: $editing) { RecurringPaymentEditor($0).presentationDragIndicator(.visible) }
        .sheet(isPresented: $showsAll) {
            NavigationStack {
                RecurringPaymentsPage()
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Готово") { showsAll = false }
                                .accessibilityIdentifier("close-recurring-payments")
                        }
                    }
            }
        }
    }

    private func card(_ charges: [UpcomingCharge], now: Date) -> some View {
        let heading = dynamicTypeSize.stack(spacing: 0)
        return VStack(alignment: .leading, spacing: 8) {
            heading {
                Text("Ближайшие списания")
                    .font(.title3.weight(design.headingWeight))
                    .headingTypeSize()
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                Button { showsAll = true } label: {
                    Text("Все")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(palette.action)
                        .frame(minWidth: 44, minHeight: 44, alignment: dynamicTypeSize.isAccessibilitySize ? .leading : .trailing)
                        .contentShape(Rectangle())
                }
                    .accessibilityHint("Открывает регулярные платежи")
                    .accessibilityIdentifier("open-all-recurring")
            }
            VStack(spacing: 0) {
                ForEach(charges) { charge in
                    row(charge, now: now)
                    if charge.id != charges.last?.id {
                        Divider().padding(.leading, dynamicTypeSize.isAccessibilitySize ? 0 : 41)
                    }
                }
            }
            Divider()
            monthTotal(now: now)
        }
        .padding(.horizontal, 17)
        .padding(.top, 11)
        .padding(.bottom, 13)
        .modifier(Card())
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("upcoming-charges")
    }

    private func row(_ charge: UpcomingCharge, now: Date) -> some View {
        let payment = charge.payment
        let appearance = RecurringPaymentAppearance(payment, category: store.category(for: payment.categoryID))
        let line = dynamicTypeSize.stack(spacing: dynamicTypeSize.isAccessibilitySize ? 2 : 10)
        return Button { editing = payment } label: {
            line {
                RecurringPaymentBadge(badge: appearance.badge)
                VStack(alignment: .leading, spacing: 2) {
                    Text(appearance.title)
                        .font(.subheadline.weight(.medium))
                    Text(verbatim: "\(dateLabel(charge)) · \(Self.relative(days: charge.daysAhead(from: now)))")
                        .font(.caption)
                        .foregroundStyle(palette.muted)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 4)
                Text(verbatim: money(payment.cents, in: payment.currency))
                    .font(.subheadline.weight(.medium))
                    .monospacedDigit()
                    .amountOnOneLine()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Открывает регулярный платёж")
        .accessibilityIdentifier("upcoming-charge")
    }

    @ViewBuilder
    private func monthTotal(now: Date) -> some View {
        let totals = store.chargesUntilMonthEnd(now: now)
        let row = dynamicTypeSize.stack(spacing: 2, rowAlignment: .firstTextBaseline)
        Group {
            if totals.isEmpty {
                Text("До конца месяца списаний больше нет")
                    .foregroundStyle(palette.muted)
            } else {
                row {
                    Text("До конца месяца").foregroundStyle(palette.muted)
                    Spacer(minLength: 8)
                    Text(verbatim: totals.map { money($0.cents, in: $0.currency) }.joined(separator: " + "))
                        .fontWeight(.semibold)
                        .monospacedDigit()
                        .multilineTextAlignment(dynamicTypeSize.isAccessibilitySize ? .leading : .trailing)
                }
            }
        }
        .font(.subheadline)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 2)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("upcoming-charges-total")
    }

    private func dateLabel(_ charge: UpcomingCharge) -> String {
        var format = Date.FormatStyle.dateTime.day().month(.wide).locale(appLocale)
        format.timeZone = charge.payment.calendar.timeZone
        return charge.date.formatted(format)
    }

    /// «сегодня», «завтра», «через 5 дней» in the app's language.
    static func relative(days: Int) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = appLocale
        formatter.dateTimeStyle = .named
        formatter.unitsStyle = .full
        return formatter.localizedString(from: DateComponents(day: days))
    }
}
