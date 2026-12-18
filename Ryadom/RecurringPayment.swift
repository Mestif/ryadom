import CryptoKit
import Foundation

/// A date in the payment's own time zone, independent of the device opening the journal.
struct PaymentDay: Codable, Hashable, Comparable {
    let year: Int
    let month: Int
    let day: Int

    init(_ date: Date, in calendar: Calendar) {
        let fields = calendar.dateComponents([.year, .month, .day], from: date)
        year = fields.year!
        month = fields.month!
        day = fields.day!
    }

    func date(in calendar: Calendar) -> Date? {
        guard (1...9999).contains(year), (1...12).contains(month), (1...31).contains(day),
              let date = calendar.date(from: DateComponents(year: year, month: month, day: day)),
              PaymentDay(date, in: calendar) == self else { return nil }
        return date
    }

    static func < (lhs: Self, rhs: Self) -> Bool {
        (lhs.year, lhs.month, lhs.day) < (rhs.year, rhs.month, rhs.day)
    }
}

struct RecurringPayment: Identifiable, Codable, Equatable, JournalRecord {
    enum Frequency: String, Codable, CaseIterable {
        case weekly, monthly, yearly
    }

    enum Mode: String, Codable, CaseIterable {
        case review, automatic
    }

    var id = UUID()
    var cents: Int64
    var currency: Currency
    var categoryID: String
    var note: String
    var kind: EntryKind = .expense
    var authorID: UUID?
    var frequency: Frequency = .monthly
    var monthlyDay: Int
    var start: PaymentDay
    var end: PaymentDay?
    var timeZoneID: String
    var mode: Mode = .review
    var reminds = false
    var paused = false
    /// Resuming starts from this day, without generating the occurrences missed during the pause.
    var resumedOn: PaymentDay?
    var updatedAt: Date?

    var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: timeZoneID) ?? .gmt
        return calendar
    }

    var isValid: Bool {
        (1...999_999_999).contains(cents) && kind != .transfer && !categoryID.isEmpty &&
        (1...31).contains(monthlyDay) && TimeZone(identifier: timeZoneID) != nil &&
        start.date(in: calendar) != nil &&
        (end.map { $0 >= start && $0.date(in: calendar) != nil } ?? true) &&
        (resumedOn.map { $0.date(in: calendar) != nil } ?? true)
    }

    private var firstEligibleDay: PaymentDay { max(start, resumedOn ?? start) }

    /// The current cycle and the previous two cycles. A payment before its anchor,
    /// after its end date, or already processed by either family member is skipped.
    func dueDays(at now: Date, after lastProcessed: PaymentDay?) -> [PaymentDay] {
        let today = PaymentDay(now, in: calendar)
        guard !paused, today >= firstEligibleDay, let startDate = start.date(in: calendar) else { return [] }
        let current = cycle(at: today, from: startDate)
        return (max(0, current - 2)...current).compactMap { index in
            guard let day = occurrence(index, from: startDate), day >= firstEligibleDay, day <= today,
                  end.map({ day <= $0 }) ?? true, lastProcessed.map({ day > $0 }) ?? true else { return nil }
            return day
        }
    }

    /// Upcoming occurrences, including the first day when the start date is in the future.
    func upcomingDays(from day: PaymentDay, limit: Int = 1) -> [PaymentDay] {
        guard !paused, limit > 0, let startDate = start.date(in: calendar) else { return [] }
        let first = max(day, firstEligibleDay)
        let current = cycle(at: first, from: startDate)
        return (current...(current + limit)).compactMap { index in
            guard let candidate = occurrence(index, from: startDate), candidate >= first,
                  end.map({ candidate <= $0 }) ?? true else { return nil }
            return candidate
        }.prefix(limit).map { $0 }
    }

    private func cycle(at day: PaymentDay, from startDate: Date) -> Int {
        switch frequency {
        case .weekly:
            guard let date = day.date(in: calendar) else { return 0 }
            return max(0, (calendar.dateComponents([.day], from: startDate, to: date).day ?? 0) / 7)
        case .monthly:
            return max(0, (day.year - start.year) * 12 + day.month - start.month)
        case .yearly:
            return max(0, day.year - start.year)
        }
    }

    private func occurrence(_ index: Int, from startDate: Date) -> PaymentDay? {
        let calendar = calendar
        if frequency == .weekly {
            return calendar.date(byAdding: .day, value: index * 7, to: startDate).map { PaymentDay($0, in: calendar) }
        }
        let months = frequency == .monthly ? index : index * 12
        guard let first = calendar.date(from: DateComponents(year: start.year, month: start.month)),
              let month = calendar.date(byAdding: .month, value: months, to: first),
              let count = calendar.range(of: .day, in: .month, for: month)?.count,
              let date = calendar.date(byAdding: .day, value: min(frequency == .monthly ? monthlyDay : start.day, count) - 1, to: month)
        else { return nil }
        return PaymentDay(date, in: calendar)
    }

    func occurrenceID(on day: PaymentDay, forReview: Bool = false) -> UUID {
        let key = "ryadom.recurring|\(id.uuidString)|\(day.year)-\(day.month)-\(day.day)|\(forReview ? "review" : "entry")"
        let bytes = Array(SHA256.hash(data: Data(key.utf8)).prefix(16))
        return UUID(uuid: (bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7],
                           bytes[8], bytes[9], bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]))
    }
}

struct RecurringPaymentReview: Codable, Equatable {
    let entryID: UUID
    let kind: EntryKind
    let authorID: UUID?
    let note: String
}
