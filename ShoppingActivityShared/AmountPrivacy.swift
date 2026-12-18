import Foundation

/// «Скрывать суммы»: off by default and independent of the Face ID lock. When on, amounts of money in what «Рядом» shows
/// outside the app — reminder notifications, the shopping widget, the list on the Lock Screen and a failed Apple Pay
/// automation — become «•••». The app itself shows everything as usual. The switch lives in the app group, so the widgets
/// read the same value; a widget that shows money itself must show «•••» instead of the amount while it is on.
enum AmountPrivacy {
    static let key = "ryadom.hideAmounts"
    static let mask = "•••"
    static let defaults = UserDefaults(suiteName: "group.com.mestif.ryadom") ?? .standard

    static var isOn: Bool { defaults.bool(forKey: key) }

    /// The text as it may be shown outside the app.
    static func outside(_ text: String) -> String {
        isOn ? masked(text) : text
    }

    /// Hides every number written with a currency, keeping the currency: «Интернет 35 BYN» → «Интернет ••• BYN»,
    /// «$12.40» → «$•••». Other numbers, like «2 шт» or «в 15:00», stay.
    static func masked(_ text: String) -> String {
        let range = NSRange(text.startIndex..., in: text)
        var result = numberFirst.stringByReplacingMatches(in: text, range: range, withTemplate: "\(mask)$2$3")
        let next = NSRange(result.startIndex..., in: result)
        result = currencyFirst.stringByReplacingMatches(in: result, range: next, withTemplate: "$1$2\(mask)")
        return result
    }

    private static let number = #"(\d(?:[\d   .,']*\d)?)"#
    private static let space = #"([   ]*)"#
    private static let codes = "BYN|BYR|EUR|USD|PLN|RUB|GBP|UAH|CHF|CZK|CAD|MXN|BRL|KZT|CNY|JPY"
    private static let signs = #"\$|€|£|₽|₴"#
    private static let words = #"руб\w*\.?|р\.|р|zł|злот\w*|грн\.?|br|долл\w*|евро|dollars?|euros?"#

    private static let numberFirst = try! NSRegularExpression(
        pattern: #"(?<![\p{L}\d])"# + number + space + "(" + codes + "|" + signs + "|" + words + #")(?![\p{L}\d])"#,
        options: [.caseInsensitive]
    )
    private static let currencyFirst = try! NSRegularExpression(
        pattern: #"(?<![\p{L}\d])("# + codes + "|" + signs + "|br)" + space + number + #"(?![\p{L}\d])"#,
        options: [.caseInsensitive]
    )
}
