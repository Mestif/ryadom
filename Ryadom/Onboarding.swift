import SwiftUI
import UniformTypeIdentifiers

// MARK: When it is shown

/// п.19: a short walk-through on the first launch of a phone without a journal. Every step can be skipped,
/// and everything it sets lives in «Настройки» too, where «Пройти знакомство заново» opens it again.
@MainActor @Observable
final class Onboarding {
    static let completedKey = "ryadom.onboardingCompleted"

    /// UI tests start on «Сегодня» as before; `-ryadom-ui-onboarding` checks the first launch with settings of its own.
    static let shared: Onboarding = {
        let arguments = ProcessInfo.processInfo.arguments
        let connected = FamilySyncCoordinator.shared.connection != nil
        guard arguments.contains("-ryadom-ui-testing") else {
            return Onboarding(defaults: .standard, store: .shared, connected: connected)
        }
        guard arguments.contains("-ryadom-ui-onboarding"),
              let defaults = UserDefaults(suiteName: "ryadom-ui-\(UUID().uuidString)") else { return Onboarding() }
        return Onboarding(defaults: defaults, store: .shared, connected: connected)
    }()

    private let defaults: UserDefaults?
    /// Decided once at launch, so the answers given on the way do not end it.
    private(set) var shown: Bool

    private init() {
        defaults = nil
        shown = false
    }

    init(defaults: UserDefaults, store: FamilyStore, connected: Bool) {
        self.defaults = defaults
        let completed = defaults.bool(forKey: Self.completedKey)
        shown = !completed && !store.journalNeedsRecovery && store.data.isEmptyApartFromCategoryPreferences && !connected
        // A phone that already has a journal or a family folder is past its first launch for good,
        // even if the journal is emptied later. A journal waiting for recovery decides nothing.
        if !completed, !shown, !store.journalNeedsRecovery { defaults.set(true, forKey: Self.completedKey) }
    }

    func finish() {
        defaults?.set(true, forKey: Self.completedKey)
        shown = false
    }
}

// MARK: The walk-through

struct OnboardingFlow: View {
    enum Step: Int, CaseIterable, Hashable, Identifiable {
        case name, family, currency, categories, budget, applePay
        var id: Int { rawValue }
        var number: Int { rawValue + 1 }
    }

    @Environment(FamilyStore.self) private var store
    /// From «Настройки»: the current values are filled in and «Закрыть» leaves at any step.
    var replay = false
    let finish: () -> Void
    @State private var path: [Step] = []
    @State private var chosenName: String?
    @State private var joinedFamily = false

    var body: some View {
        NavigationStack(path: $path) {
            page(.name)
                .navigationDestination(for: Step.self) { page($0) }
        }
        // A family journal that arrives meanwhile may already know this name; then it is the same person.
        .onChange(of: store.members.map(\.name)) { adoptChosenName() }
    }

    private func page(_ step: Step) -> some View {
        Group {
            switch step {
            case .name:
                NameStep { name in
                    if let name {
                        chosenName = name
                        store.setMyName(name)
                    }
                    advance(from: .name)
                }
            case .family: FamilyStep(joined: $joinedFamily) { advance(from: .family) }
            case .currency: CurrencyStep { advance(from: .currency) }
            case .categories: ExpenseCategoriesStep { advance(from: .categories) }
            case .budget: BudgetStep { advance(from: .budget) }
            case .applePay: ApplePayStep(replay: replay, done: complete)
            }
        }
        .toolbar {
            if replay {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Закрыть", action: finish).accessibilityIdentifier("close-onboarding")
                }
            }
        }
    }

    private func advance(from step: Step) {
        // Joining brings the family's currency, category choices and budget.
        let next: Step = step == .family && joinedFamily ? .applePay : Step(rawValue: step.rawValue + 1) ?? .applePay
        path.append(next)
    }

    private func complete() {
        adoptChosenName()
        finish()
    }

    private func adoptChosenName() {
        if let chosenName { store.setMyName(chosenName) }
    }
}

// MARK: Steps

private struct NameStep: View {
    @Environment(FamilyStore.self) private var store
    @Environment(\.appPalette) private var palette
    let next: (String?) -> Void
    @State private var name = ""
    @State private var filled = false
    @FocusState private var focused: Bool

    var body: some View {
        OnboardingPage(step: .name, title: "Добро пожаловать", showsMark: true,
                       message: Text("«Рядом» — расходы, напоминания и списки семьи в одном месте. Несколько коротких шагов: любой можно пропустить, а потом всё поменять в «Настройках».")) {
            VStack(alignment: .leading, spacing: 10) {
                Text("Как вас зовут?").font(.headline)
                TextField("Имя", text: $name)
                    .textContentType(.givenName)
                    .textInputAutocapitalization(.words)
                    .submitLabel(.next)
                    .focused($focused)
                    .onSubmit(save)
                    .padding(12)
                    .frame(minHeight: 44)
                    .background(palette.paper, in: RoundedRectangle(cornerRadius: 12))
                    .accessibilityIdentifier("onboarding-name")
                Text("Имя появится под вашими записями, чтобы семья видела, кто что добавил.")
                    .font(.footnote)
                    .foregroundStyle(palette.muted)
            }
            .padding(14)
            .modifier(Card())
        } actions: {
            OnboardingNext(disabled: name.cleaned.isEmpty, action: save)
            OnboardingSkip {
                focused = false
                next(nil)
            }
        }
        .task {
            guard !filled else { return }
            filled = true
            if let member = store.myMember { name = member.name }
        }
    }

    private func save() {
        guard !name.cleaned.isEmpty else { return }
        focused = false
        next(name.cleaned)
    }
}

private struct FamilyStep: View {
    @Environment(FamilySyncCoordinator.self) private var synchronization
    @Environment(FamilyStore.self) private var store
    @Environment(\.appPalette) private var palette
    @Environment(\.scenePhase) private var scenePhase
    @Binding var joined: Bool
    let next: () -> Void
    @State private var choosingFolder = false
    @State private var creating = false
    @State private var pickerFailed = false
    @State private var iCloudAvailable: Bool?

    var body: some View {
        OnboardingPage(step: .family, title: "Семья",
                       message: Text("Чтобы вести журнал вместе, «Рядом» хранит его в общей папке iCloud Drive. Папку видят только те, кого вы пригласите.")) {
            if let connection = synchronization.connection {
                VStack(alignment: .leading, spacing: 8) {
                    Label {
                        Text("Папка «\(connection.name)» подключена")
                    } icon: {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(palette.action)
                    }
                    .font(.headline)
                    Text(joined ? "Валюта и бюджет общие для семьи и придут из её журнала."
                                : "Пригласить остальных можно в «Настройках» кнопкой «Пригласить в семью».")
                        .font(.subheadline)
                        .foregroundStyle(palette.muted)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
                .modifier(Card())
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("onboarding-family-connected")
            } else {
                option("folder.badge.plus", "Создать папку семьи",
                       "Если вы начинаете первым. Остальных пригласите потом.", id: "onboarding-create-family") {
                    choose(create: true)
                }
                option("person.2", "Присоединиться к семье",
                       "Если вас пригласили: выберите общую папку семьи.", id: "onboarding-join-family") {
                    choose(create: false)
                }
                if iCloudAvailable == false {
                    Text("iCloud Drive сейчас недоступен. Проверьте вход в Apple Account и iCloud Drive в настройках \(DeviceName.current) или пропустите шаг: семью можно подключить позже в «Настройках».")
                        .font(.footnote)
                        .foregroundStyle(palette.muted)
                        .accessibilityIdentifier("onboarding-icloud-hint")
                }
            }
            if synchronization.busy {
                ProgressView("Обмен с папкой…").font(.footnote)
            }
            if let problem = pickerFailed ? LocalizedStringKey("Не удалось подключить папку. Выберите её ещё раз.") : synchronization.problem {
                Text(problem)
                    .font(.footnote)
                    .foregroundStyle(palette.muted)
                    .accessibilityIdentifier("onboarding-family-problem")
            }
        } actions: {
            if synchronization.connection != nil {
                OnboardingNext(action: next)
            } else {
                OnboardingSkip(action: next)
            }
        }
        .fileImporter(isPresented: $choosingFolder, allowedContentTypes: [.folder], onCompletion: connect)
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            let available = await synchronization.iCloudDriveAvailable()
            if !Task.isCancelled { iCloudAvailable = available }
        }
    }

    private func option(_ symbol: String, _ title: LocalizedStringKey, _ detail: LocalizedStringKey, id: String,
                        action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                SymbolTile(symbol: symbol, color: palette.mint)
                    .hiddenAtAccessibilitySizes()
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.headline).headingTypeSize()
                    Text(detail).font(.subheadline).foregroundStyle(palette.muted)
                }
                Spacer(minLength: 4)
                // The whole card is the button; at accessibility sizes the title gets the arrow's room.
                Image(systemName: "chevron.right").font(.caption).accessibilityHidden(true).hiddenAtAccessibilitySizes()
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .modifier(Card())
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(synchronization.busy)
        .accessibilityIdentifier(id)
    }

    private func choose(create: Bool) {
        creating = create
        pickerFailed = false
        choosingFolder = true
    }

    private func connect(_ result: Result<URL, Error>) {
        guard let url = try? result.get() else {
            pickerFailed = true
            return
        }
        let create = creating
        Task {
            await synchronization.connect(to: url, create: create, store: store)
            if synchronization.connection != nil { joined = !create }
        }
    }
}

private struct CurrencyStep: View {
    @Environment(FamilyStore.self) private var store
    @Environment(\.appPalette) private var palette
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let next: () -> Void
    @State private var chosen: Currency?

    private var selection: Currency { chosen ?? store.currency }

    var body: some View {
        OnboardingPage(step: .currency, title: "Основная валюта",
                       message: Text("В ней считаются итоги и бюджет. Если семья платит в разных валютах, это можно включить потом в «Настройках».")) {
            VStack(spacing: 0) {
                ForEach(Currency.allCases) { currency in
                    if currency != Currency.allCases.first {
                        Divider().padding(.leading, 14)
                    }
                    row(currency)
                }
            }
            .modifier(Card())
        } actions: {
            OnboardingNext {
                store.setCurrency(selection)
                next()
            }
            OnboardingSkip(action: next)
        }
    }

    private func row(_ currency: Currency) -> some View {
        Button { chosen = currency } label: {
            let name = dynamicTypeSize.stack(spacing: dynamicTypeSize.isAccessibilitySize ? 2 : 10)
            HStack(spacing: 10) {
                name {
                    Text(currency.rawValue).font(.subheadline.monospaced().weight(.semibold))
                        .frame(minWidth: 45, alignment: .leading)
                    Text(currency.title)
                }
                Spacer(minLength: 4)
                if currency == selection {
                    Image(systemName: "checkmark").foregroundStyle(palette.action).accessibilityHidden(true)
                }
            }
            .foregroundStyle(palette.ink)
            .padding(.horizontal, 14)
            .frame(minHeight: 48)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(currency == selection ? .isSelected : [])
        .accessibilityIdentifier("onboarding-currency-\(currency.rawValue)")
    }
}

private struct ExpenseCategoriesStep: View {
    @Environment(FamilyStore.self) private var store
    @Environment(\.appPalette) private var palette
    let next: () -> Void
    @State private var choices: [String: Bool] = [:]

    var body: some View {
        OnboardingPage(step: .categories, title: "Что вы учитываете?",
                       message: Text("Оставьте нужные категории. Остальные можно вернуть в настройках.")) {
            VStack(spacing: 0) {
                ForEach(store.categories.filter(\.isBuiltIn)) { category in
                    Toggle(isOn: choice(for: category.id)) {
                        HStack(spacing: 10) {
                            SymbolTile(symbol: category.displayIcon, color: category.style.tint(in: palette), size: 31)
                                .hiddenAtAccessibilitySizes()
                            Text(category.title)
                        }
                    }
                    .frame(minHeight: 44)
                    .padding(.horizontal, 12)
                    .accessibilityIdentifier("onboarding-category-\(category.id)")
                }
            }
            .padding(.vertical, 6)
            .modifier(Card())
        } actions: {
            OnboardingNext {
                store.setExpenseCategoryVisibility(choices)
                next()
            }
            OnboardingSkip(action: next)
        }
    }

    private func choice(for id: String) -> Binding<Bool> {
        Binding(get: { choices[id] ?? !store.isExpenseCategoryHidden(id) }, set: { choices[id] = $0 })
    }
}

private struct BudgetStep: View {
    @Environment(FamilyStore.self) private var store
    @Environment(\.appPalette) private var palette
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.colorScheme) private var colorScheme
    let next: () -> Void
    @State private var amount = ""
    @State private var filled = false
    @FocusState private var focused: Bool
    private let month = Date.now

    var body: some View {
        let cents = parseMoney(amount)
        OnboardingPage(step: .budget, title: "Бюджет месяца",
                       message: Text("Сколько семья планирует потратить за \(month.formatted(.dateTime.month(.wide).locale(appLocale))). «Рядом» покажет, сколько осталось до конца месяца.")) {
            VStack(alignment: .leading, spacing: 10) {
                Text(month.formatted(.dateTime.month(.wide).year().locale(appLocale)).capitalizedFirstLetter)
                    .font(.headline)
                let field = dynamicTypeSize.stack(spacing: 6)
                field {
                    TextField(money(0, grouped: false), text: $amount)
                        .keyboardType(.decimalPad)
                        .focused($focused)
                        .accessibilityLabel("Сумма бюджета")
                        .accessibilityIdentifier("onboarding-budget")
                    Text(store.currency.rawValue).foregroundStyle(palette.muted)
                }
                .padding(12)
                .frame(minHeight: 44)
                .background(palette.paper, in: RoundedRectangle(cornerRadius: 12))
                if !amount.cleaned.isEmpty && cents == nil {
                    Text("Проверьте сумму")
                        .font(.footnote)
                        .foregroundStyle(palette.overLimit(colorScheme))
                }
                Text("Бюджет задаётся на каждый месяц, поменять его можно на карточке финансов.")
                    .font(.footnote)
                    .foregroundStyle(palette.muted)
            }
            .padding(14)
            .modifier(Card())
        } actions: {
            OnboardingNext(disabled: cents == nil) {
                if let cents, store.budget(for: month) != cents { store.setBudget(cents, for: month) }
                focused = false
                next()
            }
            OnboardingSkip {
                focused = false
                next()
            }
        }
        .task {
            guard !filled else { return }
            filled = true
            if let budget = store.budget(for: month) { amount = money(budget, grouped: false) }
        }
    }
}

private struct ApplePayStep: View {
    @Environment(\.appPalette) private var palette
    @AppStorage(FamilyStore.lastWalletPaymentKey) private var lastPayment: Double = 0
    let replay: Bool
    let done: () -> Void

    var body: some View {
        OnboardingPage(step: .applePay, title: "Apple Pay",
                       message: Text("Покупки картой из Wallet могут сами попадать во «Входящие»: вы только подтверждаете сумму и категорию. Это настраивается один раз в приложении «Команды».")) {
            NavigationLink { ApplePaySetupPage() } label: {
                HStack(spacing: 12) {
                    SymbolTile(symbol: "creditcard.and.123", color: palette.softBlue)
                        .hiddenAtAccessibilitySizes()
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Как подключить").font(.headline).headingTypeSize()
                        Text(lastPayment > 0 ? "Подключено" : "Пошаговая настройка через «Команды»")
                            .font(.subheadline)
                            .foregroundStyle(palette.muted)
                    }
                    Spacer(minLength: 4)
                    Image(systemName: "chevron.right").font(.caption).accessibilityHidden(true).hiddenAtAccessibilitySizes()
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .modifier(Card())
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("onboarding-apple-pay-setup")
            Text("Можно и позже: «Настройки» → «Apple Pay».")
                .font(.footnote)
                .foregroundStyle(palette.muted)
        } actions: {
            ActionPill(title: replay ? "Готово" : "Начать", wide: true, action: done)
                .accessibilityIdentifier("onboarding-finish")
        }
    }
}

// MARK: Page and buttons

private struct OnboardingPage<Content: View, Actions: View>: View {
    @Environment(\.appPalette) private var palette
    @Environment(\.appDesign) private var design
    let step: OnboardingFlow.Step
    let title: LocalizedStringKey
    var showsMark = false
    let message: Text
    @ViewBuilder var content: Content
    @ViewBuilder var actions: Actions

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                progress
                VStack(alignment: .leading, spacing: 10) {
                    if showsMark { AppMark(size: 56).accessibilityHidden(true) }
                    Text(title)
                        .font(.title.weight(design.headingWeight))
                        .accessibilityAddTraits(.isHeader)
                        .headingTypeSize()
                        .accessibilityIdentifier("onboarding-title")
                    message
                        .font(.body)
                        .foregroundStyle(palette.muted)
                }
                content
            }
            .frame(maxWidth: 560, alignment: .leading)
            .padding(.horizontal, 22)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 2) { actions }
                .frame(maxWidth: 560)
                .padding(.horizontal, 22)
                .padding(.top, 10)
                .padding(.bottom, 4)
                .frame(maxWidth: .infinity)
                .background(palette.paper)
        }
        .background(palette.paper.ignoresSafeArea())
        .foregroundStyle(palette.ink)
        .navigationBarTitleDisplayMode(.inline)
    }

    private var progress: some View {
        let count = OnboardingFlow.Step.allCases.count
        return HStack(spacing: 10) {
            HStack(spacing: 5) {
                ForEach(OnboardingFlow.Step.allCases) { other in
                    Capsule()
                        .fill(other.rawValue <= step.rawValue ? palette.action : palette.line)
                        .frame(height: 4)
                }
            }
            Text("\(step.number) из \(count)")
                .font(.footnote.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(palette.muted)
                .fixedSize()
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Шаг \(step.number) из \(count)"))
        .accessibilityIdentifier("onboarding-progress")
    }
}

private struct OnboardingNext: View {
    var disabled = false
    let action: () -> Void

    var body: some View {
        ActionPill(title: "Далее", wide: true, action: action)
            .disabled(disabled)
            .accessibilityIdentifier("onboarding-next")
    }
}

private struct OnboardingSkip: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text("Пропустить")
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .dynamicTypeSize(...DynamicTypeSize.accessibility3)
        .accessibilityIdentifier("onboarding-skip")
    }
}
