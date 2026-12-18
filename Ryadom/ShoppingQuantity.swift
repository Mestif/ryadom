import Foundation

enum ShoppingQuantity {
    static let enabledKey = "ryadom.recognizeShoppingQuantity"

    static func split(_ input: String, enabled: Bool = true) -> (name: String, quantity: String?) {
        let text = input.cleaned
        let suffix = #"(?i)(?:×\s*\d+|(?<=\s)[xх]\s*\d+|(?<=\s)\d+(?:[.,]\d+)?\s*(?:шт\.?|кг|г|л|kg|g|l|pcs?\.?))$"#
        guard enabled, let range = text.range(of: suffix, options: .regularExpression) else {
            return (text, nil)
        }
        let name = String(text[..<range.lowerBound]).cleaned
        guard !name.isEmpty else { return (text, nil) }
        return (name, String(text[range]))
    }
}
