import SwiftUI

enum TodayShoppingStyle: String, CaseIterable, Identifiable {
    case stack
    case all

    static let storageKey = "ryadom.todayShopping"

    var id: String { rawValue }
    var title: LocalizedStringKey {
        switch self {
        case .stack: "Стопкой"
        case .all: "Все сразу"
        }
    }
}
