import CryptoKit
import SwiftUI

struct RecurringPaymentAppearance {
    enum Badge: Equatable {
        case symbol(String, Category)
        case initial(String, Category)
    }

    let title: String
    let badge: Badge

    init(_ payment: RecurringPayment, category: ExpenseCategory) {
        let name = payment.note.cleaned
        title = name.isEmpty ? category.title : name
        let icon = category.displayIcon
        if category.id == payment.categoryID, icon == category.icon, icon != "ellipsis" {
            badge = .symbol(icon, category.style)
        } else {
            let initial = title.first(where: \.isLetter) ?? title.first ?? "?"
            let tones = Category.allCases
            let bytes = title.precomposedStringWithCanonicalMapping.lowercased().utf8
            let digest = SHA256.hash(data: Data(bytes))
            // Reduce the whole digest without depending on Swift's per-process hash seed.
            let index = digest.reduce(0) { ($0 * 256 + Int($1)) % tones.count }
            badge = .initial(String(initial).uppercased(), tones[index])
        }
    }
}

struct RecurringPaymentBadge: View {
    @Environment(\.appPalette) private var palette
    @ScaledMetric(relativeTo: .subheadline) private var letterSize: CGFloat = 15
    let badge: RecurringPaymentAppearance.Badge
    var size: CGFloat = 31

    var body: some View {
        switch badge {
        case let .symbol(icon, tone):
            SymbolTile(symbol: icon, color: tone.tint(in: palette), size: size)
                .hiddenAtAccessibilitySizes()
        case let .initial(initial, tone):
            let diameter = max(size, min(letterSize * 2, 42))
            Text(verbatim: initial)
                .font(.system(size: min(letterSize, 21), weight: .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.65)
                .foregroundStyle(palette.ink)
                .frame(width: diameter, height: diameter)
                .background(tone.tint(in: palette), in: Circle())
                .accessibilityHidden(true)
        }
    }
}
