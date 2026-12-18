import Foundation
import Testing
@testable import Ryadom

/// «Настроить карточку»: lines on or off, their order, what stays out without data, and how they are saved.
struct FinanceCardSetupTests {
    private typealias Line = FinanceCardSetup.Line

    @Test func defaultShowsEveryLine() {
        let setup = FinanceCardSetup()
        #expect(setup.order == Line.allCases)
        #expect(setup.visibleLines == Line.allCases)
        #expect(!setup.hidesExpenseButton && !setup.hidesIncomeButton)
    }

    @Test func savedSetupRoundTripsAndRepairsOrder() throws {
        var setup = FinanceCardSetup()
        setup.set(.balance, shown: false)
        setup.move(fromOffsets: [Line.allCases.firstIndex(of: .income)!], toOffset: 0)
        setup.hidesIncomeButton = true
        let restored = try #require(FinanceCardSetup(rawValue: setup.rawValue))
        #expect(restored == setup)
        #expect(restored.order.first == .income)
        #expect(!restored.shows(.balance))

        // A saved order from an older or broken value keeps every line exactly once.
        let repaired = FinanceCardSetup(order: [.spent, .spent, .budget])
        #expect(repaired.order.prefix(2) == [.spent, .budget])
        #expect(Set(repaired.order) == Set(Line.allCases) && repaired.order.count == Line.allCases.count)
        #expect(FinanceCardSetup(rawValue: "not json") == nil)
    }

    @Test func hiddenLinesStayOutWhateverIsOn() {
        var setup = FinanceCardSetup()
        setup.set(.income, shown: false)
        setup.set(.overLimit, shown: false)
        let lines = setup.lines(headline: .spent, hasBudget: true, includesIncome: true, overLimit: true)
        #expect(!lines.contains(.income) && !lines.contains(.overLimit))
        #expect(lines.contains(.balance) && lines.contains(.budget))
    }

    @Test func linesWithoutDataAndTheHeadlineStayOut() {
        let setup = FinanceCardSetup()
        #expect(setup.lines(headline: .remaining(budget: 500), hasBudget: true, includesIncome: true, overLimit: false)
                == [.progress, .spent, .budget, .income, .balance])
        #expect(setup.lines(headline: .spent, hasBudget: false, includesIncome: false, overLimit: false) == [.budget])
        #expect(setup.lines(headline: .income, hasBudget: false, includesIncome: true, overLimit: true)
                == [.spent, .budget, .balance, .overLimit])
    }

    @Test func orderIsKeptAndAmountsPairUp() {
        var setup = FinanceCardSetup()
        setup.move(fromOffsets: [Line.allCases.firstIndex(of: .progress)!], toOffset: Line.allCases.count)
        let lines = setup.lines(headline: .remaining(budget: 500), hasBudget: true, includesIncome: true, overLimit: true)
        #expect(lines == [.spent, .budget, .income, .balance, .overLimit, .progress])
        #expect(ExpenseOverviewCard.blocks(lines) == [.amounts([.spent, .budget]), .amounts([.income, .balance]), .overLimit, .progress])
        #expect(ExpenseOverviewCard.blocks([.spent, .progress, .budget]) == [.amounts([.spent]), .progress, .amounts([.budget])])
    }
}
