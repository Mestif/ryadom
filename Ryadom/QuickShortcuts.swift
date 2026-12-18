import AppIntents
import Foundation

struct RyadomShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: OpenExpenseIntent(),
            phrases: ["Расход в \(.applicationName)"],
            shortTitle: "Расход",
            systemImageName: "plus"
        )
    }
}

struct QueueWalletPaymentIntent: AppIntent {
    static let title: LocalizedStringResource = "Добавить платёж на проверку"
    static let description = IntentDescription("Передаёт платёж Apple Pay во входящие «Рядом».")
    static var openAppWhenRun: Bool { false }

    // Text accepts any Shortcuts variable: the Wallet amount arrives as «12,40 BYN» and carries its currency.
    @Parameter(title: "Сумма") var amount: String
    @Parameter(title: "Продавец") var merchant: String
    @Parameter(title: "Валюта") var currency: String?
    @Parameter(title: "Дата") var date: Date?

    @MainActor
    func perform() async throws -> some IntentResult {
        let shop = merchant.cleaned.isEmpty ? "Apple Pay" : merchant.cleaned
        let explicit = currency.map { $0.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() } ?? ""
        let paymentCurrency = Currency(rawValue: explicit) ?? StatementParser.currency(in: amount) ?? FamilyStore.shared.currency
        let minorUnits = StatementParser.amount(amount).map { NSDecimalNumber(decimal: abs($0) * 100).doubleValue.rounded() } ?? 0
        guard explicit.isEmpty || Currency(rawValue: explicit) != nil, shop.count <= 512,
              (1...999_999_999).contains(minorUnits)
        else {
            // What Shortcuts actually passed, so a failed Wallet run can be diagnosed on the Apple Pay page.
            let received = String(localized: "Сумма: «\(amount)», продавец: «\(merchant)», валюта: «\(currency ?? "")»")
            UserDefaults.standard.set(received, forKey: FamilyStore.lastWalletFailureKey)
            UserDefaults.standard.set(Date.now.timeIntervalSince1970, forKey: FamilyStore.lastWalletFailureAtKey)
            // Shortcuts shows this outside the app; «Скрывать суммы» keeps the amount on the Apple Pay page only.
            throw InvalidPayment(received: AmountPrivacy.isOn ? nil : received)
        }

        let store = FamilyStore.shared
        guard !store.journalNeedsRecovery else { throw QuickJournal.Failure.unavailable }
        try QuickJournal.enqueue(.payment(merchant: shop, cents: Int64(minorUnits), currency: paymentCurrency.rawValue, date: date ?? .now))
        guard store.consumeQuickJournalEdits() else { throw QuickJournal.Failure.unavailable }
        await FamilySyncCoordinator.shared.syncEditedJournal(store)
        return .result()
    }

    private struct InvalidPayment: LocalizedError {
        let received: String?
        var errorDescription: String? {
            guard let received else { return String(localized: "Не удалось прочитать платёж.") }
            return String(localized: "Не удалось прочитать платёж. \(received)")
        }
    }
}
