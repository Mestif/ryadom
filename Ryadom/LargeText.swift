import SwiftUI

/// Rules for the accessibility text sizes (AX1–AX5), shared by the screens that follow them:
/// decorative tiles step aside so the words get the width, and section titles stop growing at AX2,
/// where they are already larger than body text at most sizes and long Russian words still fit on a line.
private struct HiddenAtAccessibilitySizes: ViewModifier {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    func body(content: Content) -> some View {
        if !dynamicTypeSize.isAccessibilitySize { content }
    }
}

/// A menu shows the chosen value on one line and cuts it short at accessibility sizes;
/// a list on its own page shows every value in full.
private struct ListPickerAtAccessibilitySizes: ViewModifier {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    func body(content: Content) -> some View {
        if dynamicTypeSize.isAccessibilitySize { content.pickerStyle(.navigationLink) } else { content }
    }
}

/// Keeps an amount whole: next to other text it takes the width it needs, and on a line of its own at accessibility
/// sizes it shrinks rather than breaks inside the number («−72,5 / 0 BYN»).
private struct AmountOnOneLine: ViewModifier {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    func body(content: Content) -> some View {
        if dynamicTypeSize.isAccessibilitySize {
            content.lineLimit(1).minimumScaleFactor(0.5)
        } else {
            content.fixedSize(horizontal: true, vertical: false)
        }
    }
}

private struct TitleOnlyAtAccessibilitySizes: ViewModifier {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    func body(content: Content) -> some View {
        if dynamicTypeSize.isAccessibilitySize { content.labelStyle(.titleOnly) } else { content }
    }
}

extension View {
    /// For a `Label` whose words say it all, such as «Показать все категории»: the icon goes at accessibility sizes.
    func titleOnlyAtAccessibilitySizes() -> some View {
        modifier(TitleOnlyAtAccessibilitySizes())
    }

    /// For money next to a title or on its own line.
    func amountOnOneLine() -> some View {
        modifier(AmountOnOneLine())
    }

    /// For menu pickers in a form inside a navigation stack.
    func listPickerAtAccessibilitySizes() -> some View {
        modifier(ListPickerAtAccessibilitySizes())
    }

    /// For decorative icons next to text: shown up to the largest standard size, hidden at accessibility sizes.
    func hiddenAtAccessibilitySizes() -> some View {
        modifier(HiddenAtAccessibilitySizes())
    }

    /// For section titles and other headings.
    func headingTypeSize() -> some View {
        dynamicTypeSize(...DynamicTypeSize.accessibility2)
    }
}

extension DynamicTypeSize {
    /// A row of side-by-side parts becomes a column at accessibility sizes.
    func stack(spacing: CGFloat = 8, alignment: HorizontalAlignment = .leading,
               rowAlignment: VerticalAlignment = .center) -> AnyLayout {
        isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: alignment, spacing: spacing))
            : AnyLayout(HStackLayout(alignment: rowAlignment, spacing: spacing))
    }
}
