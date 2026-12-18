import Foundation
import Testing
@testable import Ryadom

@Suite("Демо-режим для промо-роликов")
struct PromoDemoTests {
    private let demoArguments = ["Ryadom", "-ryadom-ui-testing", "-ryadom-demo", "-demoDate", "2026-12-17"]

    @Test func demoNeedsBothFlags() {
        #expect(PromoDemo.isOn(demoArguments))
        #expect(!PromoDemo.isOn(["Ryadom", "-ryadom-demo"]))
        #expect(!PromoDemo.isOn(["Ryadom", "-ryadom-ui-testing"]))
    }

    @Test func demoNeverWritesTheWorkingJournalOrKeys() throws {
        // A stand-in for the working defaults with a journal under the old key.
        let workingSuite = "ryadom-tests-working-\(UUID().uuidString)"
        let working = UserDefaults(suiteName: workingSuite)!
        defer { working.removePersistentDomain(forName: workingSuite) }
        let original = try JSONEncoder().encode(FamilyData.demo())
        working.set(original, forKey: "ryadom.family-data.v1")
        let workingKeys = Set(working.dictionaryRepresentation().keys)

        let (defaults, journal) = PromoDemo.freshStorage(defaults: working)
        #expect(defaults !== working)
        #expect(journal != JournalStorage.defaultURL)
        #expect(journal.path.hasPrefix(FileManager.default.temporaryDirectory.path))

        let storage = JournalStorage(url: journal, delay: 0)
        let store = FamilyStore(defaults: defaults, storage: storage)
        store.update { $0 = .promo(now: PromoDemo.day(demoArguments)) }
        store.setBudget(120_000, for: PromoDemo.day(demoArguments))
        let list = try #require(store.lists.first)
        store.toggleItem(try #require(list.items.first).id, in: list.id)
        _ = storage.flush()

        #expect(working.data(forKey: "ryadom.family-data.v1") == original)
        #expect(Set(working.dictionaryRepresentation().keys) == workingKeys)
        #expect(FileManager.default.fileExists(atPath: journal.path))
        defaults.removePersistentDomain(forName: PromoDemo.suiteName)
    }

    @Test func eachLaunchStartsClean() throws {
        let (first, journal) = PromoDemo.freshStorage()
        first.set(true, forKey: "leftover")
        try FileManager.default.createDirectory(at: journal.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("{}".utf8).write(to: journal)

        let (second, again) = PromoDemo.freshStorage()
        #expect(second.object(forKey: "leftover") == nil)
        #expect(!FileManager.default.fileExists(atPath: again.path))
        second.removePersistentDomain(forName: PromoDemo.suiteName)
    }

    @Test func promoDataIsRich() {
        let now = PromoDemo.day(demoArguments)
        let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: now)
        #expect([parts.year, parts.month, parts.day, parts.hour, parts.minute] == [2026, 12, 17, 9, 41])
        let data = FamilyData.promo(now: now)
        let calendar = Calendar.current
        #expect(Set(data.entries.filter { $0.kind == .expense }.map(\.categoryID)) == Set(Category.allCases.map(\.rawValue)))
        #expect(data.entries.contains { $0.kind == .income })
        #expect(data.entries.allSatisfy { calendar.isDate($0.date, equalTo: now, toGranularity: .month) && $0.date <= now })
        #expect(data.inbox.count == 3)
        let week = calendar.dateInterval(of: .weekOfYear, for: now)!
        #expect((4...5).contains(data.events.filter { week.contains($0.date) }.count))
        #expect(data.lists.count == 3)
    }

    @Test func demoTextFollowsTheLanguage() {
        #expect(PromoDemo.text("Миша", language: "en") == "Ben")
        #expect(PromoDemo.text("Миша", language: "es") == "Diego")
        #expect(PromoDemo.text("Миша", language: "ru") == "Миша")
        #expect(PromoDemo.text("Нет в словаре", language: "en") == "Нет в словаре")
        #expect(PromoDemo.currency(language: "en") == .usd)
        #expect(PromoDemo.currency(language: "es") == .eur)
        #expect(PromoDemo.currency(language: "ru") == .byn)
        let english = PromoDemo.translations.values.map(\.en), spanish = PromoDemo.translations.values.map(\.es)
        #expect(Set(english).count == english.count && Set(spanish).count == spanish.count)
        #expect(!(english + spanish).contains { $0.range(of: "[А-Яа-яЁё]", options: .regularExpression) != nil })
    }
}
