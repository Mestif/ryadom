import Foundation

enum ShoppingQuickEntry {
    static let suggestionsKey = "ryadom.showShoppingSuggestions"
    static let deviceKey = "ryadom.shoppingFrequencyDevice"

    static func names(in text: String) -> [String] {
        var names: [String] = []
        var start = text.startIndex
        for index in text.indices {
            if text[index] == "," {
                let next = text.index(after: index)
                // A comma between digits can be a decimal separator, as in «Молоко 1,5 л».
                if index > start, next < text.endIndex,
                   text[text.index(before: index)].isNumber, text[next].isNumber { continue }
            } else if !text[index].isNewline {
                continue
            }
            names.append(String(text[start..<index]).cleaned)
            start = text.index(after: index)
        }
        names.append(String(text[start...]).cleaned)
        return names.filter { !$0.isEmpty }
    }

    static func key(_ name: String) -> String {
        name.cleaned.lowercased()
    }
}

/// Each device increments its own count. Merging maxima keeps repeated syncs from counting a purchase twice.
struct ShoppingFrequency: Codable, Equatable {
    let name: String
    var counts: [String: UInt32] = [:]

    var total: UInt64 { counts.values.reduce(0) { $0 + UInt64($1) } }

    mutating func record(on device: String) {
        let count = counts[device, default: 0]
        if count < .max { counts[device] = count + 1 }
    }

    static func merge(_ left: Self, _ right: Self) -> Self {
        Self(name: min(left.name, right.name), counts: left.counts.merging(right.counts, uniquingKeysWith: max))
    }
}

extension ShoppingList {
    func suggestions(for text: String) -> [String] {
        let query = ShoppingQuickEntry.key(text)
        guard !query.isEmpty else { return [] }
        let pending = Set(items.filter { !$0.isChecked }.map { ShoppingQuickEntry.key($0.name) })
        var history = purchaseFrequency ?? [:]
        for item in items {
            let key = ShoppingQuickEntry.key(item.name)
            if history[key] == nil { history[key] = ShoppingFrequency(name: item.name) }
        }
        return history.filter { key, _ in
            !pending.contains(key) && (key.hasPrefix(query) ||
                key.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).contains { $0.hasPrefix(query) })
        }
        .sorted { left, right in
            left.value.total == right.value.total ? left.key < right.key : left.value.total > right.value.total
        }
        .prefix(4)
        .map(\.value.name)
    }
}
