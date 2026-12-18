import SwiftUI
import UniformTypeIdentifiers

@main
struct RyadomApp: App {
    private struct BudgetWidgetUpdate: Equatable {
        let revision: Int
        let phase: ScenePhase
        let theme: AppTheme
        let design: AppDesign
        let tint: FinanceCardTint
        let headline: FinanceCardHeadline
    }

    private struct RecurringRun: Equatable {
        let phase: ScenePhase
        let payments: [RecurringPayment]
        let includesIncome: Bool
        let eventSeries: Bool
    }

    @UIApplicationDelegateAdaptor(ReminderNotificationDelegate.self) private var notifications
    @Environment(\.scenePhase) private var scenePhase
    @State private var store = FamilyStore.shared
    @State private var synchronization = FamilySyncCoordinator.shared
    @State private var appLock = AppLock.shared
    @State private var onboarding = Onboarding.shared
    @AppStorage("ryadom.theme") private var theme = AppTheme.original
    @AppStorage(AppDesign.storageKey) private var design = AppDesign.confident
    @AppStorage(FinanceCardHeadline.storageKey) private var headline = FinanceCardHeadline.automatic
    @AppStorage(FinanceCardTint.storageKey(for: .confident)) private var confidentTint = FinanceCardTint.theme
    @AppStorage(FinanceCardTint.storageKey(for: .calmBank)) private var calmTint = FinanceCardTint.theme
    @AppStorage(ReminderTracking.enabledKey) private var tracksReminders = false

    private var tint: FinanceCardTint { design == .calmBank ? calmTint : confidentTint }

    /// Promo recordings keep the real animations that UI tests switch off.
    private static var promoDemo: Bool {
        #if DEBUG
        PromoDemo.isOn()
        #else
        false
        #endif
    }

    init() {
        // Every UI test starts from the default look, even after a test that changed it through the UI failed half-way;
        // without this, one failure left «Доходы» hidden and failed the income tests after it.
        // Launch arguments such as `-ryadom.design` still apply: they sit in their own domain above these keys.
        if ProcessInfo.processInfo.arguments.contains("-ryadom-ui-testing") {
            let keys = [Haptics.enabledKey, CompletionAttribution.enabledKey, ShoppingQuickEntry.suggestionsKey,
                        TodayShoppingStyle.storageKey,
                        FinanceCardSetup.storageKey, FinanceCardHeadline.storageKey, FinanceCardLayout.storageKey,
                        FinanceCardStyle.storageKey, AppDesign.storageKey, "ryadom.theme",
                        ReminderRepeat.enabledKey, ReminderRepeat.minutesKey, ReminderTracking.enabledKey,
                        EventRecurrenceSetting.enabledKey, AllDayReminder.minutesKey]
                + AppDesign.allCases.map(FinanceCardTint.storageKey(for:))
            keys.forEach(UserDefaults.standard.removeObject(forKey:))
            if !Self.promoDemo { UITestingSpeed.start() }
        }
        AppDesign.migrateRemovedDesigns()
        AppDesign.saved.applyNavigationTitles()
    }

    var body: some Scene {
        WindowGroup {
            Group {
                if store.journalNeedsRecovery {
                    JournalRecoveryView(bytes: store.recoveryData)
                } else if onboarding.shown {
                    // The folder sync below keeps running, so a family joined on the way arrives meanwhile.
                    OnboardingFlow { onboarding.finish() }
                } else {
                    FamilyHome()
                }
            }
                .environment(store)
                .environment(synchronization)
                .environment(\.appPalette, theme.palette)
                .environment(\.appDesign, design)
                .environment(\.financeCardTint, tint)
                .environment(\.locale, appLocale)
                .tint(theme.palette.action)
                .preferredColorScheme(theme.colorScheme)
                .hapticsPlayer()
                .transaction { if AppLock.uiTesting && !Self.promoDemo { $0.disablesAnimations = true } }
                // The lock window covers sheets too; this overlay only keeps the very first frame hidden.
                .overlay { if appLock.coverShown { AppLockCover(backdrop: true) } }
                .onChange(of: scenePhase, initial: true) { _, phase in
                    appLock.sceneChanged(to: phase)
                    if phase != .active { synchronization.stopForegroundSync() }
                }
                .onOpenURL { url in
                    if url == ExpenseOpenRequest.url { ExpenseOpenRequest.shared.request() }
                }
                .onChange(of: BudgetWidgetUpdate(revision: store.journalRevision, phase: scenePhase, theme: theme, design: design, tint: tint, headline: headline),
                          initial: true) {
                    store.publishBudgetWidget(design: design, theme: theme, tint: tint, headline: headline)
                    // Every change of the journal, here or from the other phone, and of the theme.
                    store.publishRemindersWidget(theme: theme)
                }
                .onChange(of: tracksReminders) { store.publishRemindersWidget(theme: theme) }
                .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
                    if scenePhase == .active, !store.recurringPayments.isEmpty || store.hasEventSeries {
                        store.generateRecurringPayments()
                        Task { await store.reconcileReminders() }
                    }
                    store.publishBudgetWidget(design: design, theme: theme, tint: tint, headline: headline)
                }
                .task(id: RecurringRun(phase: scenePhase, payments: store.recurringPayments, includesIncome: store.includesIncome,
                                      eventSeries: store.hasEventSeries)) {
                    guard !store.journalNeedsRecovery, scenePhase == .active else { return }
                    store.generateRecurringPayments()
                    await store.reconcileReminders()
                    guard !store.recurringPayments.isEmpty || store.hasEventSeries else { return }
                    while !Task.isCancelled {
                        do { try await Task.sleep(for: .seconds(60)) }
                        catch { return }
                        if store.generateRecurringPayments() { await store.reconcileReminders() }
                    }
                }
                .task(id: scenePhase) {
                    guard !store.journalNeedsRecovery else { return }
                    if scenePhase == .active {
                        await ShoppingLiveActivity.refresh(using: store)
                    } else {
                        store.flush()
                    }
                }
                .task(id: scenePhase == .active ? synchronization.connection?.bookmark : nil) {
                    guard scenePhase == .active else { return }
                    await synchronization.synchronizeWhileActive(store)
                }
                .task(id: scenePhase) {
                    guard scenePhase == .active, QuickJournal.directory != nil else { return }
                    store.publishShoppingWidget()
                    // A widget can run in its own process while this scene is active.
                    while !Task.isCancelled {
                        _ = store.consumeQuickJournalEdits()
                        do { try await Task.sleep(for: .seconds(2)) }
                        catch { return }
                    }
                }
                .task(id: store.journalRevision) {
                    guard !store.journalNeedsRecovery else { return }
                    store.publishShoppingWidget()
                    await ShoppingLiveActivity.refresh(using: store)
                    guard scenePhase == .active, synchronization.connection != nil else { return }
                    do { try await Task.sleep(for: .seconds(3)) }
                    catch { return }
                    guard scenePhase == .active, !Task.isCancelled else { return }
                    await synchronization.syncEditedJournal(store)
                }
        }
    }
}

private struct JournalRecoveryView: View {
    @Environment(\.appPalette) private var palette
    @State private var exporting = false
    @State private var exportFailed = false
    let bytes: Data?

    var body: some View {
        VStack(spacing: 16) {
            EmptyNotice(
                title: "Журнал не открылся",
                message: "Исходные данные сохранены. Вы можете выгрузить копию для восстановления.",
                symbol: "externaldrive.badge.exclamationmark"
            )
            if bytes != nil {
                ActionPill(title: "Выгрузить копию журнала", icon: "square.and.arrow.up") { exporting = true }
                    .accessibilityIdentifier("export-recovery-journal")
            }
        }
        .padding(22)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(palette.ink)
        .background(palette.paper.ignoresSafeArea())
        .fileExporter(
            isPresented: $exporting,
            document: bytes.map(JournalRecoveryDocument.init(bytes:)),
            contentType: .data,
            defaultFilename: "Ryadom-journal-recovery"
        ) { result in
            if case .failure = result { exportFailed = true }
        }
        .alert("Не удалось выгрузить журнал", isPresented: $exportFailed) {
            Button("Готово", role: .cancel) {}
        }
    }
}

private struct JournalRecoveryDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.data] }
    let bytes: Data

    init(bytes: Data) { self.bytes = bytes }

    init(configuration: ReadConfiguration) throws {
        guard let bytes = configuration.file.regularFileContents else {
            throw CocoaError(.fileReadCorruptFile)
        }
        self.bytes = bytes
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: bytes)
    }
}

/// UI tests only: XCTest waits for the app to settle after every tap and swipe, and that wait was a third of the
/// full run. Without UIKit animations and with every window's layers at 100× speed it settles at once; screens and
/// states are the same, only reached sooner.
enum UITestingSpeed {
    @MainActor private static var observer: NSObjectProtocol?

    @MainActor static func start() {
        UIView.setAnimationsEnabled(false)
        observer = NotificationCenter.default.addObserver(forName: UIWindow.didBecomeVisibleNotification, object: nil,
                                                          queue: .main) { note in
            MainActor.assumeIsolated { (note.object as? UIWindow)?.layer.speed = 100 }
        }
    }
}
