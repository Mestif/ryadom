import Foundation
import Testing
@testable import Ryadom

/// п.19: the first-launch walk-through shows once, on a phone without a journal or a family folder.
@MainActor @Suite("Знакомство при первом запуске")
struct OnboardingTests {
    private let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)

    private func settings(_ name: String) -> UserDefaults {
        UserDefaults(suiteName: "\(folder.lastPathComponent)-\(name)")!
    }

    private func store(_ name: String) -> FamilyStore {
        FamilyStore(defaults: settings("store-\(name)"),
                    storage: JournalStorage(url: folder.appendingPathComponent("\(name).json"), delay: 0))
    }

    @Test func shownOnceOnANewPhone() {
        let device = settings("new")
        let onboarding = Onboarding(defaults: device, store: store("empty"), connected: false)
        #expect(onboarding.shown)
        onboarding.finish()
        #expect(!onboarding.shown)
        #expect(!Onboarding(defaults: device, store: store("empty-again"), connected: false).shown, "Finished means finished")
    }

    @Test func answersOnTheWayDoNotEndIt() {
        let journal = store("answers")
        let onboarding = Onboarding(defaults: settings("answers"), store: journal, connected: false)
        journal.setCurrency(.eur)
        journal.setBudget(150_000, for: .now)
        #expect(onboarding.shown, "Decided at launch, not by the journal filling up")
    }

    @Test func notShownWithAJournal() {
        let device = settings("owner")
        let journal = store("owner")
        journal.setCurrency(.eur)
        #expect(!Onboarding(defaults: device, store: journal, connected: false).shown)
        #expect(!Onboarding(defaults: device, store: store("emptied"), connected: false).shown,
                "A phone that had a journal is past its first launch even if the journal is empty later")
    }

    @Test func notShownWithAFamilyFolder() {
        let device = settings("member")
        #expect(!Onboarding(defaults: device, store: store("member"), connected: true).shown)
        #expect(!Onboarding(defaults: device, store: store("member-again"), connected: false).shown)
    }

    @Test func journalWaitingForRecoveryDecidesNothing() throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data("not a journal".utf8).write(to: folder.appendingPathComponent("broken.json"))
        let device = settings("recovery")
        let broken = store("broken")
        #expect(broken.journalNeedsRecovery)
        #expect(!Onboarding(defaults: device, store: broken, connected: false).shown)
        #expect(Onboarding(defaults: device, store: store("fresh"), connected: false).shown)
    }

    /// The flow calls `setMyName` again when a joined family's journal arrives: the same name is the same person.
    @Test func chosenNameFindsTheFamilyMember() {
        let journal = store("family")
        journal.setMyName("Аня")
        let mine = journal.myMember?.id
        let family = journal.addMember(named: "Борис")
        #expect(family != nil)
        journal.update { $0.members = ($0.members ?? []) + [FamilyMember(name: "аня")] }
        let existing = journal.members.first { $0.name == "аня" }?.id
        journal.setMyName("Аня")
        #expect(journal.myMember?.id == existing)
        #expect(journal.myMember?.id != mine)
    }
}
