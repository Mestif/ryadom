import Foundation
import Testing
@testable import Ryadom

/// «Ближайшие списания»: which recurring expenses come next and what is left to pay this month.
@Suite("Ближайшие списания")
struct UpcomingChargesTests {
    private let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Minsk")!
        return calendar
    }

    private func date(_ month: Int, _ day: Int, hour: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: 2027, month: month, day: day, hour: hour))!
    }

    private func day(_ month: Int, _ day: Int) -> PaymentDay { PaymentDay(date(month, day), in: calendar) }

    @Test func genericCategoriesUseTheTrimmedNameAndAStableColour() {
        let other = ExpenseCategory(Category.other)
        func badge(_ title: String, categoryID: String = Category.other.rawValue) -> RecurringPaymentAppearance.Badge {
            let payment = template(title, cents: 1_000, start: day(1, 1), category: categoryID)
            return RecurringPaymentAppearance(payment, category: other).badge
        }

        #expect(badge("  Облако") == .initial("О", .home))
        #expect(badge("облако", categoryID: "") == .initial("О", .home))
        #expect(badge("Музыка") == .initial("М", .health))
        #expect(badge("Énergie") == badge("E\u{301}nergie"))
        #expect(badge("365") == badge(" 365 "))
    }

    @Test func meaningfulIconsAreKeptAndUnavailableIconsUseTheDisplayedTitle() {
        let home = ExpenseCategory(Category.home)
        let payment = template("Интернет", cents: 1_000, start: day(1, 1))
        #expect(RecurringPaymentAppearance(payment, category: home).badge == .symbol("house", .home))

        let custom = ExpenseCategory(name: "Резерв", icon: "unavailable-symbol", style: .other)
        let untitled = template("", cents: 1_000, start: day(1, 1), category: custom.id)
        let appearance = RecurringPaymentAppearance(untitled, category: custom)
        #expect(appearance.title == "Резерв")
        #expect(appearance.badge != RecurringPaymentAppearance.Badge.symbol(custom.icon, .other))
        if case let .initial(letter, _) = appearance.badge {
            #expect(letter == "Р")
        } else {
            Issue.record("The unavailable symbol should show the initial")
        }
    }

    private func template(_ note: String, cents: Int64, currency: Currency = .byn, start: PaymentDay,
                          frequency: RecurringPayment.Frequency = .monthly, kind: EntryKind = .expense,
                          category: String = "home") -> RecurringPayment {
        RecurringPayment(cents: cents, currency: currency, categoryID: category, note: note, kind: kind, frequency: frequency,
                         monthlyDay: start.day, start: start, timeZoneID: calendar.timeZone.identifier)
    }

    /// Internet on the 13th, music on the 31st, a weekly cloud plan in euros from Thursday the 11th,
    /// and three that never show: paused, an income and one that ended in February.
    private func store() -> FamilyStore {
        let store = FamilyStore(defaults: UserDefaults(suiteName: folder.lastPathComponent)!,
                                storage: JournalStorage(url: folder.appendingPathComponent("journal.json"), delay: 0))
        var paused = template("Спортзал", cents: 6_000, start: day(1, 12))
        paused.paused = true
        var ended = template("Журнал", cents: 500, start: day(1, 20))
        ended.end = day(2, 28)
        for payment in [
            template("Интернет", cents: 2_500, start: day(1, 13)),
            template("Музыка", cents: 999, start: day(1, 31)),
            template("Облако", cents: 299, currency: .eur, start: day(3, 11), frequency: .weekly, category: "other"),
            paused,
            template("Зарплата", cents: 150_000, start: day(1, 15), kind: .income, category: "income-salary"),
            ended
        ] {
            #expect(store.saveRecurringPayment(payment))
        }
        return store
    }

    @Test func nearestFiveChargesSoonestFirst() {
        let now = date(3, 10)
        let charges = store().upcomingCharges(now: now)
        #expect(charges.map(\.payment.note) == ["Облако", "Интернет", "Облако", "Облако", "Музыка"])
        #expect(charges.map(\.day) == [day(3, 11), day(3, 13), day(3, 18), day(3, 25), day(3, 31)])
        #expect(charges.map { $0.daysAhead(from: now) } == [1, 3, 8, 15, 21])
        #expect(store().upcomingCharges(now: now, limit: 3).count == 3)
    }

    @Test func monthTotalPerCurrencyMainFirst() {
        let totals = store().chargesUntilMonthEnd(now: date(3, 10))
        #expect(totals.map(\.currency) == [.byn, .eur])
        #expect(totals.map(\.cents) == [2_500 + 999, 3 * 299])
        let lastDay = store().chargesUntilMonthEnd(now: date(3, 31))
        #expect(lastDay.map(\.cents) == [999], "The music charge of the 31st is still to come; the cloud's next is in April")
    }

    @Test func chargeTodayIsComingUntilItIsRecorded() {
        let store = store()
        let now = date(3, 13)
        #expect(store.upcomingCharges(now: now).first?.payment.note == "Интернет")
        #expect(store.upcomingCharges(now: now).first?.daysAhead(from: now) == 0)

        // Opening the app turns today's charge into a payment to review; it leaves the block.
        #expect(store.generateRecurringPayments(now: now))
        let next = store.upcomingCharges(now: now, limit: 10)
        #expect(!next.contains { $0.payment.note == "Интернет" && $0.day == day(3, 13) })
        #expect(next.contains { $0.payment.note == "Интернет" && $0.day == day(4, 13) })
    }

    /// The owner's fix: one monthly subscription showed its dates up to April. Only a month ahead counts now,
    /// up to the same date next month inclusive.
    @Test func onlyAMonthAhead() {
        let store = FamilyStore(defaults: UserDefaults(suiteName: folder.lastPathComponent + "-month")!,
                                storage: JournalStorage(url: folder.appendingPathComponent("month.json"), delay: 0))
        #expect(store.saveRecurringPayment(template("Подписка", cents: 1_299, start: day(1, 20))))
        let now = date(3, 10)
        #expect(store.upcomingCharges(now: now).map(\.day) == [day(3, 20)])
        #expect(store.upcomingCharges(now: date(3, 20)).map(\.day) == [day(3, 20), day(4, 20)],
                "Today and the same date next month are both in")
        #expect(store.chargesUntilMonthEnd(now: now).map(\.cents) == [1_299], "«До конца месяца» is unchanged")

        let yearly = template("Страховка", cents: 40_000, start: day(6, 1), frequency: .yearly)
        let later = FamilyStore(defaults: UserDefaults(suiteName: folder.lastPathComponent + "-yearly")!,
                                storage: JournalStorage(url: folder.appendingPathComponent("yearly.json"), delay: 0))
        #expect(later.saveRecurringPayment(yearly))
        #expect(later.upcomingCharges(now: now).isEmpty, "Nothing within a month: the card is not shown")
        #expect(later.upcomingCharges(now: date(5, 1)).map(\.day) == [day(6, 1)])
    }

    @Test func nothingComingWithoutActiveExpenses() {
        let store = FamilyStore(defaults: UserDefaults(suiteName: folder.lastPathComponent + "-empty")!,
                                storage: JournalStorage(url: folder.appendingPathComponent("empty.json"), delay: 0))
        #expect(store.upcomingCharges(now: date(3, 10)).isEmpty)
        var paused = template("Спортзал", cents: 6_000, start: day(1, 12))
        paused.paused = true
        #expect(store.saveRecurringPayment(paused))
        #expect(store.saveRecurringPayment(template("Зарплата", cents: 150_000, start: day(1, 15), kind: .income, category: "income-salary")))
        #expect(store.upcomingCharges(now: date(3, 10)).isEmpty)
        #expect(store.chargesUntilMonthEnd(now: date(3, 10)).isEmpty)
    }
}
