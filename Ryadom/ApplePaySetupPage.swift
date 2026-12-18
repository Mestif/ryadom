import SwiftUI

struct ApplePaySetupPage: View {
    @Environment(\.appPalette) private var palette
    @Environment(\.openURL) private var openURL
    @Environment(FamilyStore.self) private var store
    @AppStorage(FamilyStore.lastWalletPaymentKey) private var lastPayment: Double = 0
    @AppStorage(FamilyStore.lastWalletFailureKey) private var lastFailure = ""
    @AppStorage(FamilyStore.lastWalletFailureAtKey) private var lastFailureAt: Double = 0
    @State private var showInbox = false
    @State private var showSteps = false

    private var connected: Bool { lastPayment > 0 }
    private var recent: [IncomingPayment] { Array(store.inbox.sorted { $0.date > $1.date }.prefix(3)) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if !lastFailure.isEmpty { failure }
                if connected {
                    status
                    recentPayments
                    if !store.inbox.isEmpty { inboxButton }
                    DisclosureGroup("Как настроить ещё раз", isExpanded: $showSteps) {
                        steps.padding(.top, 10)
                        openShortcuts
                    }
                    .tint(palette.action)
                } else {
                    intro
                    steps
                    status
                    openShortcuts
                }
            }
            .padding(18)
            .frame(maxWidth: 560, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .center)
        }
        .background(palette.paper.ignoresSafeArea())
        .foregroundStyle(palette.ink)
        .navigationTitle("Apple Pay")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showInbox) { InboxPage() }
    }

    private var intro: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Платежи сами во входящих").font(.headline)
            Text("После оплаты картой из Wallet «Рядом» получит сумму, валюту и магазин. Вы только подтверждаете.")
                .font(.subheadline)
                .opacity(0.85)
        }
        .foregroundStyle(.white)
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(Card(color: palette.hero, border: false))
    }

    /// Shows what Shortcuts passed on the last run «Рядом» could not read. A test run with ▶ has no payment and lands here too.
    private var failure: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label {
                Text("Последний запуск не удался").font(.subheadline.weight(.semibold))
            } icon: {
                Circle().fill(Color.red).frame(width: 10, height: 10)
            }
            Text(Date(timeIntervalSince1970: lastFailureAt).formatted(date: .abbreviated, time: .shortened))
            Text(lastFailure).textSelection(.enabled)
            Text("Запуск кнопкой ▶ в «Командах» не передаёт платёж, это нормально. Проверяйте настоящей оплатой.")
        }
        .font(.footnote)
        .foregroundStyle(palette.muted)
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(Card())
        .accessibilityIdentifier("apple-pay-failure")
    }

    private var steps: some View {
        VStack(alignment: .leading, spacing: 0) {
            step(1, "В «Командах» откройте «Автоматизация» и нажмите «+».")
            Divider()
            step(2, "Выберите «Wallet» → «При поднесении карты к считывателю» и отметьте свои карты.")
            Divider()
            step(3, "Оставьте включённым переключатель «Автоматизация», чтобы команда запускалась сама.")
            Divider()
            step(4, "Добавьте действие «Рядом» → «Добавить платёж на проверку». В «Сумме» выберите переменную «Транзакция» → «Сумма в валюте», в «Продавце» — «Транзакция» → «Продавец». Валюту и дату оставьте пустыми.")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 4)
        .modifier(Card())
    }

    private func step(_ number: Int, _ text: LocalizedStringKey) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(number, format: .number)
                .font(.footnote.weight(.bold))
                .frame(width: 24, height: 24)
                .background(palette.mint, in: Circle())
                .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + 5 }
            Text(text).font(.subheadline)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 10)
    }

    private var status: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label {
                Text(connected ? "Подключено" : "Ещё не сработало").font(.subheadline.weight(.semibold))
            } icon: {
                Circle().fill(connected ? Color.green : Color.orange).frame(width: 10, height: 10)
            }
            Group {
                if connected {
                    Text("Последний платёж: \(Date(timeIntervalSince1970: lastPayment).formatted(date: .abbreviated, time: .shortened))")
                } else {
                    Text("Оплатите что-нибудь картой — платёж появится здесь.")
                }
            }
            .font(.footnote)
            .foregroundStyle(palette.muted)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(Card())
        .accessibilityIdentifier("apple-pay-status")
    }

    @ViewBuilder private var recentPayments: some View {
        if recent.isEmpty {
            Text("Все платежи разобраны.")
                .font(.subheadline)
                .foregroundStyle(palette.muted)
        } else {
            VStack(spacing: 0) {
                ForEach(recent) { payment in
                    HStack {
                        Text(payment.merchant).lineLimit(1)
                        Spacer()
                        Text(money(payment.cents, in: payment.currency)).fontWeight(.semibold)
                    }
                    .font(.subheadline)
                    .padding(.vertical, 10)
                    if payment.id != recent.last?.id { Divider() }
                }
            }
            .padding(.horizontal, 14)
            .modifier(Card())
        }
    }

    private var inboxButton: some View {
        Button { showInbox = true } label: {
            Text("Входящие · \(store.inbox.count)")
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 13)
                .background(palette.heroAccent, in: RoundedRectangle(cornerRadius: 14))
                .foregroundStyle(palette.onHeroAccent)
        }
        .buttonStyle(.plain)
    }

    private var openShortcuts: some View {
        Button {
            if let url = URL(string: "shortcuts://") { openURL(url) }
        } label: {
            Text("Открыть «Команды»")
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 13)
                .background(palette.heroAccent, in: RoundedRectangle(cornerRadius: 14))
                .foregroundStyle(palette.onHeroAccent)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("open-shortcuts")
    }
}
