import SwiftUI

struct AccountBalancesCard: View {
    @Environment(\.appDesign) private var design
    @Environment(\.appPalette) private var palette
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.scenePhase) private var scenePhase
    @Environment(FamilyStore.self) private var store
    let openHistory: (FinanceAccount) -> Void

    var body: some View {
        let primary = store.primaryAccount?.id
        let accounts = store.activeAccounts.sorted { ($0.id != primary ? 1 : 0, $0.title, $0.id.uuidString)
            < ($1.id != primary ? 1 : 0, $1.title, $1.id.uuidString) }
        let balances = store.accountBalances()
        TimelineView(.everyMinute) { context in
            let total = AccountBalanceSummary(accounts: accounts, amounts: balances.amounts, currency: store.currency,
                                              now: context.date, rates: store.exchangeRates)
            VStack(alignment: .leading, spacing: 9) {
                Text("Остатки по счетам")
                    .font(.title3.weight(design.headingWeight))
                    .headingTypeSize()
                    .accessibilityAddTraits(.isHeader)
                totalRow(total)
                if balances.unresolvedTransfers > 0 {
                    Text("Переводы, не учтённые в остатках: \(balances.unresolvedTransfers)")
                        .font(.caption)
                        .foregroundStyle(palette.muted)
                }
                VStack(spacing: 0) {
                    ForEach(accounts) { account in
                        Divider()
                        row(account, cents: balances.amounts[account.id], primary: account.id == primary)
                    }
                }
            }
            .padding(.horizontal, 17)
            .padding(.top, 16)
            .padding(.bottom, 7)
            .modifier(Card())
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("finance-account-balances")
            .task(id: scenePhase == .active ? total.request : nil) {
                if scenePhase == .active, let request = total.request { await store.fetchAccountBalanceRates(request) }
            }
        }
        .task(id: scenePhase == .active ? balances.rateDays : []) {
            if scenePhase == .active { await store.fetchMissingRates(for: balances.rateDays) }
        }
    }

    private func totalRow(_ total: AccountBalanceSummary) -> some View {
        let layout = dynamicTypeSize.stack(spacing: 5, rowAlignment: .firstTextBaseline)
        return layout {
            VStack(alignment: .leading, spacing: 3) {
                Text("Всего в \(store.currency.rawValue)").font(.subheadline)
                if let date = total.rateDate {
                    let day = date.formatted(.dateTime.day().month(.abbreviated).locale(appLocale))
                    Text("Курс на \(day)").font(.caption).foregroundStyle(palette.muted)
                }
            }
            if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: 4) }
            amount(total.cents, currency: store.currency, approximate: total.rateDate != nil)
                .font(.headline)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("finance-account-total")
    }

    private func row(_ account: FinanceAccount, cents: Int64?, primary: Bool) -> some View {
        let layout = dynamicTypeSize.stack(spacing: 7)
        return Button {
            openHistory(account)
        } label: {
            layout {
                SymbolTile(symbol: account.kind.icon, color: palette.mint, size: 31)
                    .hiddenAtAccessibilitySizes()
                VStack(alignment: .leading, spacing: 2) {
                    Text(account.title).font(.subheadline.weight(.semibold))
                    if primary { Text("Основной").font(.caption).foregroundStyle(palette.muted) }
                }
                .multilineTextAlignment(.leading)
                if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: 4) }
                amount(cents, currency: account.currency).font(.subheadline.weight(.medium))
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(palette.muted)
                    .hiddenAtAccessibilitySizes()
                    .accessibilityHidden(true)
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .padding(.vertical, 7)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Показывает историю счёта")
        .accessibilityIdentifier("finance-account-row")
    }

    @ViewBuilder
    private func amount(_ cents: Int64?, currency: Currency, approximate: Bool = false) -> some View {
        if let cents {
            Text(verbatim: (approximate ? "≈ " : "") + money(cents, in: currency))
                .monospacedDigit()
                .amountOnOneLine()
        } else {
            Text("Ожидает курс").foregroundStyle(palette.muted)
        }
    }
}
