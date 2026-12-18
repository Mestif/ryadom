import SwiftUI

/// Design, theme and the finance card, with previews. Every choice applies at once.
struct AppearanceSettingsPage: View {
    @Environment(FamilyStore.self) private var store
    @Environment(\.appPalette) private var palette
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @AppStorage("ryadom.theme") private var theme = AppTheme.original
    @AppStorage(FinanceCardStyle.storageKey) private var financeCardStyle = FinanceCardStyle.classic
    @AppStorage(FinanceCardLayout.storageKey) private var financeCardLayout = FinanceCardLayout.summary
    @AppStorage(FinanceCardHeadline.storageKey) private var financeCardHeadline = FinanceCardHeadline.automatic
    @AppStorage(AppDesign.storageKey) private var design = AppDesign.confident
    @AppStorage(TodayRemindersStyle.storageKey) private var remindersStyle = TodayRemindersStyle.stack
    @AppStorage(TodayShoppingStyle.storageKey) private var shoppingStyle = TodayShoppingStyle.stack
    @AppStorage(FinanceCardTint.storageKey(for: .confident)) private var confidentTint = FinanceCardTint.theme
    @AppStorage(FinanceCardTint.storageKey(for: .calmBank)) private var calmTint = FinanceCardTint.theme

    /// The card colour of the chosen design; each design keeps its own.
    private var tint: Binding<FinanceCardTint> {
        design == .calmBank ? $calmTint : $confidentTint
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 8) {
                    heading("Дизайн")
                    LazyVGrid(
                        columns: Array(repeating: GridItem(.flexible(), spacing: 8, alignment: .top), count: dynamicTypeSize.isAccessibilitySize ? 1 : 2),
                        spacing: 8
                    ) { designChoices }
                }
                VStack(alignment: .leading, spacing: 8) {
                    heading("Тема")
                    if dynamicTypeSize.isAccessibilitySize {
                        VStack(spacing: 8) { themeChoices }
                    } else {
                        HStack(alignment: .top, spacing: 8) { themeChoices }
                    }
                }
                VStack(alignment: .leading, spacing: 8) {
                    heading("Напоминания на «Сегодня»")
                    let picker = Picker("Напоминания на «Сегодня»", selection: $remindersStyle) {
                        ForEach(TodayRemindersStyle.allCases) { Text($0.title).tag($0) }
                    }
                    .accessibilityIdentifier("today-reminders-style")
                    if dynamicTypeSize.isAccessibilitySize { picker.pickerStyle(.menu) } else { picker.pickerStyle(.segmented) }
                    Text(remindersStyle == .stack
                         ? "Ближайшее напоминание, остальные на сегодня и завтра — под «+N»."
                         : "Все напоминания на сегодня и завтра сразу.")
                        .font(.caption)
                        .foregroundStyle(palette.muted)
                }
                VStack(alignment: .leading, spacing: 8) {
                    heading("Списки на «Сегодня»")
                    let picker = Picker("Списки на «Сегодня»", selection: $shoppingStyle) {
                        ForEach(TodayShoppingStyle.allCases) { Text($0.title).tag($0) }
                    }
                    .accessibilityIdentifier("today-shopping-style")
                    if dynamicTypeSize.isAccessibilitySize { picker.pickerStyle(.menu) } else { picker.pickerStyle(.segmented) }
                }
                VStack(alignment: .leading, spacing: 8) {
                    heading("Карточка финансов")
                    Text("Что показывать")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(palette.muted)
                    LazyVGrid(
                        columns: Array(repeating: GridItem(.flexible(), spacing: 8, alignment: .top), count: dynamicTypeSize.isAccessibilitySize ? 1 : 2),
                        spacing: 8
                    ) { financeLayoutChoices }
                    setupLink
                        .padding(.top, 4)
                    Text("Фон")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(palette.muted)
                        .padding(.top, 4)
                    if dynamicTypeSize.isAccessibilitySize {
                        VStack(spacing: 8) { financeCardChoices }
                    } else {
                        HStack(alignment: .top, spacing: 8) { financeCardChoices }
                    }
                    Text("Цвет")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(palette.muted)
                        .padding(.top, 4)
                    LazyVGrid(
                        columns: Array(repeating: GridItem(.flexible(), spacing: 8, alignment: .top), count: dynamicTypeSize.isAccessibilitySize ? 1 : 3),
                        spacing: 8
                    ) { tintChoices }
                }
            }
            .frame(maxWidth: 560, alignment: .leading)
            .padding(18)
            .frame(maxWidth: .infinity)
        }
        .background(palette.paper.ignoresSafeArea())
        .foregroundStyle(palette.ink)
        .navigationTitle("Внешний вид")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var themeChoices: some View {
        ForEach(AppTheme.allCases) { choice in
            Button { theme = choice } label: {
                ThemePreview(theme: choice, selected: theme == choice)
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(theme == choice ? .isSelected : [])
            .accessibilityIdentifier("theme-\(choice.id)")
        }
    }

    private var designChoices: some View {
        ForEach(AppDesign.allCases) { choice in
            let selected = design == choice
            Button {
                choice.applyNavigationTitles()
                design = choice
            } label: {
                DesignPreview(design: choice, style: financeCardStyle, selected: selected)
                    .environment(\.financeCardTint, choice == .calmBank ? calmTint : confidentTint)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(choice.title)
            .accessibilityAddTraits(selected ? .isSelected : [])
            .accessibilityIdentifier("design-\(choice.id)")
        }
    }

    private var financeLayoutChoices: some View {
        ForEach(FinanceCardLayout.allCases) { choice in
            let selected = financeCardLayout == choice
            Button { financeCardLayout = choice } label: {
                FinanceLayoutPreview(layout: choice, style: financeCardStyle, selected: selected)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(choice.title)
            .accessibilityAddTraits(selected ? .isSelected : [])
            .accessibilityIdentifier("finance-layout-\(choice.id)")
        }
    }

    /// «Настроить карточку»: the headline, lines and buttons; the row says what the card puts up front now.
    private var setupLink: some View {
        NavigationLink {
            FinanceCardSetupPage()
        } label: {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Настроить карточку").font(.subheadline.weight(.semibold))
                    Text("Главное число: \(Text(financeCardHeadline.effective(includesIncome: store.includesIncome).title))")
                        .font(.caption)
                        .foregroundStyle(palette.muted)
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(palette.muted)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
            .background(palette.card, in: RoundedRectangle(cornerRadius: 13))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("open-finance-card-setup")
    }

    private var financeCardChoices: some View {
        ForEach(FinanceCardStyle.allCases) { choice in
            let selected = financeCardStyle == choice
            Button { financeCardStyle = choice } label: {
                FinanceCardPreview(style: choice, currency: store.currency, selected: selected)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(choice.title)
            .accessibilityAddTraits(selected ? .isSelected : [])
            .accessibilityIdentifier("finance-card-\(choice.id)")
        }
    }

    private var tintChoices: some View {
        ForEach(FinanceCardTint.allCases) { choice in
            let selected = tint.wrappedValue == choice
            Button { tint.wrappedValue = choice } label: {
                FinanceCardTintPreview(tint: choice, style: financeCardStyle, selected: selected)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(choice.title)
            .accessibilityAddTraits(selected ? .isSelected : [])
            .accessibilityIdentifier("finance-card-tint-\(choice.id)")
        }
    }

    private func heading(_ title: LocalizedStringKey) -> some View {
        Text(title).font(.headline).accessibilityAddTraits(.isHeader)
    }
}

private struct FinanceCardPreview: View {
    @Environment(\.appPalette) private var palette
    @Environment(\.appDesign) private var design
    @Environment(\.financeCardTint) private var tint
    let style: FinanceCardStyle
    let currency: Currency
    let selected: Bool

    var body: some View {
        // At accessibility sizes the three backgrounds stand in a column, so the name goes under the picture too.
        VStack(alignment: .leading, spacing: 6) {
            miniature
                .accessibilityHidden(true)
            HStack(spacing: 4) {
                Text(style.title)
                    .font(.caption.weight(selected ? .bold : .semibold))
                    .fixedSize(horizontal: false, vertical: true)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                if selected {
                    Image(systemName: "checkmark")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(palette.action)
                        .accessibilityHidden(true)
                }
            }
            .frame(minHeight: 18)
        }
        .padding(7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.card, in: RoundedRectangle(cornerRadius: 13))
        .overlay {
            RoundedRectangle(cornerRadius: 13)
                .strokeBorder(selected ? palette.action : palette.line, lineWidth: selected ? 2 : 1)
        }
        .contentShape(RoundedRectangle(cornerRadius: 13))
    }

    private static let sampleBudget: Int64 = 64_000
    private static let sampleSpent: Int64 = 27_730

    private var miniature: some View {
        let colors = FinanceCardColors.make(design, palette, tint: tint)
        return VStack(alignment: .leading, spacing: 5) {
            Text("Осталось")
                .font(.system(size: 9, weight: .medium))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(money(Self.sampleBudget - Self.sampleSpent, in: currency))
                .font(.system(size: 14, weight: design == .calmBank ? .light : .heavy))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.55)
            ProgressView(value: Double(Self.sampleSpent), total: Double(Self.sampleBudget))
                .tint(colors.mark)
                .padding(.trailing, 22)
        }
        .foregroundStyle(colors.amount)
        .padding(7)
        .frame(maxWidth: .infinity, minHeight: 62, alignment: .leading)
        .background { FinanceCardSurface(style: style, cornerRadius: 8) }
    }
}

/// A drawn sketch of each card layout on the chosen card background.
private struct FinanceLayoutPreview: View {
    @Environment(\.appPalette) private var palette
    @Environment(\.appDesign) private var design
    @Environment(\.financeCardTint) private var tint
    let layout: FinanceCardLayout
    let style: FinanceCardStyle
    let selected: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            sketch
                .padding(9)
                .frame(maxWidth: .infinity, minHeight: 74, maxHeight: 74, alignment: .leading)
                .background { FinanceCardSurface(style: style, cornerRadius: 9) }
                .accessibilityHidden(true)
            HStack(spacing: 4) {
                Text(layout.title)
                    .font(.caption.weight(selected ? .bold : .semibold))
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                if selected {
                    Image(systemName: "checkmark")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(palette.action)
                        .accessibilityHidden(true)
                }
            }
            .frame(minHeight: 18)
        }
        .padding(7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.card, in: RoundedRectangle(cornerRadius: 13))
        .overlay {
            RoundedRectangle(cornerRadius: 13)
                .strokeBorder(selected ? palette.action : palette.line, lineWidth: selected ? 2 : 1)
        }
        .contentShape(RoundedRectangle(cornerRadius: 13))
    }

    @ViewBuilder
    private var sketch: some View {
        let colors = FinanceCardColors.make(design, palette, tint: tint)
        let accent = colors.mark
        switch layout {
        case .summary:
            VStack(alignment: .leading, spacing: 6) {
                bar(width: 34, opacity: 0.6)
                bar(width: 62, height: 9, color: colors.amount)
                Capsule().fill(colors.track).frame(height: 4)
                    .overlay(alignment: .leading) { GeometryReader { Capsule().fill(accent).frame(width: $0.size.width * 0.45) } }
            }
        case .donut:
            HStack(spacing: 10) {
                ZStack {
                    ForEach(Array(Self.donutSlices.enumerated()), id: \.offset) { index, slice in
                        Circle()
                            .trim(from: slice.0 + 0.008, to: slice.1 - 0.008)
                            .stroke(index == 4 ? colors.rest : accent.opacity(FinanceCardData.accentSteps[index]), lineWidth: 8)
                            .rotationEffect(.degrees(-90))
                    }
                }
                .frame(width: 44, height: 44)
                VStack(alignment: .leading, spacing: 5) {
                    ForEach(0..<4) { index in
                        HStack(spacing: 4) {
                            RoundedRectangle(cornerRadius: 1.5)
                                .fill(accent.opacity(FinanceCardData.accentSteps[index]))
                                .frame(width: 5, height: 5)
                            bar(width: CGFloat(30 - index * 5), opacity: 0.55)
                        }
                    }
                }
            }
        case .ranking:
            VStack(alignment: .leading, spacing: 7) {
                ForEach([1.0, 0.7, 0.45, 0.25], id: \.self) { share in
                    GeometryReader { geometry in
                        Capsule().fill(accent).frame(width: geometry.size.width * share)
                    }
                    .frame(height: 5)
                }
            }
        case .daily:
            HStack(alignment: .bottom, spacing: 3) {
                ForEach(Array(Self.dailyHeights.enumerated()), id: \.offset) { index, height in
                    RoundedRectangle(cornerRadius: 1.5)
                        .fill(index == Self.dailyHeights.count - 1 ? accent : accent.opacity(0.55))
                        .frame(height: height)
                }
            }
            .frame(maxHeight: .infinity, alignment: .bottom)
            .overlay(alignment: .top) {
                Line().stroke(colors.ink.opacity(0.6), style: StrokeStyle(lineWidth: 1, dash: [2, 2]))
                    .frame(height: 1)
                    .padding(.top, 22)
            }
        }
    }

    private static let donutSlices: [(Double, Double)] = [(0, 0.38), (0.38, 0.62), (0.62, 0.78), (0.78, 0.9), (0.9, 1)]
    private static let dailyHeights: [CGFloat] = [22, 38, 14, 30, 46, 18, 26, 40, 12, 34]

    private func bar(width: CGFloat, height: CGFloat = 5, opacity: Double = 1, color: Color? = nil) -> some View {
        Capsule().fill((color ?? FinanceCardColors.make(design, palette, tint: tint).ink).opacity(opacity)).frame(width: width, height: height)
    }

    private struct Line: Shape {
        func path(in rect: CGRect) -> Path {
            Path { path in
                path.move(to: CGPoint(x: rect.minX, y: rect.midY))
                path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
            }
        }
    }
}

/// A sketch of the Today screen in each design: the finance card and two family tiles.
private struct DesignPreview: View {
    @Environment(\.appPalette) private var palette
    @Environment(\.financeCardTint) private var tint
    let design: AppDesign
    let style: FinanceCardStyle
    let selected: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            sketch
                .environment(\.appDesign, design)
                .accessibilityHidden(true)
            HStack(spacing: 4) {
                Text(design.title)
                    .font(.caption.weight(selected ? .bold : .semibold))
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                if selected {
                    Image(systemName: "checkmark")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(palette.action)
                        .accessibilityHidden(true)
                }
            }
            .frame(minHeight: 18)
        }
        .padding(7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.card, in: RoundedRectangle(cornerRadius: 13))
        .overlay {
            RoundedRectangle(cornerRadius: 13)
                .strokeBorder(selected ? palette.action : palette.line, lineWidth: selected ? 2 : 1)
        }
        .contentShape(RoundedRectangle(cornerRadius: 13))
    }

    private var sketch: some View {
        let colors = FinanceCardColors.make(design, palette, tint: tint)
        return VStack(alignment: .leading, spacing: 5) {
            VStack(alignment: .leading, spacing: 4) {
                Capsule().fill(colors.label.opacity(0.8)).frame(width: 24, height: 4)
                Text(verbatim: "3 227")
                    .font(amountFont)
                    .foregroundStyle(colors.amount)
                    .lineLimit(1)
                Capsule().fill(colors.track).frame(height: 5)
                    .overlay(alignment: .leading) {
                        GeometryReader { Capsule().fill(colors.mark).frame(width: $0.size.width * 0.45) }
                    }
            }
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background { FinanceCardSurface(style: style, cornerRadius: 9) }
            HStack(spacing: 4) {
                tile(palette.peach)
                tile(palette.mint)
            }
            .frame(height: 24)
        }
        .padding(6)
        .background(palette.paper, in: RoundedRectangle(cornerRadius: 11))
    }

    private var amountFont: Font {
        switch design {
        case .calmBank: .system(size: 16, weight: .light)
        case .confident: .system(size: 16, weight: .heavy)
        }
    }

    @ViewBuilder
    private func tile(_ tone: Color) -> some View {
        let shape = RoundedRectangle(cornerRadius: design == .calmBank ? 5 : 7)
        switch design {
        case .confident:
            shape.fill(palette.card).overlay(alignment: .topLeading) {
                Circle().fill(tone).frame(width: 8, height: 8).padding(4)
            }
        case .calmBank:
            shape.fill(palette.card)
                .shadow(color: .black.opacity(0.08), radius: 1.5, y: 0.5)
                .overlay(alignment: .topLeading) {
                    RoundedRectangle(cornerRadius: 2).fill(tone).frame(width: 7, height: 7).padding(4)
                }
        }
    }
}

/// One card colour: a small card in the chosen design and background with a number, a bar and the «Расход» button.
private struct FinanceCardTintPreview: View {
    @Environment(\.appPalette) private var palette
    @Environment(\.appDesign) private var design
    let tint: FinanceCardTint
    let style: FinanceCardStyle
    let selected: Bool

    var body: some View {
        let colors = FinanceCardColors.make(design, palette, tint: tint)
        VStack(alignment: .leading, spacing: 6) {
            VStack(alignment: .leading, spacing: 5) {
                Text(verbatim: "3 227")
                    .font(.system(size: 14, weight: design == .calmBank ? .light : .heavy))
                    .foregroundStyle(colors.amount)
                    .lineLimit(1)
                Capsule().fill(colors.track).frame(height: 4)
                    .overlay(alignment: .leading) {
                        GeometryReader { Capsule().fill(colors.mark).frame(width: $0.size.width * 0.45) }
                    }
                Capsule().fill(colors.buttonFill).frame(height: 10)
                    .overlay { Capsule().fill(colors.buttonText).frame(width: 18, height: 3) }
            }
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background { FinanceCardSurface(style: style, cornerRadius: 9).environment(\.financeCardTint, tint) }
            .accessibilityHidden(true)
            HStack(spacing: 4) {
                Text(tint.title)
                    .font(.caption.weight(selected ? .bold : .semibold))
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                if selected {
                    Image(systemName: "checkmark")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(palette.action)
                        .accessibilityHidden(true)
                }
            }
            .frame(minHeight: 18)
        }
        .padding(7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.card, in: RoundedRectangle(cornerRadius: 13))
        .overlay {
            RoundedRectangle(cornerRadius: 13)
                .strokeBorder(selected ? palette.action : palette.line, lineWidth: selected ? 2 : 1)
        }
        .contentShape(RoundedRectangle(cornerRadius: 13))
    }
}

private struct ThemePreview: View {
    @Environment(\.appPalette) private var palette
    let theme: AppTheme
    let selected: Bool

    var body: some View {
        let preview = theme.palette
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 5) {
                RoundedRectangle(cornerRadius: 8)
                    .fill(preview.hero)
                    .overlay(alignment: .bottomLeading) {
                        Capsule().fill(preview.heroAccent).frame(width: 23, height: 5).padding(7)
                    }
                    .overlay {
                        BalanceContours().environment(\.appPalette, preview)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                    .frame(height: 32)
                HStack(spacing: 4) {
                    RoundedRectangle(cornerRadius: 5).fill(preview.mint)
                    RoundedRectangle(cornerRadius: 5).fill(preview.peach)
                }
                .frame(height: 12)
            }
            .padding(6)
            .background(preview.paper, in: RoundedRectangle(cornerRadius: 11))
            .accessibilityHidden(true)
            HStack(spacing: 4) {
                Text(theme.title).font(.caption.weight(.semibold))
                Spacer(minLength: 0)
                if selected { Image(systemName: "checkmark").font(.caption2.weight(.bold)).accessibilityHidden(true) }
            }
        }
        .foregroundStyle(palette.ink)
        .padding(8)
        .frame(maxWidth: .infinity)
        .background(palette.card, in: RoundedRectangle(cornerRadius: 15))
        .overlay {
            RoundedRectangle(cornerRadius: 15).strokeBorder(selected ? palette.action : palette.line, lineWidth: selected ? 2 : 1)
        }
        .contentShape(RoundedRectangle(cornerRadius: 15))
    }
}
