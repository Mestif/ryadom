import SwiftUI
import UIKit

struct IconPicker: View {
    @Environment(\.appPalette) private var palette
    /// Icons grow with the text up to 36 pt, so a row still holds several of them at the largest sizes.
    @ScaledMetric(relativeTo: .body) private var glyphSize: CGFloat = 21
    @Binding var selection: String
    let identifierPrefix: String
    let onPick: () -> Void

    var body: some View {
        LazyVStack(alignment: .leading, spacing: 18) {
            Text("Выберите иконку")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            ForEach(IconGroup.catalog) { group in
                VStack(alignment: .leading, spacing: 8) {
                    Text(group.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(palette.muted)
                        .accessibilityAddTraits(.isHeader)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: cellSize), spacing: 8)], spacing: 8) {
                        ForEach(group.icons) { option in
                            iconButton(option)
                        }
                    }
                }
            }
        }
    }

    private var glyph: CGFloat { min(glyphSize, 36) }
    private var cellSize: CGFloat { glyph + 25 }

    private func iconButton(_ option: IconOption) -> some View {
        let isSelected = selection == option.id
        return Button {
            selection = option.id
            onPick()
        } label: {
            Image(systemName: option.id)
                .font(.system(size: glyph, weight: .medium))
                .frame(maxWidth: .infinity, minHeight: cellSize)
                .background(isSelected ? palette.selection : palette.card, in: RoundedRectangle(cornerRadius: 12))
                .overlay {
                    if isSelected { RoundedRectangle(cornerRadius: 12).strokeBorder(palette.action, lineWidth: 1.5) }
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(option.title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("\(identifierPrefix)-icon-\(option.id)")
    }
}

extension ShoppingList {
    /// Suggested in the editor for a new list; most lists are for shopping.
    static let newListIcon = "storefront"

    var displayIcon: String { UIImage(systemName: icon) == nil ? Self.defaultIcon : icon }
    var displayColor: ListColor { color.flatMap(ListColor.init(rawValue:)) ?? .peach }
}

/// The colour of a list's card: its icon tile and progress bar. Calm tones of the category palette; peach first,
/// as lists looked before they had a colour.
enum ListColor: String, CaseIterable, Identifiable {
    case peach, mint, sky, lilac, rose, stone

    var id: String { rawValue }

    /// The category tone it borrows, for the tile and the bar in every theme.
    private var tone: Category {
        switch self {
        case .peach: .home
        case .mint: .groceries
        case .sky: .transport
        case .lilac: .family
        case .rose: .health
        case .stone: .other
        }
    }

    var name: LocalizedStringKey { tone.colorName }
    func tile(in palette: Palette) -> Color { tone.tint(in: palette) }
    /// The card's soft fill is `tile`; the icon tile and the progress bar are this stronger tone:
    /// deep on light themes, bright on «Полночь», 3:1 from both the card and the fill.
    func accent(in palette: Palette) -> Color {
        if palette.warmCharts { return FinanceCardData.warmTone(tone).map { Color(rgb: $0) } ?? Color(rgb: 0xBDAE93) }
        return FinanceCardData.ringColor(tone, onDarkCard: palette.brightCharts)
    }
}

extension ExpenseCategory {
    var displayIcon: String { UIImage(systemName: icon) == nil ? "tag" : icon }
}

private struct IconOption: Identifiable {
    let id: String
    let title: LocalizedStringKey

    init(_ id: String, _ title: LocalizedStringKey) {
        self.id = id
        self.title = title
    }
}

private struct IconGroup: Identifiable {
    var id: String { icons.first?.id ?? "" }
    let title: LocalizedStringKey
    let icons: [IconOption]

    init(_ title: LocalizedStringKey, _ icons: [IconOption]) {
        self.title = title
        self.icons = icons.filter { UIImage(systemName: $0.id) != nil }
    }

    static let catalog: [Self] = [
        .init("Покупки и деньги", [
            .init("list.bullet", "Список"),
            .init("storefront", "Магазин"),
            .init("tag", "Ценник"),
            .init("cart", "Тележка"),
            .init("basket", "Корзина"),
            .init("bag", "Пакет покупок"),
            .init("shippingbox", "Посылка"),
            .init("tshirt", "Одежда"),
            .init("shoeprints.fill", "Обувь"),
            .init("gift", "Подарок"),
            .init("creditcard", "Банковская карта"),
            .init("banknote", "Наличные"),
            .init("wallet.pass", "Кошелёк"),
            .init("percent", "Скидка"),
            .init("receipt", "Чек")
        ]),
        .init("Еда и напитки", [
            .init("fork.knife", "Ресторан"),
            .init("cup.and.saucer", "Кофе"),
            .init("mug", "Кружка"),
            .init("wineglass", "Вино"),
            .init("takeoutbag.and.cup.and.straw", "Еда навынос"),
            .init("birthday.cake", "Торт"),
            .init("carrot", "Овощи"),
            .init("fish", "Рыба"),
            .init("leaf", "Зелень"),
            .init("drop", "Капля"),
            .init("popcorn", "Попкорн"),
            .init("frying.pan", "Сковорода")
        ]),
        .init("Дом и быт", [
            .init("house", "Дом"),
            .init("key", "Ключ"),
            .init("lightbulb", "Лампочка"),
            .init("bolt", "Электричество"),
            .init("water.waves", "Вода"),
            .init("wifi", "Интернет"),
            .init("sofa", "Диван"),
            .init("bed.double", "Кровать"),
            .init("washer", "Стирка"),
            .init("hammer", "Ремонт"),
            .init("paintbrush", "Кисть"),
            .init("fan", "Вентилятор")
        ]),
        .init("Транспорт и поездки", [
            .init("car", "Автомобиль"),
            .init("fuelpump", "Заправка"),
            .init("bus", "Автобус"),
            .init("tram", "Трамвай"),
            .init("bicycle", "Велосипед"),
            .init("airplane", "Самолёт"),
            .init("suitcase", "Чемодан"),
            .init("map", "Карта местности"),
            .init("ferry", "Паром"),
            .init("parkingsign.circle", "Парковка"),
            .init("steeringwheel", "Руль"),
            .init("tram.fill.tunnel", "Метро")
        ]),
        .init("Здоровье и уход", [
            .init("cross.case", "Аптечка"),
            .init("pills", "Лекарства"),
            .init("stethoscope", "Врач"),
            .init("heart", "Сердце"),
            .init("figure.walk", "Прогулка"),
            .init("dumbbell", "Тренировка"),
            .init("eye", "Зрение"),
            .init("bandage", "Пластырь"),
            .init("face.smiling", "Улыбка"),
            .init("scissors", "Стрижка"),
            .init("hands.sparkles", "Гигиена"),
            .init("sun.max", "Солнце")
        ]),
        .init("Семья, учёба и питомцы", [
            .init("person.2", "Семья"),
            .init("figure.child", "Ребёнок"),
            .init("pawprint", "Питомец"),
            .init("dog", "Собака"),
            .init("cat", "Кошка"),
            .init("bird", "Птица"),
            .init("hare", "Кролик"),
            .init("book", "Книга"),
            .init("graduationcap", "Образование"),
            .init("pencil", "Карандаш"),
            .init("backpack", "Рюкзак"),
            .init("balloon", "Праздник")
        ]),
        .init("Досуг и спорт", [
            .init("sportscourt", "Спортплощадка"),
            .init("soccerball", "Футбол"),
            .init("basketball", "Баскетбол"),
            .init("tennis.racket", "Теннис"),
            .init("music.note", "Музыка"),
            .init("film", "Кино"),
            .init("ticket", "Билет"),
            .init("gamecontroller", "Видеоигры"),
            .init("camera", "Фото"),
            .init("paintpalette", "Рисование"),
            .init("theatermasks", "Театр"),
            .init("figure.pool.swim", "Бассейн")
        ]),
        .init("Работа и техника", [
            .init("briefcase", "Портфель"),
            .init("laptopcomputer", "Ноутбук"),
            .init("desktopcomputer", "Компьютер"),
            .init("iphone", "Телефон"),
            .init("headphones", "Наушники"),
            .init("keyboard", "Клавиатура"),
            .init("printer", "Принтер"),
            .init("network", "Сеть"),
            .init("cloud", "Облако"),
            .init("wrench.and.screwdriver", "Инструменты"),
            .init("doc.text", "Документ"),
            .init("archivebox", "Архив")
        ])
    ]
}
