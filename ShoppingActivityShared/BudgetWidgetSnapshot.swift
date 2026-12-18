import Foundation
import SwiftUI

struct BudgetWidgetSnapshot: Codable, Equatable {
    struct Month: Codable, Equatable {
        enum Title: String, Codable {
            case remaining, overBudget, balance, spent, income, setBudget
        }

        let title: Title
        var cents: Int64? = nil
        var progress: Double? = nil

        func hidingAmounts() -> Self {
            Self(title: title)
        }
    }

    struct Appearance: Codable, Equatable {
        enum AmountStyle: String, Codable {
            case bold, light
        }

        struct Tint: Codable, Equatable {
            let red: Double
            let green: Double
            let blue: Double
            var alpha = 1.0

            var color: Color { Color(red: red, green: green, blue: blue, opacity: alpha) }
        }

        let background: Tint
        let foreground: Tint
        let accent: Tint
        let track: Tint
        let warning: Tint
        let buttonText: Tint
        let amountStyle: AmountStyle

        static let standard = Self(
            background: Tint(rgb: 0xDCEB9D), foreground: Tint(rgb: 0x1B3029), accent: Tint(rgb: 0x1F3B31),
            track: Tint(rgb: 0x1B3029, alpha: 0.13), warning: Tint(rgb: 0xA8461F), buttonText: Tint(rgb: 0xDCEB9D),
            amountStyle: .bold
        )
    }

    static let kind = "RyadomBudget"
    private static let fileName = "budget-widget.json"

    let currencyCode: String
    let includesIncome: Bool
    let months: [String: Month]
    let appearance: Appearance
    /// A month the app has not counted yet (the widget turns to the next month on its own). Absent: as «Авто».
    var emptyMonth: Month? = nil

    func month(at date: Date, calendar: Calendar = Calendar(identifier: .gregorian)) -> Month {
        months[Self.monthKey(for: date, calendar: calendar)]
            ?? emptyMonth ?? (includesIncome ? Month(title: .balance, cents: 0) : Month(title: .setBudget))
    }

    static func monthKey(for date: Date, calendar: Calendar = Calendar(identifier: .gregorian)) -> String {
        let components = calendar.dateComponents([.year, .month], from: date)
        return "\(components.year ?? 0)-\(components.month ?? 0)"
    }

    static func read(from directory: URL) -> Self? {
        guard let data = try? Data(contentsOf: directory.appendingPathComponent(fileName)) else { return nil }
        return try? JSONDecoder().decode(Self.self, from: data)
    }

    static func publish(_ snapshot: Self?, to directory: URL) throws -> Bool {
        let file = directory.appendingPathComponent(fileName)
        guard let snapshot else {
            guard FileManager.default.fileExists(atPath: file.path) else { return false }
            try FileManager.default.removeItem(at: file)
            return true
        }
        guard snapshot != read(from: directory) else { return false }
        try QuickJournal.write(JSONEncoder().encode(snapshot), to: file)
        return true
    }
}

private extension BudgetWidgetSnapshot.Appearance.Tint {
    init(rgb: UInt32, alpha: Double = 1) {
        self.init(red: Double((rgb >> 16) & 255) / 255, green: Double((rgb >> 8) & 255) / 255,
                  blue: Double(rgb & 255) / 255, alpha: alpha)
    }
}
