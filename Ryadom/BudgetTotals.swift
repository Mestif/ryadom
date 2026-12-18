struct BudgetTotals {
    typealias ConvertedEntry = (entry: LedgerEntry, cents: Int64?)

    let expenses: [ConvertedEntry]
    let spent: Int64
    let received: Int64
    let pendingExpenses: [LedgerEntry]
    let pendingIncome: [LedgerEntry]

    init(expenses: [ConvertedEntry], income: [ConvertedEntry]) {
        self.expenses = expenses
        spent = expenses.compactMap(\.cents).reduce(0, +)
        received = income.compactMap(\.cents).reduce(0, +)
        pendingExpenses = expenses.filter { $0.cents == nil }.map(\.entry)
        pendingIncome = income.filter { $0.cents == nil }.map(\.entry)
    }

    var pending: [LedgerEntry] { pendingExpenses + pendingIncome }
    var balance: Int64? { pendingExpenses.isEmpty && pendingIncome.isEmpty ? received - spent : nil }

    func remaining(budget: Int64) -> Int64? {
        pendingExpenses.isEmpty ? budget - spent : nil
    }
}
