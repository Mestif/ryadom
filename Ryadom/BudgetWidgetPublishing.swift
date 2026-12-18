import SwiftUI
import UIKit
import WidgetKit

extension FamilyStore {
    func publishBudgetWidget(design: AppDesign, theme: AppTheme, tint: FinanceCardTint, headline: FinanceCardHeadline) {
        let arguments = ProcessInfo.processInfo.arguments
        guard !arguments.contains("-ryadom-ui-testing") || arguments.contains("-ryadom-ui-budget-widget") || PromoWidgets.on,
              let directory = QuickJournal.directory else { return }
        let snapshot = journalNeedsRecovery ? nil : budgetWidgetSnapshot(appearance: .init(design: design, theme: theme, tint: tint), headline: headline)
        if (try? BudgetWidgetSnapshot.publish(snapshot, to: directory)) == true {
            WidgetCenter.shared.reloadTimelines(ofKind: BudgetWidgetSnapshot.kind)
        }
    }
}

private extension BudgetWidgetSnapshot.Appearance {
    /// The widget wears the card's colour, including the one chosen in «Внешний вид».
    init(design: AppDesign, theme: AppTheme, tint: FinanceCardTint) {
        let colors = FinanceCardColors.make(design, theme.palette, tint: tint)
        let background = FinanceCardColors.background(design, theme.palette, tint: tint)
        let amountStyle: AmountStyle = design == .calmBank ? .light : .bold
        self.init(
            background: Tint(background), foreground: Tint(colors.amount), accent: Tint(colors.mark),
            track: Tint(colors.track), warning: Tint(colors.warning), buttonText: Tint(colors.buttonText),
            amountStyle: amountStyle
        )
    }
}

private extension BudgetWidgetSnapshot.Appearance.Tint {
    init(_ color: Color) {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        UIColor(color).getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        self.init(red: red, green: green, blue: blue, alpha: alpha)
    }
}
