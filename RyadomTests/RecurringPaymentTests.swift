import Foundation
import Testing
@testable import Ryadom

struct RecurringPaymentTests {
    private let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Minsk")!
        return calendar
    }

    private func date(_ year: Int, _ month: Int, _ day: Int, hour: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }

    private func day(_ year: Int, _ month: Int, _ day: Int) -> PaymentDay {
        PaymentDay(date(year, month, day), in: calendar)
    }

    private func template(start: PaymentDay, mode: RecurringPayment.Mode = .review) -> RecurringPayment {
        RecurringPayment(cents: 2_500, currency: .byn, categoryID: "home", note: "Интернет",
                         monthlyDay: start.day, start: start, timeZoneID: calendar.timeZone.identifier, mode: mode)
    }

    private func store(_ name: String) -> FamilyStore {
        let suite = "\(folder.lastPathComponent)-\(name)"
        return FamilyStore(defaults: UserDefaults(suiteName: suite)!,
                           storage: JournalStorage(url: folder.appendingPathComponent("\(name).json"), delay: 0))
    }

    @Test func monthlyAndYearlySchedulesReturnToTheOriginalDay() {
        var monthly = template(start: day(2027, 1, 31))
        #expect(monthly.dueDays(at: date(2027, 4, 30), after: nil) ==
                [day(2027, 2, 28), day(2027, 3, 31), day(2027, 4, 30)])
        monthly.end = day(2027, 3, 31)
        #expect(monthly.dueDays(at: date(2027, 4, 30), after: day(2027, 2, 28)) == [day(2027, 3, 31)])
        #expect(monthly.dueDays(at: date(2027, 8, 1), after: nil).isEmpty)

        var yearly = template(start: day(2024, 2, 29))
        yearly.frequency = .yearly
        #expect(yearly.upcomingDays(from: day(2025, 1, 1), limit: 4) ==
                [day(2025, 2, 28), day(2026, 2, 28), day(2027, 2, 28), day(2028, 2, 29)])
    }

    @Test func weeklyUsesTheTemplatesTimeZoneAndWaitsForStart() {
        var weekly = template(start: day(2027, 1, 2))
        weekly.frequency = .weekly
        #expect(weekly.dueDays(at: date(2027, 1, 2).addingTimeInterval(-1), after: nil).isEmpty)
        #expect(weekly.dueDays(at: date(2027, 1, 23), after: nil) ==
                [day(2027, 1, 9), day(2027, 1, 16), day(2027, 1, 23)])
        #expect(weekly.upcomingDays(from: day(2027, 1, 24)) == [day(2027, 1, 30)])
    }

    @Test func pauseResumeAndUndoKeepProcessedOccurrences() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let journal = store("a")
        var payment = template(start: day(2027, 1, 1), mode: .automatic)
        payment.reminds = true
        #expect(journal.saveRecurringPayment(payment))
        #expect(journal.generateRecurringPayments(now: date(2027, 1, 1)))
        journal.setRecurringPaused(payment.id, true)
        #expect(!journal.generateRecurringPayments(now: date(2027, 3, 1)))
        #expect(journal.recurringReminders(after: date(2027, 3, 1)).isEmpty)
        journal.setRecurringPaused(payment.id, false, now: date(2027, 3, 1))
        #expect(journal.generateRecurringPayments(now: date(2027, 3, 1)))
        #expect(Set(journal.entries.map(\.id)) == [
            payment.occurrenceID(on: day(2027, 1, 1)), payment.occurrenceID(on: day(2027, 3, 1))
        ])
        journal.deleteEntry(payment.occurrenceID(on: day(2027, 3, 1)))
        let removed = try #require(journal.deleteRecurringPayment(payment.id))
        #expect(journal.restore(removed))
        #expect(!journal.generateRecurringPayments(now: date(2027, 3, 1)))
        #expect(journal.entries.count == 1)
    }

    @Test func bothPhonesAndBothModesConvergeThroughTheFamilyFolder() async throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let a = store("a"), b = store("b")
        var payment = template(start: day(2027, 1, 15))
        payment.authorID = UUID()
        #expect(a.saveRecurringPayment(payment))
        #expect(b.saveRecurringPayment(payment))
        let now = date(2027, 1, 15)
        #expect(a.generateRecurringPayments(now: now))
        #expect(b.generateRecurringPayments(now: now))
        #expect(JournalMerge.combine(local: a.data, remote: b.data).inbox.count == 1)

        let review = try #require(b.inbox.first)
        b.save(LedgerEntry(cents: review.cents, categoryID: "home", date: review.date), confirming: review.id)
        #expect(b.entries.first?.authorID == payment.authorID)
        #expect(b.entries.first?.id == payment.occurrenceID(on: day(2027, 1, 15)))

        let engine = FolderSync()
        let file = folder.appendingPathComponent("Ryadom-journal.json")
        let connection = FolderConnection(name: "Family", bookmark: Data())
        _ = try await engine.exchange(at: file, connection: connection, local: a.data, localChanged: true, adoptInitialJournal: false)
        let updated = try await engine.exchange(at: file, connection: connection, local: b.data, localChanged: true, adoptInitialJournal: false)
        let merged = try #require(updated.journal)
        #expect(merged.entries.count == 1)
        #expect(merged.inbox.isEmpty)
        let outer = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])
        #expect(outer["version"] as? Int == 8)

        // The same date can go straight to the journal on another phone after a mode change.
        let automatic = store("automatic")
        payment.mode = .automatic
        #expect(automatic.saveRecurringPayment(payment))
        #expect(automatic.generateRecurringPayments(now: now))
        let mixed = JournalMerge.combine(local: a.data, remote: automatic.data)
        #expect(mixed.entries.map(\.id) == merged.entries.map(\.id))
        #expect(mixed.inbox.isEmpty)
        #expect(mixed.recurringThrough?[payment.journalKey] == day(2027, 1, 15))
    }

    @Test func incomeIsOptInAndReviewKeepsItsKindAndComment() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let journal = store("income")
        var payment = template(start: day(2027, 1, 9))
        payment.kind = .income
        payment.categoryID = IncomeCategory.salary.rawValue
        payment.note = ""
        payment.reminds = true
        #expect(journal.saveRecurringPayment(payment))
        #expect(!journal.generateRecurringPayments(now: date(2027, 1, 9)))
        #expect(journal.recurringReminders(after: date(2027, 1, 8)).isEmpty)
        journal.setIncludesIncome(true)
        let reminders = journal.recurringReminders(after: date(2027, 1, 8))
        #expect(reminders.count == 3)
        #expect(reminders.first?.date == date(2027, 1, 8, hour: 9))
        #expect(AmountPrivacy.masked(try #require(reminders.first).body).contains("•••"))
        #expect(journal.generateRecurringPayments(now: date(2027, 1, 9)))
        let review = try #require(journal.inbox.first)
        #expect(review.recurring?.note == "")
        journal.save(LedgerEntry(cents: review.cents, categoryID: payment.categoryID, date: review.date), confirming: review.id)
        #expect(journal.entries.first?.kind == .income)
        #expect(journal.inbox.isEmpty)
        #expect(!journal.generateRecurringPayments(now: date(2027, 1, 9)))
    }

    @Test func lateGenerationDoesNotRestoreADeletedEntryOrIgnoredReview() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let a = store("a"), b = store("b")
        let automatic = template(start: day(2025, 1, 15), mode: .automatic)
        let review = template(start: day(2025, 1, 15))
        for store in [a, b] {
            #expect(store.saveRecurringPayment(automatic))
            #expect(store.saveRecurringPayment(review))
        }
        #expect(a.generateRecurringPayments(now: date(2025, 1, 15)))
        a.deleteEntry(try #require(a.entries.first).id)
        a.ignore(try #require(a.inbox.first).id)
        #expect(b.generateRecurringPayments(now: date(2025, 1, 22)))
        let merged = JournalMerge.combine(local: a.data, remote: b.data)
        #expect(merged.entries.isEmpty)
        #expect(merged.inbox.isEmpty)
    }
}
