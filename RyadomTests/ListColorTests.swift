import Foundation
import SwiftUI
import Testing
import UIKit
@testable import Ryadom

/// The list card's colour: a field of the list that travels with the family, peach for old lists, readable everywhere.
@MainActor
struct ListColorTests {
    private let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)

    private func phone(_ name: String) -> FamilyStore {
        let suite = "\(folder.lastPathComponent)-\(name)"
        UserDefaults(suiteName: suite)!.removePersistentDomain(forName: suite)
        return FamilyStore(defaults: UserDefaults(suiteName: suite)!,
                           storage: JournalStorage(url: folder.appendingPathComponent("\(name).json"), delay: 0))
    }

    @Test func oldListsWithoutAColourShowPeachAndStayUntouched() throws {
        let json = #"{"id":"6F1C2A4E-1B2C-4D5E-8F90-123456789ABC","name":"Продукты","icon":"cart","items":[]}"#
        let list = try JSONDecoder().decode(ShoppingList.self, from: Data(json.utf8))
        #expect(list.color == nil)
        #expect(list.displayColor == .peach)

        defer { try? FileManager.default.removeItem(at: folder) }
        let store = phone("old")
        let id = store.addList("Продукты")
        store.editList(id, name: "Продукты", icon: "cart", color: .peach)
        #expect(store.list(id)?.color == nil, "Saving without changing the colour keeps an old list as it was")
    }

    @Test func unknownColourFromANewerVersionReadsAsPeach() throws {
        let json = #"{"id":"6F1C2A4E-1B2C-4D5E-8F90-123456789ABC","name":"Дом","icon":"house","color":"ultraviolet","items":[]}"#
        let list = try JSONDecoder().decode(ShoppingList.self, from: Data(json.utf8))
        #expect(list.displayColor == .peach)
    }

    @Test func colourIsSavedAndReachesTheOtherPhone() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let xs = phone("xs"), pro = phone("pro")
        let id = xs.addList("Аптека", icon: "cross.case", color: .rose)
        #expect(xs.list(id)?.displayColor == .rose)
        await pro.applySyncedData(xs.data)
        #expect(pro.list(id)?.displayColor == .rose)

        xs.editList(id, name: "Аптека", icon: "cross.case", color: .sky)
        await pro.applySyncedData(xs.data)
        #expect(pro.list(id)?.displayColor == .sky, "A later colour wins like a later name")
    }

    /// The icon on its tile and the bar on the card, in every theme and colour.
    @Test func everyColourIsReadableInEveryTheme() {
        for theme in AppTheme.allCases {
            let palette = theme.palette
            for color in ListColor.allCases {
                #expect(contrast(palette.ink, on: color.tile(in: palette)) >= 4.5, "\(theme) \(color): icon on its tile")
                #expect(contrast(color.accent(in: palette), on: palette.card) >= 3, "\(theme) \(color): bar on the card")
            }
        }
        #expect(ListColor.allCases.first == .peach)
    }

    /// The card filled with the list's colour: text, buttons, the icon tile and the bar stay readable on it,
    /// for every colour, both designs (the card colours do not depend on the design) and every theme.
    @Test func filledCardIsReadable() {
        for theme in AppTheme.allCases {
            let palette = theme.palette
            for design in AppDesign.allCases {
                for color in ListColor.allCases {
                    let fill = color.tile(in: palette)
                    let colors = FinanceCardColors.listCard(palette, accent: color.accent(in: palette))
                    let context = "\(theme) \(design) \(color)"
                    #expect(contrast(colors.ink, on: fill) >= 4.5, "\(context): name and count")
                    #expect(contrast(colors.label, on: fill) >= 4.5, "\(context): «из … осталось», author")
                    #expect(contrast(colors.mark, on: fill) >= 3, "\(context): bar")
                    #expect(contrast(color.accent(in: palette), on: fill) >= 3, "\(context): icon tile")
                    #expect(contrast(palette.card, on: color.accent(in: palette)) >= 3, "\(context): icon on its tile")
                    #expect(contrast(colors.buttonFill, on: fill) >= 3, "\(context): «+»")
                    #expect(contrast(colors.buttonText, on: colors.buttonFill) >= 4.5, "\(context): «+» sign")
                    #expect(contrast(colors.ink, on: palette.card) >= 4.5, "\(context): menu and Lock Screen badge")
                }
            }
        }
        #expect((6...8).contains(ListColor.allCases.count))
    }

    private func contrast(_ color: Color, on background: Color) -> Double {
        func luminance(_ color: Color) -> Double {
            var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
            UIColor(color).getRed(&red, green: &green, blue: &blue, alpha: &alpha)
            func channel(_ value: CGFloat) -> Double {
                value <= 0.03928 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
            }
            return 0.2126 * channel(red) + 0.7152 * channel(green) + 0.0722 * channel(blue)
        }
        let pair = [luminance(color), luminance(background)].sorted(by: >)
        return (pair[0] + 0.05) / (pair[1] + 0.05)
    }
}
