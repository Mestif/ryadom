import SwiftUI
import UniformTypeIdentifiers
import UserNotifications
import WidgetKit

struct SettingsPage: View {
    @AppStorage(CompletionAttribution.enabledKey) private var showsCompletionAttribution = true
    @AppStorage(ShoppingQuantity.enabledKey) private var recognizeQuantity = true
    @AppStorage(ShoppingQuickEntry.suggestionsKey) private var showShoppingSuggestions = true
    @Environment(FamilyStore.self) private var store
    @Environment(\.appPalette) private var palette
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.scenePhase) private var scenePhase
    @Environment(FamilySyncCoordinator.self) private var synchronization
    @AppStorage("ryadom.theme") private var theme = AppTheme.original
    @AppStorage(AppDesign.storageKey) private var design = AppDesign.confident
    @State private var choosingFolder = false
    @State private var creatingFolder = false
    @State private var pickerFailed = false
    @State private var invitation: FamilyFolderAccess?
    @State private var exportedCopies: ExportedCopies?
    @State private var confirmingDiscard = false
    @State private var notificationStatus: UNAuthorizationStatus?
    @AppStorage(ReminderRepeat.enabledKey) private var repeatsReminders = false
    @AppStorage(ReminderTracking.enabledKey) private var tracksReminders = false
    @AppStorage(ReminderRepeat.minutesKey) private var repeatMinutes = 15
    @AppStorage(EventRecurrenceSetting.enabledKey) private var recurrenceEnabled = true
    @AppStorage(AllDayReminder.minutesKey) private var allDayMinutes = AllDayReminder.defaultMinutes

    @State private var iCloudAvailable: Bool?
    @AppStorage(FamilyStore.lastWalletPaymentKey) private var lastWalletPayment: Double = 0
    @AppStorage(AppLock.enabledKey) private var appLockEnabled = false
    @AppStorage(AppLock.delayKey) private var appLockDelay = AppLockDelay.oneMinute
    @AppStorage(AmountPrivacy.key, store: AmountPrivacy.defaults) private var hideAmounts = false
    @AppStorage(Haptics.enabledKey) private var hapticsEnabled = true
    @State private var authentication = DeviceAuthentication.current
    @State private var lockSwitch = false
    @State private var identityRevision = 0
    @State private var replayingOnboarding = false

    private struct CloudStatusRequest: Equatable {
        let phase: ScenePhase
        let bookmark: Data?
        let identityRevision: Int
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    myName
                    familySync
                    applePay
                    currency
                    appearance
                    haptics
                    expenseTools
                    incomeBudget
                    CategoryBudgetSettings()
                    accountsSettings
                    reminders
                    completionAttribution
                    VStack(alignment: .leading, spacing: 9) {
                        heading("Списки")
                        VStack(spacing: 14) {
                            Toggle("Распознавать количество", isOn: $recognizeQuantity)
                                .accessibilityIdentifier("recognize-shopping-quantity")
                            Toggle("Подсказывать частые покупки", isOn: $showShoppingSuggestions)
                                .accessibilityIdentifier("show-shopping-suggestions")
                        }
                            .font(.headline)
                            .tint(palette.action)
                            .padding(12)
                            .modifier(Card())
                    }
                    security
                    onboardingReplay
                }
                .frame(maxWidth: 560)
                .padding(18)
                .frame(maxWidth: .infinity)
            }
            .background(palette.paper.ignoresSafeArea())
            .foregroundStyle(palette.ink)
            .navigationTitle("Настройки")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Готово") { dismiss() }
                        .accessibilityIdentifier("close-settings")
                }
            }
            .fileImporter(isPresented: $choosingFolder, allowedContentTypes: [.folder], onCompletion: connect)
            .sheet(item: $invitation) { FolderInvitationSheet(access: $0) }
            .sheet(item: $exportedCopies) { ExportFilesSheet(urls: $0.urls) }
            .fullScreenCover(isPresented: $replayingOnboarding) {
                OnboardingFlow(replay: true) { replayingOnboarding = false }
            }
            .onReceive(NotificationCenter.default.publisher(for: .NSUbiquityIdentityDidChange)) { _ in
                identityRevision += 1
            }
            .task(id: CloudStatusRequest(phase: scenePhase, bookmark: synchronization.connection?.bookmark, identityRevision: identityRevision)) {
                guard scenePhase == .active else { return }
                iCloudAvailable = nil
                let available = await synchronization.iCloudDriveAvailable()
                if !Task.isCancelled { iCloudAvailable = available }
            }
            .task(id: scenePhase) {
                if scenePhase == .active {
                    notificationStatus = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
                    authentication = DeviceAuthentication.current
                }
            }
        }
    }

    private var completionAttribution: some View {
        Toggle("Показывать, кто отметил", isOn: $showsCompletionAttribution)
            .font(.headline)
            .tint(palette.action)
            .padding(12)
            .modifier(Card())
            .accessibilityIdentifier("show-completion-attribution")
    }

    private var myName: some View {
        NavigationLink {
            FamilyNameSettings()
        } label: {
            HStack(spacing: 10) {
                SymbolTile(symbol: "person.crop.circle", color: palette.mint)
                    .hiddenAtAccessibilitySizes()
                VStack(alignment: .leading, spacing: 2) {
                    Text("Моё имя").font(.headline)
                    if let member = store.myMember {
                        Text(store.memberLabel(member.id) ?? member.name)
                            .font(.subheadline)
                            .foregroundStyle(palette.muted)
                    } else {
                        Text("Выбрать или добавить имя")
                            .font(.subheadline)
                            .foregroundStyle(palette.muted)
                    }
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.right").font(.caption).accessibilityHidden(true)
            }
            .padding(12)
            .modifier(Card())
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("open-my-name")
    }

    private var applePay: some View {
        NavigationLink { ApplePaySetupPage() } label: {
            settingsRow("creditcard.and.123", palette.softBlue, "Apple Pay",
                        lastWalletPayment > 0 ? "Подключено" : "Платежи из Wallet во входящие")
                .padding(12)
                .modifier(Card())
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("open-apple-pay-setup")
    }

    private var expenseTools: some View {
        VStack(spacing: 0) {
            NavigationLink { CategoriesPage() } label: {
                settingsRow("tag", palette.peach, store.includesIncome ? "Категории" : "Категории расходов",
                            store.includesIncome ? "Расходов и доходов: названия, иконки и цвета" : "Названия, иконки и цвета")
                    .padding(12)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("open-categories")
            Divider().padding(.leading, 62)
            NavigationLink { StatementImportPage() } label: {
                settingsRow("square.and.arrow.down", palette.lilac, "Импорт операций", "CSV или PDF из банка")
                    .padding(12)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("open-statement-import")
            Divider().padding(.leading, 62)
            NavigationLink { OperationExportPage() } label: {
                settingsRow("square.and.arrow.up", palette.mint, "Экспорт CSV", "Операции за период для Excel и Numbers")
                    .padding(12)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("open-operation-export")
            Divider().padding(.leading, 62)
            NavigationLink { RecurringPaymentsPage() } label: {
                settingsRow("arrow.clockwise", palette.softBlue, "Регулярные платежи", "Подписки и повторяющиеся операции")
                    .padding(12)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("open-recurring-payments")
        }
        .modifier(Card())
    }

    /// A tappable settings item in the style of «Моё имя» and «Валюта»: tile, title, subtitle and chevron.
    private func settingsRow(_ symbol: String, _ color: Color, _ title: LocalizedStringKey, _ subtitle: LocalizedStringKey) -> some View {
        settingsRow(symbol, color, title, Text(subtitle))
    }

    private func settingsRow(_ symbol: String, _ color: Color, _ title: LocalizedStringKey, _ subtitle: Text) -> some View {
        HStack(spacing: 10) {
            SymbolTile(symbol: symbol, color: color)
                .hiddenAtAccessibilitySizes()
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                subtitle.font(.caption).foregroundStyle(palette.muted)
            }
            Spacer(minLength: 4)
            Image(systemName: "chevron.right").font(.caption).accessibilityHidden(true)
        }
    }

    /// The first-launch walk-through (`Onboarding.swift`) with the current values filled in.
    private var onboardingReplay: some View {
        Button { replayingOnboarding = true } label: {
            settingsRow("hand.wave", palette.mint, "Пройти знакомство заново", "Имя, семья, валюта, бюджет и Apple Pay")
                .padding(12)
                .modifier(Card())
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("replay-onboarding")
    }

    private var appearance: some View {
        NavigationLink { AppearanceSettingsPage() } label: {
            settingsRow("paintpalette", palette.softRose, "Внешний вид", Text("\(Text(design.title)) · \(Text(theme.title))"))
                .padding(12)
                .modifier(Card())
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("open-appearance")
    }

    /// «Вибрация при действиях»: on by default, per phone.
    private var haptics: some View {
        Toggle(isOn: $hapticsEnabled) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Вибрация при действиях").font(.headline)
                Text("Лёгкий отклик, когда операция сохранена, покупка отмечена, напоминание выполнено или запись удалена.")
                    .font(.subheadline)
                    .foregroundStyle(palette.muted)
            }
        }
        .tint(palette.action)
        .padding(12)
        .modifier(Card())
        .accessibilityIdentifier("haptics-toggle")
    }

    private var incomeBudget: some View {
        Toggle(isOn: Binding(get: { store.includesIncome }, set: store.setIncludesIncome)) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Учитывать доходы").font(.headline)
                Text("Баланс за период — доходы минус расходы. Остаток — бюджет минус расходы.")
                    .font(.subheadline)
                    .foregroundStyle(palette.muted)
            }
        }
        .padding(12)
        .modifier(Card())
        .accessibilityIdentifier("include-income")
    }

    private var accountsSettings: some View {
        VStack(spacing: 0) {
            Toggle("Счета", isOn: Binding(get: { store.usesAccounts }, set: { store.setUsesAccounts($0) }))
                .font(.headline)
                .padding(12)
                .accessibilityIdentifier("use-accounts")
            if store.usesAccounts {
                Divider().padding(.leading, 62)
                NavigationLink { AccountsPage() } label: {
                    settingsRow("wallet.bifold", palette.mint, "Управление счетами", "Остатки и переводы")
                        .padding(12)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("open-accounts")
            }
        }
        .modifier(Card())
    }

    private var currency: some View {
        VStack(alignment: .leading, spacing: 9) {
            heading("Валюта")
            NavigationLink {
                CurrencySettings()
            } label: {
                HStack(spacing: 10) {
                    SymbolTile(symbol: "creditcard", color: palette.mint)
                        .hiddenAtAccessibilitySizes()
                    VStack(alignment: .leading, spacing: 2) {
                        Text(store.currency.rawValue).font(.headline)
                        Text(store.currency.title).font(.caption).foregroundStyle(palette.muted)
                    }
                    Spacer(minLength: 4)
                    Image(systemName: "chevron.right").font(.caption).accessibilityHidden(true)
                }
                .padding(12)
                .modifier(Card())
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("open-currencies")
            Text(store.usesMultipleCurrencies
                 ? "Итоги и бюджет считаются в основной валюте по курсу на дату расхода."
                 : "Новые расходы записываются в основной валюте. Старые расходы учитываются по курсу на дату покупки.")
                .font(.footnote)
                .foregroundStyle(palette.muted)
        }
    }

    /// Copies iCloud kept from simultaneous edits that could not join the journal: damaged or from another family folder.
    private var unmergedConflicts: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 9) {
                Image(systemName: "doc.on.doc").font(.headline).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Не удалось объединить копий: \(synchronization.unmergedConflictCount)")
                        .font(.subheadline.weight(.semibold))
                    Text("iCloud сохранил их при одновременной правке, но они повреждены или из другой семейной папки. Ваш журнал в порядке.")
                        .font(.caption)
                        .foregroundStyle(palette.muted)
                }
            }
            HStack(spacing: 8) {
                Button {
                    Task {
                        if let urls = await synchronization.copyUnmergedConflicts() { exportedCopies = ExportedCopies(urls: urls) }
                    }
                } label: {
                    conflictAction("Сохранить в Файлы", color: palette.action)
                }
                .accessibilityIdentifier("save-conflict-copies")
                Button(role: .destructive) { confirmingDiscard = true } label: {
                    conflictAction("Удалить…", color: .red)
                }
                .accessibilityIdentifier("discard-conflict-copies")
            }
            .buttonStyle(.plain)
            .disabled(synchronization.busy)
        }
        .padding(11)
        .background(palette.warning, in: RoundedRectangle(cornerRadius: 14))
        .confirmationDialog("Удалить копии из iCloud?", isPresented: $confirmingDiscard, titleVisibility: .visible) {
            Button("Удалить копии", role: .destructive) {
                Task { await synchronization.discardUnmergedConflicts() }
            }
            .accessibilityIdentifier("confirm-discard-conflict-copies")
            Button("Отмена", role: .cancel) {}
        } message: {
            Text("Копий: \(synchronization.unmergedConflictCount). Восстановить их будет нельзя. Журнал семьи не изменится.")
        }
    }

    private func conflictAction(_ title: LocalizedStringKey, color: Color) -> some View {
        Text(title)
            .font(.footnote.weight(.semibold))
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .foregroundStyle(color)
            .frame(maxWidth: .infinity, minHeight: 40)
            .background(palette.card, in: RoundedRectangle(cornerRadius: 12))
    }

    private var familySync: some View {
        VStack(alignment: .leading, spacing: 9) {
            heading("iCloud и синхронизация")
            VStack(alignment: .leading, spacing: 12) {
                if let iCloudAvailable {
                    if iCloudAvailable {
                        Label("iCloud Drive подключён", systemImage: "checkmark.circle.fill")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(palette.ink)
                    } else {
                        DisclosureGroup("Проверить настройки iCloud") {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("В настройках \(DeviceName.current) проверьте, выполнен ли вход в Apple Account и включён ли iCloud Drive.")
                                    .font(.subheadline)
                                    .foregroundStyle(palette.muted)
                                Link("Инструкция Apple", destination: URL(string: "https://support.apple.com/guide/iphone/iph17f9f92a6/ios")!)
                                    .font(.subheadline.weight(.semibold))
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.top, 8)
                        }
                        .font(.subheadline.weight(.semibold))
                    }
                } else {
                    ProgressView("Проверяем iCloud Drive…").font(.subheadline)
                }
                Divider()
                if let connection = synchronization.connection {
                    Label(connection.name, systemImage: "folder")
                        .font(.headline)
                        .titleOnlyAtAccessibilitySizes()
                        .accessibilityIdentifier("sync-folder-name")
                    Text("Участники журнала: \(store.members.count)")
                        .font(.caption).foregroundStyle(palette.muted)
                        .accessibilityIdentifier("sync-family-members")
                    if let date = connection.lastSync {
                        Text("Последний обмен: \(date.formatted(date: .abbreviated, time: .shortened))")
                            .font(.caption).foregroundStyle(palette.muted)
                    }
                    if synchronization.unmergedConflictCount > 0 { unmergedConflicts }
                    if connection.journalID != nil {
                        ActionPill(title: "Пригласить в семью", icon: "person.badge.plus") {
                            Task { invitation = await synchronization.invitation() }
                        }
                        .accessibilityIdentifier("invite-family")
                        .disabled(synchronization.busy)
                        Text("В меню Apple выберите совместную работу и разрешите изменения.")
                            .font(.caption).foregroundStyle(palette.muted)
                    }
                    Text("Обмен идёт при открытии, после правок и каждые 30 секунд, пока приложение активно.")
                        .font(.caption).foregroundStyle(palette.muted)
                    Button("Синхронизировать сейчас") {
                        Task { await synchronization.synchronize(store) }
                    }
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("sync-now")
                    .disabled(synchronization.busy)
                    Button("Отключить папку") { synchronization.disconnect() }
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("disconnect-sync")
                    .disabled(synchronization.busy)
                } else {
                    familyFolderSetup
                }
                if synchronization.busy {
                    ProgressView("Обмен с папкой…").font(.caption)
                }
                if let problem = pickerFailed ? LocalizedStringKey("Не удалось подключить папку. Выберите её ещё раз.") : synchronization.problem {
                    Text(problem)
                        .font(.footnote)
                        .foregroundStyle(palette.muted)
                        .accessibilityIdentifier("sync-error")
                }
            }
            .padding(14)
            .modifier(Card())
        }
    }

    private var familyFolderSetup: some View {
        let layout = dynamicTypeSize.stack(spacing: 8)
        return Group {
            layout {
                familyFolderButton("Создать семейную папку", create: true)
                    .accessibilityIdentifier("create-family-folder")
                familyFolderButton("Присоединиться к семье", create: false)
                    .accessibilityIdentifier("join-family-folder")
            }
            .fixedSize(horizontal: false, vertical: true)
            .disabled(synchronization.busy)

            Text("Семейный журнал хранится в общей папке iCloud Drive.")
                .font(.subheadline)
                .foregroundStyle(palette.muted)

            DisclosureGroup("Как это работает") {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Для создания папки откройте iCloud Drive в окне «Файлы» и выберите, где её разместить. Затем пригласите семью с правом редактирования.")
                    Text("Если вас пригласили, примите приглашение Apple. Затем нажмите «Присоединиться к семье» и выберите общую папку в iCloud Drive.")
                }
                .font(.subheadline)
                .foregroundStyle(palette.muted)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 8)
            }
            .font(.subheadline.weight(.semibold))
        }
    }

    private func familyFolderButton(_ title: LocalizedStringKey, create: Bool) -> some View {
        Button { selectFolder(create: create) } label: {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity, minHeight: 48, maxHeight: .infinity)
                .foregroundStyle(palette.onAction)
                .background(palette.action, in: RoundedRectangle(cornerRadius: design == .calmBank ? 12 : 16))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var reminders: some View {
        VStack(alignment: .leading, spacing: 9) {
            heading("Уведомления")
            VStack(alignment: .leading, spacing: 8) {
                switch notificationStatus {
                case .authorized, .provisional, .ephemeral:
                    Label("Уведомления разрешены", systemImage: "bell.badge").font(.subheadline.weight(.semibold))
                case .denied:
                    Button("Открыть настройки уведомлений") {
                        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                    }
                    .frame(minHeight: 44)
                case .notDetermined, .none:
                    Button("Разрешить уведомления") {
                        Task {
                            let center = UNUserNotificationCenter.current()
                            _ = try? await center.requestAuthorization(options: [.alert, .sound])
                            notificationStatus = await center.notificationSettings().authorizationStatus
                            await store.reconcileReminders()
                        }
                    }
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("enable-reminder-notifications")
                @unknown default:
                    EmptyView()
                }
                Text("Напоминания с выбранным временем уведомления приходят на этот \(DeviceName.current).")
                    .font(.caption).foregroundStyle(palette.muted)
                Divider().padding(.vertical, 4)
                Toggle("Отмечать выполнение", isOn: $tracksReminders)
                    .tint(palette.action)
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("reminder-track-done")
                Group {
                    if tracksReminders {
                        Text("Прошедшее напоминание без отметки «Выполнено» остаётся в «Просрочено» и первым на «Сегодня», пока его не отметят.")
                    } else {
                        Text("Напоминания просто проходят и остаются в «Напоминаниях» среди прошедших.")
                    }
                }
                .font(.caption).foregroundStyle(palette.muted)
                Divider().padding(.vertical, 4)
                Toggle("Повторять, пока не выполнено", isOn: $repeatsReminders)
                    .tint(palette.action)
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("reminder-repeat")
                if repeatsReminders {
                    let picker = Picker("Интервал", selection: $repeatMinutes) {
                        ForEach(ReminderRepeat.choices, id: \.self) { Text("\($0) мин").tag($0) }
                    }
                    .accessibilityIdentifier("reminder-repeat-interval")
                    if dynamicTypeSize.isAccessibilitySize {
                        picker.pickerStyle(.menu)
                    } else {
                        picker.pickerStyle(.segmented)
                    }
                }
                Group {
                    if repeatsReminders {
                        Text("Уведомление повторяется, пока напоминание не отмечено: не больше \(ReminderRepeat.limit) раз и не позже конца дня. «Выполнено» на любом телефоне семьи снимает повторы.")
                    } else {
                        Text("Одно уведомление на напоминание.")
                    }
                }
                .font(.caption).foregroundStyle(palette.muted)
                Divider().padding(.vertical, 4)
                Toggle("Повторяющиеся напоминания", isOn: $recurrenceEnabled)
                    .tint(palette.action)
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("event-recurrence-setting")
                Group {
                    if recurrenceEnabled {
                        Text("В форме напоминания есть «Повторять»: каждый день, неделю, месяц или год.")
                    } else {
                        Text("В форме нет «Повторять». Уже созданные повторы продолжают работать.")
                    }
                }
                .font(.caption).foregroundStyle(palette.muted)
                Divider().padding(.vertical, 4)
                DatePicker("Напоминать о «весь день» в", selection: Binding(
                    get: {
                        Calendar.current.date(bySettingHour: allDayMinutes / 60, minute: allDayMinutes % 60, second: 0, of: .now) ?? .now
                    },
                    set: {
                        let parts = Calendar.current.dateComponents([.hour, .minute], from: $0)
                        allDayMinutes = (parts.hour ?? 9) * 60 + (parts.minute ?? 0)
                    }
                ), displayedComponents: .hourAndMinute)
                .frame(minHeight: 44)
                .accessibilityIdentifier("all-day-reminder-time")
            }
            .onChange(of: allDayMinutes) { Task { await store.reconcileReminders() } }
            .onChange(of: repeatsReminders) { Task { await store.reconcileReminders() } }
            .onChange(of: repeatMinutes) { Task { await store.reconcileReminders() } }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .modifier(Card())
        }
    }

    /// «Вход по Face ID»: off by default; turning it on or off asks Face ID, Touch ID or the passcode first.
    /// «Скрывать суммы»: off by default and independent of the lock; see `AmountPrivacy`.
    private var security: some View {
        VStack(alignment: .leading, spacing: 9) {
            heading("Защита")
            VStack(spacing: 0) {
                Toggle(isOn: $lockSwitch) {
                    HStack(spacing: 10) {
                        SymbolTile(symbol: authentication.symbol, color: palette.mint)
                            .hiddenAtAccessibilitySizes()
                        VStack(alignment: .leading, spacing: 2) {
                            Text(authentication.toggleTitle).font(.headline)
                            Text(authentication == .unavailable
                                 ? LocalizedStringKey("Сначала задайте код-пароль в настройках \(DeviceName.current)")
                                 : LocalizedStringKey("При запуске и при возврате в «Рядом»"))
                                .font(.caption)
                                .foregroundStyle(palette.muted)
                        }
                    }
                }
                .tint(palette.action)
                .disabled(authentication == .unavailable && !appLockEnabled)
                .padding(12)
                .accessibilityIdentifier("app-lock-toggle")
                .onAppear { lockSwitch = appLockEnabled }
                .onChange(of: lockSwitch) { _, on in
                    guard on != appLockEnabled else { return }
                    Task {
                        // A failed or cancelled check leaves the option as it was.
                        if await !AppLock.shared.setEnabled(on) { lockSwitch = appLockEnabled }
                    }
                }
                if appLockEnabled {
                    Divider().padding(.leading, 62)
                    let row = dynamicTypeSize.stack(spacing: 0)
                    row {
                        Text("Спрашивать снова").font(.subheadline)
                        Spacer(minLength: 8)
                        Picker("Спрашивать снова", selection: $appLockDelay) {
                            ForEach(AppLockDelay.allCases) { delay in Text(delay.title).tag(delay) }
                        }
                        .pickerStyle(.menu)
                        .tint(palette.action)
                        .accessibilityIdentifier("app-lock-delay")
                    }
                    // The tiles are hidden at accessibility sizes, so the row starts at the edge.
                    .padding(.leading, dynamicTypeSize.isAccessibilitySize ? 12 : 62)
                    .padding(.trailing, 12)
                    .frame(minHeight: 48)
                }
                Divider().padding(.leading, 62)
                Toggle(isOn: $hideAmounts) {
                    HStack(spacing: 10) {
                        SymbolTile(symbol: "eye.slash", color: palette.peach)
                            .hiddenAtAccessibilitySizes()
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Скрывать суммы").font(.headline)
                            Text("В виджетах, на экране блокировки и в уведомлениях вместо суммы — •••. В приложении всё видно.")
                                .font(.caption)
                                .foregroundStyle(palette.muted)
                        }
                    }
                }
                .tint(palette.action)
                .padding(12)
                .accessibilityIdentifier("hide-amounts-toggle")
                .onChange(of: hideAmounts) {
                    // What is already outside the app is shown again with or without amounts.
                    WidgetCenter.shared.reloadAllTimelines()
                    Task {
                        await ShoppingLiveActivity.refresh(using: store)
                        await store.reconcileReminders()
                    }
                }
            }
            .modifier(Card())
        }
    }

    private func heading(_ title: LocalizedStringKey) -> some View {
        Text(title).font(.headline).accessibilityAddTraits(.isHeader).headingTypeSize()
    }

    private func selectFolder(create: Bool) {
        creatingFolder = create
        pickerFailed = false
        choosingFolder = true
    }

    private func connect(_ result: Result<URL, Error>) {
        guard let url = try? result.get() else {
            pickerFailed = true
            return
        }
        let create = creatingFolder
        Task { await synchronization.connect(to: url, create: create, store: store) }
    }
}

private struct FamilyNameSettings: View {
    @Environment(FamilyStore.self) private var store
    @Environment(\.appPalette) private var palette
    @State private var name = ""
    @FocusState private var nameFocused: Bool

    var body: some View {
        Form {
            Section {
                ForEach(store.selectableMembers) { member in
                    choice(store.memberLabel(member.id) ?? member.name, selected: store.myMember?.id == member.id) {
                        store.selectMyMember(member)
                    }
                    .accessibilityIdentifier("my-member-\(member.id)")
                }
                choice(String(localized: "Без подписи"), selected: store.myMember == nil) {
                    store.selectMyMember(nil)
                }
                .accessibilityIdentifier("my-name-clear")
            } header: {
                Text("Участники семьи")
            } footer: {
                Text("Новые записи на этом \(DeviceName.current) будут подписаны выбранным именем.")
            }

            Section("Добавить своё имя") {
                TextField("Имя участника", text: $name)
                    .textContentType(.givenName)
                    .textInputAutocapitalization(.words)
                    .submitLabel(.done)
                    .focused($nameFocused)
                    .accessibilityIdentifier("my-name-input")
                    .onSubmit(saveName)
                Button("Сохранить имя", action: saveName)
                    .disabled(name.cleaned.isEmpty)
                    .accessibilityIdentifier("my-name-save")
            }
        }
        .scrollContentBackground(.hidden)
        .background(palette.paper.ignoresSafeArea())
        .navigationTitle("Моё имя")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func choice(_ name: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(name).foregroundStyle(palette.ink)
                Spacer()
                if selected { Image(systemName: "checkmark").accessibilityHidden(true) }
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func saveName() {
        guard !name.cleaned.isEmpty else { return }
        store.setMyName(name)
        name = ""
        nameFocused = false
    }
}

private struct CurrencySettings: View {
    @Environment(FamilyStore.self) private var store
    @Environment(\.appPalette) private var palette
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        List {
            Section {
                Toggle("Несколько валют", isOn: Binding(
                    get: { store.usesMultipleCurrencies },
                    set: { store.setMultipleCurrencies($0) }
                ))
                .listRowBackground(palette.card)
                .accessibilityIdentifier("multiple-currencies")
            } footer: {
                if store.usesMultipleCurrencies {
                    VStack(alignment: .leading, spacing: 5) {
                        Text("Курсы загружаются автоматически на дату расхода.")
                        Link("Официальные курсы Нацбанка Беларуси", destination: URL(string: "https://www.nbrb.by/statistics/rates/ratesdaily")!)
                        Link("Курсы Frankfurter", destination: URL(string: "https://frankfurter.dev/")!)
                    }
                    .textCase(nil)
                }
            }
            Section("Основная валюта") {
                ForEach(Currency.allCases) { currency in
                    Button {
                        store.setCurrency(currency)
                        dismiss()
                    } label: {
                        let name = dynamicTypeSize.stack(spacing: dynamicTypeSize.isAccessibilitySize ? 2 : 10)
                        HStack(spacing: 10) {
                            name {
                                Text(currency.rawValue).font(.subheadline.monospaced().weight(.semibold))
                                    .frame(minWidth: 45, alignment: .leading)
                                Text(currency.title)
                            }
                            Spacer()
                            if currency == store.currency {
                                Image(systemName: "checkmark").foregroundStyle(palette.action).accessibilityHidden(true)
                            }
                        }
                        .foregroundStyle(palette.ink)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .listRowBackground(palette.card)
                    .accessibilityAddTraits(currency == store.currency ? .isSelected : [])
                    .accessibilityIdentifier("currency-\(currency.rawValue)")
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(palette.paper.ignoresSafeArea())
        .navigationTitle("Валюта")
        .navigationBarTitleDisplayMode(.inline)
    }
}
