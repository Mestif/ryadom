import Foundation
import SwiftUI
import Testing
import UIKit
@testable import Ryadom

/// Two designs left, the move off the removed ones, and card colours that stay readable in every design and theme.
struct DesignAndCardColourTests {
    private func defaults() -> UserDefaults {
        let name = "ryadom.tests.design.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    @Test func onlyConfidentAndCalmRemain() {
        #expect(AppDesign.allCases == [.confident, .calmBank])
    }

    @Test(arguments: ["lightCard", "legacy", "somethingElse"])
    func removedDesignMovesToCalm(_ saved: String) {
        let defaults = defaults()
        defaults.set(saved, forKey: AppDesign.storageKey)
        AppDesign.migrateRemovedDesigns(in: defaults)
        #expect(defaults.string(forKey: AppDesign.storageKey) == "calmBank")
    }

    @Test(arguments: ["confident", "calmBank"])
    func keptDesignStays(_ saved: String) {
        let defaults = defaults()
        defaults.set(saved, forKey: AppDesign.storageKey)
        AppDesign.migrateRemovedDesigns(in: defaults)
        #expect(defaults.string(forKey: AppDesign.storageKey) == saved)
    }

    @Test func noChoiceStaysUnset() {
        let defaults = defaults()
        AppDesign.migrateRemovedDesigns(in: defaults)
        #expect(defaults.string(forKey: AppDesign.storageKey) == nil)
    }

    @Test func eachDesignKeepsItsOwnColourAndDefaultsToTheTheme() {
        let defaults = defaults()
        #expect(FinanceCardTint.saved(for: .confident, in: defaults) == .theme)
        defaults.set("peach", forKey: FinanceCardTint.storageKey(for: .calmBank))
        #expect(FinanceCardTint.saved(for: .calmBank, in: defaults) == .peach)
        #expect(FinanceCardTint.saved(for: .confident, in: defaults) == .theme)
        defaults.set("gold", forKey: FinanceCardTint.storageKey(for: .confident))
        #expect(FinanceCardTint.saved(for: .confident, in: defaults) == .theme)
    }

    @Test func themeColourLeavesThePaletteAsItIs() {
        for theme in AppTheme.allCases {
            let palette = FinanceCardTint.theme.applied(to: theme.palette)
            #expect(palette.hero == theme.palette.hero)
            #expect(palette.heroAccent == theme.palette.heroAccent)
            #expect(palette.onHeroAccent == theme.palette.onHeroAccent)
        }
        #expect(FinanceCardTint.allCases.count == 6)
    }

    /// Text, the bar, the button and the warning against the card, for every colour, design and theme.
    /// Body text needs 4.5:1; the bar, the button's shape and the warning (bold, on the card) need 3:1.
    @Test func everyColourIsReadable() {
        for theme in AppTheme.allCases {
            for design in AppDesign.allCases {
                for tint in FinanceCardTint.allCases {
                    let colors = FinanceCardColors.make(design, theme.palette, tint: tint)
                    let background = rgb(FinanceCardColors.background(design, theme.palette, tint: tint))
                    let context = "\(theme) \(design) \(tint)"
                    #expect(contrast(colors.ink, on: background) >= 4.5, "\(context): text")
                    #expect(contrast(colors.amount, on: background) >= 4.5, "\(context): amount")
                    #expect(contrast(colors.label, on: background) >= 4.5, "\(context): labels")
                    #expect(contrast(colors.buttonText, on: rgb(colors.buttonFill)) >= 4.5, "\(context): button text")
                    #expect(contrast(colors.buttonFill, on: background) >= 3, "\(context): button")
                    #expect(contrast(colors.mark, on: background) >= 3, "\(context): bar")
                    #expect(contrast(colors.warning, on: background) >= 3, "\(context): warning")
                }
            }
        }
    }

    /// «Платежи на проверку»: the count in the theme's accent, on the plain card, in every theme.
    @Test func inboxCountIsReadable() {
        for theme in AppTheme.allCases {
            let palette = theme.palette
            #expect(contrast(palette.onAction, on: rgb(palette.action)) >= 4.5, "\(theme): number on the badge")
            #expect(contrast(palette.action, on: rgb(palette.card)) >= 3, "\(theme): badge on the card")
            #expect(contrast(palette.ink, on: rgb(palette.peach)) >= 4.5, "\(theme): tray on its circle")
        }
    }

    /// The ring on the card: every category colour and the neutral «Остальное» stand 3:1 from the card,
    /// in every card colour, design and theme; the text beside them keeps 4.5:1.
    @Test func ringSegmentsStandOutOnEveryCard() {
        for theme in AppTheme.allCases {
            for design in AppDesign.allCases {
                for tint in FinanceCardTint.allCases {
                    let colors = FinanceCardColors.make(design, theme.palette, tint: tint)
                    let background = rgb(FinanceCardColors.background(design, theme.palette, tint: tint))
                    let context = "\(theme) \(design) \(tint)"
                    for style in Category.allCases {
                        let slice = CategorySpending(id: style.rawValue, title: "", icon: "", cents: 1, style: style)
                        #expect(contrast(FinanceCardData.ringFill(for: slice, colors: colors), on: background) >= 3, "\(context): \(style)")
                    }
                    let rest = CategorySpending(id: CategorySpending.restID, title: "", icon: "", cents: 1)
                    #expect(contrast(FinanceCardData.ringFill(for: rest, colors: colors), on: background) >= 3, "\(context): rest")
                }
            }
        }
        let tones = Category.allCases.map { UIColor(FinanceCardData.ringColor($0, onDarkCard: false)) }
        #expect(Set(tones.map(\.description)).count == Category.allCases.count, "Every category its own colour")
    }

    /// «Списки»: the light list card reads in every theme and never takes the finance card colour.
    @Test func listCardIsReadableAndIgnoresTheCardColour() {
        for theme in AppTheme.allCases {
            let palette = theme.palette
            let colors = FinanceCardColors.listCard(palette)
            let card = rgb(palette.card)
            #expect(contrast(colors.ink, on: card) >= 4.5, "\(theme): text")
            #expect(contrast(colors.label, on: card) >= 4.5, "\(theme): labels")
            #expect(contrast(colors.mark, on: card) >= 3, "\(theme): bar")
            #expect(contrast(colors.buttonText, on: rgb(colors.buttonFill)) >= 4.5, "\(theme): button")
            for tint in FinanceCardTint.allCases {
                let tinted = FinanceCardColors.listCard(tint.applied(to: palette))
                #expect(UIColor(tinted.mark) == UIColor(colors.mark) && UIColor(tinted.ink) == UIColor(colors.ink), "\(theme) \(tint)")
            }
        }
    }

    fileprivate func rgbValue(_ color: Color) -> RGB { rgb(color) }
    fileprivate func contrastValue(_ color: Color, on background: RGB) -> Double { contrast(color, on: background) }

    fileprivate typealias RGB = (red: Double, green: Double, blue: Double)

    private func rgb(_ color: Color) -> RGB {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        UIColor(color).getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        return (red, green, blue)
    }

    /// The colour as drawn over `background`, with its opacity blended in.
    private func contrast(_ color: Color, on background: RGB) -> Double {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        UIColor(color).getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        let drawn: RGB = (red * alpha + background.red * (1 - alpha),
                          green * alpha + background.green * (1 - alpha),
                          blue * alpha + background.blue * (1 - alpha))
        let (lighter, darker) = [luminance(drawn), luminance(background)].sorted(by: >).pair
        return (lighter + 0.05) / (darker + 0.05)
    }

    private func luminance(_ color: RGB) -> Double {
        func channel(_ value: Double) -> Double {
            value <= 0.03928 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * channel(color.red) + 0.7152 * channel(color.green) + 0.0722 * channel(color.blue)
    }
}

private extension Array where Element == Double {
    var pair: (Double, Double) { (self[0], self[1]) }
}

extension DesignAndCardColourTests {
    /// «Отчёты → год»: the priciest bar and the other months both stand 3:1 from the card, and differ from each other.
    @Test func yearBarsAreReadable() {
        for theme in AppTheme.allCases {
            let palette = theme.palette
            let card = rgbValue(palette.card)
            let priciest = contrastValue(YearChartColors.bar(palette, priciest: true), on: card)
            let other = contrastValue(YearChartColors.bar(palette, priciest: false), on: card)
            #expect(priciest >= 3, "\(theme): priciest")
            #expect(other >= 3, "\(theme): other months")
            #expect(priciest / other >= 1.3, "\(theme): the priciest stands out")
        }
    }
}

extension DesignAndCardColourTests {
    /// A button that cannot be pressed yet («Далее» in onboarding): its words read 4.5:1 on its fill, its outline
    /// stands 3:1 from the page, and it is not the filled button it becomes.
    @Test func disabledButtonIsReadableAndUnlikeTheActiveOne() {
        for theme in AppTheme.allCases {
            let palette = theme.palette
            let colors = ActionPillColors.disabled(palette)
            #expect(contrastValue(colors.text, on: rgbValue(colors.fill)) >= 4.5, "\(theme): words")
            #expect(contrastValue(colors.border, on: rgbValue(palette.paper)) >= 3, "\(theme): outline on the page")
            #expect(UIColor(colors.fill) != UIColor(palette.action), "\(theme): not the active fill")
        }
    }
}

extension DesignAndCardColourTests {
    /// «Вечер» is the fourth theme, dark, next to «Полночь»; with «Как в теме» its card is the deep graphite in both
    /// designs, with cream text, the yellow accent and a dark «Расход»; a chosen card colour keeps the usual look.
    @Test func eveningIsDarkWithItsDeepCard() {
        #expect(AppTheme.allCases == [.original, .coast, .midnight, .evening])
        #expect(AppTheme.evening.colorScheme == .dark)
        let evening = AppTheme.evening.palette
        for design in AppDesign.allCases {
            #expect(FinanceCardColors.isDeep(design, evening, tint: .theme), "\(design)")
            let colors = FinanceCardColors.make(design, evening, tint: .theme)
            #expect(UIColor(colors.amount) == UIColor(Color(rgb: 0xFBF1C7)), "\(design): cream amount")
            #expect(UIColor(colors.buttonFill) == UIColor(Color(rgb: 0xFABD2F)), "\(design): yellow «Расход»")
            #expect(UIColor(colors.buttonText) == UIColor(Color(rgb: 0x282828)), "\(design): dark words on it")
            #expect(UIColor(FinanceCardColors.background(design, evening, tint: .theme)) == UIColor(Color(rgb: 0x3C3836)))
        }
        #expect(!FinanceCardColors.isDeep(.confident, evening, tint: .mint), "A chosen colour: the light card as before")
        #expect(!FinanceCardColors.isDeep(.confident, AppTheme.midnight.palette, tint: .theme), "«Полночь» as before")
        let card = rgbValue(evening.card), paper = rgbValue(evening.paper)
        #expect(contrastValue(evening.ink, on: card) >= 4.5)
        #expect(contrastValue(evening.muted, on: card) >= 4.5)
        #expect(contrastValue(evening.muted, on: paper) >= 4.5)
        #expect(contrastValue(evening.action, on: card) >= 3, "«Все» and the accent")
        let warm = Category.allCases.compactMap(FinanceCardData.warmTone)
        #expect(Set(warm).count == warm.count, "Every category its own colour")
    }
}
