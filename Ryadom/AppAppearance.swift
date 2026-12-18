import SwiftUI
import UIKit

enum FinanceCardStyle: String, CaseIterable, Identifiable {
    case classic, minimal, stitch

    static let storageKey = "ryadom.financeCardStyle"

    var id: String { rawValue }
    var title: LocalizedStringKey {
        switch self {
        case .classic: "Классика"
        case .minimal: "Лаконичная"
        case .stitch: "Стежок"
        }
    }
}

/// The look of cards, numbers and headings. Colours still come from the theme.
enum AppDesign: String, CaseIterable, Identifiable {
    case confident, calmBank

    static let storageKey = "ryadom.design"

    /// «Светлая карточка» and «Простой» were removed on 4 December 2026; a phone that used one moves to «Спокойный».
    static func migrateRemovedDesigns(in defaults: UserDefaults = .standard) {
        guard let saved = defaults.string(forKey: storageKey), AppDesign(rawValue: saved) == nil else { return }
        defaults.set(AppDesign.calmBank.rawValue, forKey: storageKey)
    }

    var id: String { rawValue }
    var title: LocalizedStringKey {
        switch self {
        case .confident: "Уверенный"
        case .calmBank: "Спокойный"
        }
    }

    /// Weight of page and section headings.
    var headingWeight: Font.Weight {
        switch self {
        case .confident: .heavy
        case .calmBank: .semibold
        }
    }

    /// Weight of section headings such as «История».
    var sectionWeight: Font.Weight { headingWeight }

    /// Large navigation titles; `nil` leaves the system default.
    var largeTitleWeight: UIFont.Weight? {
        switch self {
        case .confident: .heavy
        case .calmBank: .semibold
        }
    }

    /// Sets the heading weight for new navigation bars and for the ones already on screen.
    @MainActor func applyNavigationTitles() {
        let attributes: [NSAttributedString.Key: Any]? = largeTitleWeight.map {
            [.font: UIFontMetrics(forTextStyle: .largeTitle).scaledFont(for: .systemFont(ofSize: 34, weight: $0))]
        }
        UINavigationBar.appearance().largeTitleTextAttributes = attributes
        for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
            for window in scene.windows { Self.restyle(window, attributes ?? [:]) }
        }
    }

    /// A visible bar ignores the appearance proxy, so its own appearances are replaced.
    @MainActor private static func restyle(_ view: UIView, _ attributes: [NSAttributedString.Key: Any]) {
        if let bar = view as? UINavigationBar {
            let standard = bar.standardAppearance.copy()
            standard.largeTitleTextAttributes = attributes
            bar.standardAppearance = standard
            if let edge = bar.scrollEdgeAppearance?.copy() {
                edge.largeTitleTextAttributes = attributes
                bar.scrollEdgeAppearance = edge
            }
        }
        view.subviews.forEach { restyle($0, attributes) }
    }

    @MainActor static var saved: AppDesign {
        UserDefaults.standard.string(forKey: storageKey).flatMap(AppDesign.init(rawValue:)) ?? .confident
    }
}

/// What the finance card shows between the period controls and the «Расход» button.
enum FinanceCardLayout: String, CaseIterable, Identifiable {
    case summary, donut, ranking, daily

    static let storageKey = "ryadom.financeCardLayout"

    var id: String { rawValue }
    var title: LocalizedStringKey {
        switch self {
        case .summary: "Базовая"
        case .donut: "Диаграмма"
        case .ranking: "Категории"
        case .daily: "По дням"
        }
    }
}

/// The big number on the finance card, chosen on each phone. The other numbers stay on the card, smaller.
enum FinanceCardHeadline: String, CaseIterable, Identifiable {
    case automatic, remaining, spent, balance, income

    static let storageKey = "ryadom.financeCardHeadline"

    /// What the card actually puts up front.
    enum Shown: Equatable {
        case remaining(budget: Int64), spent, balance, income

        var isRemaining: Bool {
            if case .remaining = self { true } else { false }
        }

        /// The smaller line the headline replaces.
        var line: FinanceCardSetup.Line {
            switch self {
            case .remaining: .remaining
            case .spent: .spent
            case .balance: .balance
            case .income: .income
            }
        }
    }

    var id: String { rawValue }
    var title: LocalizedStringKey {
        switch self {
        case .automatic: "Авто"
        case .remaining: "Осталось"
        case .spent: "Потрачено"
        case .balance: "Баланс"
        case .income: "Доходы"
        }
    }

    var detail: LocalizedStringKey {
        switch self {
        case .automatic: "«Осталось», если задан бюджет, иначе «Баланс» или «Потрачено»"
        case .remaining: "Бюджет минус расходы; без бюджета — как «Авто»"
        case .spent: "Расходы за период"
        case .balance: "Доходы минус расходы"
        case .income: "Доходы за период"
        }
    }

    /// The choices settings offer: «Баланс» and «Доходы» need «Учитывать доходы».
    static func choices(includesIncome: Bool) -> [Self] {
        includesIncome ? allCases : allCases.filter { !$0.needsIncome }
    }

    private var needsIncome: Bool { self == .balance || self == .income }

    /// The choice settings mark: a saved «Баланс» or «Доходы» acts as «Авто» while income is off.
    func effective(includesIncome: Bool) -> Self {
        needsIncome && !includesIncome ? .automatic : self
    }

    /// `budget` is the period's budget (months only). «Авто» keeps the card as it was: «Осталось» on the basic
    /// card with a budget and «Потрачено» on the charts, otherwise «Баланс» with income and «Потрачено» without.
    func shown(budget: Int64?, includesIncome: Bool, layout: FinanceCardLayout = .summary) -> Shown {
        switch effective(includesIncome: includesIncome) {
        case .spent: return .spent
        case .balance: return .balance
        case .income: return .income
        case .remaining:
            if let budget { return .remaining(budget: budget) }
        case .automatic:
            if let budget { return layout == .summary ? .remaining(budget: budget) : .spent }
        }
        return includesIncome ? .balance : .spent
    }
}

/// The smaller lines and buttons of the finance card, set on each phone for «Сегодня» and «Финансы» alike.
/// A line that is on but has nothing to show (no budget, income not counted) stays out.
struct FinanceCardSetup: Equatable, RawRepresentable {
    enum Line: String, Codable, CaseIterable, Identifiable {
        case progress, remaining, spent, budget, income, balance, overLimit

        var id: String { rawValue }
        var title: LocalizedStringKey {
            switch self {
            case .progress: "Полоса прогресса"
            case .remaining: "Осталось"
            case .spent: "Потрачено"
            case .budget: "Бюджет"
            case .income: "Доходы"
            case .balance: "Баланс"
            case .overLimit: "Категорий сверх лимита"
            }
        }

        /// Lines drawn as a small label and an amount; two of them share a row.
        var isAmount: Bool { self != .progress && self != .overLimit }
    }

    static let storageKey = "ryadom.financeCardSetup"

    private struct Stored: Codable {
        var order: [Line]
        var hidden: [Line]
        var hidesExpenseButton: Bool
        var hidesIncomeButton: Bool
    }

    /// Every line once, in the order the card shows them.
    private(set) var order: [Line]
    var hidden: Set<Line>
    var hidesExpenseButton: Bool
    var hidesIncomeButton: Bool

    init(order: [Line] = Line.allCases, hidden: Set<Line> = [], hidesExpenseButton: Bool = false, hidesIncomeButton: Bool = false) {
        var seen = Set<Line>()
        let known = order.filter { seen.insert($0).inserted }
        self.order = known + Line.allCases.filter { !seen.contains($0) }
        self.hidden = hidden
        self.hidesExpenseButton = hidesExpenseButton
        self.hidesIncomeButton = hidesIncomeButton
    }

    init?(rawValue: String) {
        guard let stored = try? JSONDecoder().decode(Stored.self, from: Data(rawValue.utf8)) else { return nil }
        self.init(order: stored.order, hidden: Set(stored.hidden),
                  hidesExpenseButton: stored.hidesExpenseButton, hidesIncomeButton: stored.hidesIncomeButton)
    }

    var rawValue: String {
        let stored = Stored(order: order, hidden: order.filter(hidden.contains),
                            hidesExpenseButton: hidesExpenseButton, hidesIncomeButton: hidesIncomeButton)
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return (try? encoder.encode(stored)).flatMap { String(data: $0, encoding: .utf8) } ?? ""
    }

    /// Compares the setup itself; the default for raw values would compare the saved text.
    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.order == rhs.order && lhs.hidden == rhs.hidden
            && lhs.hidesExpenseButton == rhs.hidesExpenseButton && lhs.hidesIncomeButton == rhs.hidesIncomeButton
    }

    var visibleLines: [Line] { order.filter { !hidden.contains($0) } }

    func shows(_ line: Line) -> Bool { !hidden.contains(line) }

    mutating func set(_ line: Line, shown: Bool) {
        if shown { hidden.remove(line) } else { hidden.insert(line) }
    }

    mutating func move(fromOffsets source: IndexSet, toOffset destination: Int) {
        order.move(fromOffsets: source, toOffset: destination)
    }

    /// The card's lines after the headline: hidden lines, the headline's own line and lines without data stay out.
    func lines(headline: FinanceCardHeadline.Shown, hasBudget: Bool, includesIncome: Bool, overLimit: Bool) -> [Line] {
        visibleLines.filter { line in
            guard line != headline.line else { return false }
            switch line {
            case .progress, .remaining: return hasBudget
            case .budget, .spent: return true
            case .income, .balance: return includesIncome
            case .overLimit: return overLimit
            }
        }
    }
}

enum AppTheme: String, CaseIterable, Identifiable {
    case original, coast, midnight, evening

    var id: String { rawValue }
    var title: LocalizedStringKey {
        switch self {
        case .original: "Тёплая"
        case .coast: "Лагуна"
        case .midnight: "Полночь"
        case .evening: "Вечер"
        }
    }

    var colorScheme: ColorScheme { self == .midnight || self == .evening ? .dark : .light }

    var palette: Palette {
        switch self {
        case .original: .original
        case .coast: .coast
        case .midnight: .midnight
        case .evening: .evening
        }
    }
}

struct Palette {
    let paper: Color
    let card: Color
    let ink: Color
    let muted: Color
    let action: Color
    let onAction: Color
    let selection: Color
    let line: Color
    let lilac: Color
    let peach: Color
    let mint: Color
    let softBlue: Color
    let softRose: Color
    let softNeutral: Color
    var hero: Color
    var heroAccent: Color
    var onHeroAccent: Color
    var warning: Color
    var brightCharts = false
    /// Text on the deep card; «Вечер» uses cream instead of white.
    var heroText: Color = .white
    /// «Вечер»: with «Как в теме» the card is the deep one in «Уверенный» too, as in the theme it comes from.
    var deepCardInBothDesigns = false
    /// «Вечер»: categories, lists and the ring in its own warm brights instead of the cool ones of «Полночь».
    var warmCharts = false
    /// The «Стежок» in the header of «Сегодня» and on the lock screen: `nil` keeps the icon's green and lime.
    var markStroke: Color?
    var markFill: Color?

    static let original = Palette(
        paper: .init(rgb: 0xF5F1E8), card: .init(rgb: 0xFFFCF5),
        ink: .init(rgb: 0x1B3029), muted: .init(rgb: 0x526158),
        action: .init(rgb: 0x1F3B31), onAction: .white,
        selection: .init(rgb: 0xDCEB9D), line: .init(rgb: 0xE2DFD3),
        lilac: .init(rgb: 0xEAE5F0), peach: .init(rgb: 0xF4DEC8), mint: .init(rgb: 0xE3EAD6),
        softBlue: .init(rgb: 0xDEE8EE), softRose: .init(rgb: 0xF0DEDC), softNeutral: .init(rgb: 0xEAE6DA),
        hero: .init(rgb: 0x1F3B31), heroAccent: .init(rgb: 0xDCEB9D),
        onHeroAccent: .init(rgb: 0x1B3029), warning: .init(rgb: 0xF4DEC8)
    )

    static let coast = Palette(
        paper: .init(rgb: 0xEDF5F7), card: .init(rgb: 0xFAFDFE),
        ink: .init(rgb: 0x132A3B), muted: .init(rgb: 0x456273),
        action: .init(rgb: 0x075667), onAction: .white,
        selection: .init(rgb: 0xBCECE4), line: .init(rgb: 0xCBDDE5),
        lilac: .init(rgb: 0xE3EAF8), peach: .init(rgb: 0xF4E4D6), mint: .init(rgb: 0xD7ECE9),
        softBlue: .init(rgb: 0xDCECF5), softRose: .init(rgb: 0xF2E0E7), softNeutral: .init(rgb: 0xE6EBED),
        hero: .init(rgb: 0x12475A), heroAccent: .init(rgb: 0x9DE8DF),
        onHeroAccent: .init(rgb: 0x103246), warning: .init(rgb: 0xFFD8B2)
    )

    static let midnight = Palette(
        paper: .init(rgb: 0x11151B), card: .init(rgb: 0x1C232D),
        ink: .init(rgb: 0xF4F7FB), muted: .init(rgb: 0xADBDD0),
        action: .init(rgb: 0xA8D9FB), onAction: .init(rgb: 0x152638),
        selection: .init(rgb: 0x294962), line: .init(rgb: 0x354455),
        lilac: .init(rgb: 0x33394E), peach: .init(rgb: 0x40303A), mint: .init(rgb: 0x263F3D),
        softBlue: .init(rgb: 0x2A4054), softRose: .init(rgb: 0x432F46), softNeutral: .init(rgb: 0x333A43),
        hero: .init(rgb: 0x1C3048), heroAccent: .init(rgb: 0xA8D9FB),
        onHeroAccent: .init(rgb: 0x152638), warning: .init(rgb: 0xFFC9AE),
        brightCharts: true
    )

    /// «Вечер»: warm graphite, cream text and a yellow accent (Gruvbox Dark).
    static let evening = Palette(
        paper: .init(rgb: 0x282828), card: .init(rgb: 0x32302F),
        ink: .init(rgb: 0xEBDBB2), muted: .init(rgb: 0xBDAE93),
        action: .init(rgb: 0xFABD2F), onAction: .init(rgb: 0x282828),
        selection: .init(rgb: 0x504945), line: .init(rgb: 0x504945),
        lilac: .init(rgb: 0x43343C), peach: .init(rgb: 0x4A3A2A), mint: .init(rgb: 0x3D4220),
        softBlue: .init(rgb: 0x2F3B3A), softRose: .init(rgb: 0x4A2E2C), softNeutral: .init(rgb: 0x3C3836),
        hero: .init(rgb: 0x3C3836), heroAccent: .init(rgb: 0xFABD2F),
        onHeroAccent: .init(rgb: 0x282828), warning: .init(rgb: 0xFE8019),
        brightCharts: true, heroText: .init(rgb: 0xFBF1C7), deepCardInBothDesigns: true, warmCharts: true,
        markStroke: .init(rgb: 0xFABD2F), markFill: .init(rgb: 0x3C3836)
    )
}

/// The colour of the finance card, chosen on each device for each design; not synced. «Как в теме» keeps the theme's
/// colours. Every other choice gives the card a deep tone, a light tone and an ink for text on the light tone:
/// «Уверенный» draws the card in the light tone, «Спокойный» in the deep one.
enum FinanceCardTint: String, CaseIterable, Identifiable {
    case theme, mint, sky, peach, lavender, graphite

    static func storageKey(for design: AppDesign) -> String { "ryadom.financeCardTint.\(design.rawValue)" }

    var id: String { rawValue }
    var title: LocalizedStringKey {
        switch self {
        case .theme: "Как в теме"
        case .mint: "Мята"
        case .sky: "Небо"
        case .peach: "Персик"
        case .lavender: "Лаванда"
        case .graphite: "Графит"
        }
    }

    /// Deep tone, light tone, ink on the light tone, and the warning on the deep tone. «Вечер» has its own, muted and warm.
    private func tones(warm: Bool) -> (deep: UInt32, light: UInt32, ink: UInt32, warning: UInt32)? {
        if warm {
            switch self {
            case .theme: return nil
            case .mint: return (0x2F3D2C, 0xCFD79F, 0x282828, 0xFE8019)
            case .sky: return (0x2B3A3C, 0xBCD7CC, 0x282828, 0xFE8019)
            case .peach: return (0x4A3020, 0xF5C48E, 0x282828, 0xFABD2F)
            case .lavender: return (0x3F2F3C, 0xE8C4D1, 0x282828, 0xFE8019)
            case .graphite: return (0x32302F, 0xDFCFAE, 0x282828, 0xFE8019)
            }
        }
        return switch self {
        case .theme: nil
        case .mint: (0x1E4D45, 0xC2E9DA, 0x123A33, 0xFFC9A8)
        case .sky: (0x1D3F66, 0xC9DFF6, 0x132B47, 0xFFC9A8)
        case .peach: (0x6E3A22, 0xF7D5BC, 0x4A2614, 0xFFE58A)
        case .lavender: (0x40356A, 0xDDD5F5, 0x2A2148, 0xFFC9A8)
        case .graphite: (0x2B3036, 0xE3E5E9, 0x1E2227, 0xFFC9A8)
        }
    }

    /// The palette the card is drawn with: the theme's, with the card tones replaced.
    func applied(to palette: Palette) -> Palette {
        guard let tones = tones(warm: palette.warmCharts) else { return palette }
        var card = palette
        card.hero = Color(rgb: tones.deep)
        card.heroAccent = Color(rgb: tones.light)
        card.onHeroAccent = Color(rgb: tones.ink)
        card.warning = Color(rgb: tones.warning)
        return card
    }

    static func saved(for design: AppDesign, in defaults: UserDefaults = .standard) -> Self {
        defaults.string(forKey: storageKey(for: design)).flatMap(Self.init(rawValue:)) ?? .theme
    }
}

private struct FinanceCardTintKey: EnvironmentKey {
    static let defaultValue = FinanceCardTint.theme
}

private struct AppDesignKey: EnvironmentKey {
    static let defaultValue = AppDesign.confident
}

private struct AppPaletteKey: EnvironmentKey {
    static let defaultValue = Palette.original
}

extension EnvironmentValues {
    var appPalette: Palette {
        get { self[AppPaletteKey.self] }
        set { self[AppPaletteKey.self] = newValue }
    }

    var appDesign: AppDesign {
        get { self[AppDesignKey.self] }
        set { self[AppDesignKey.self] = newValue }
    }

    /// The finance card colour of the design in `appDesign`.
    var financeCardTint: FinanceCardTint {
        get { self[FinanceCardTintKey.self] }
        set { self[FinanceCardTintKey.self] = newValue }
    }
}

/// «iPhone» or «iPad» in phrases about this device.
enum DeviceName {
    @MainActor static var current: String { UIDevice.current.userInterfaceIdiom == .pad ? "iPad" : "iPhone" }
}
