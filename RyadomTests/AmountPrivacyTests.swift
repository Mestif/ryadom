import Foundation
import Testing
@testable import Ryadom

/// «Скрывать суммы» hides money written with a currency and leaves other numbers alone.
struct AmountPrivacyTests {
    @Test func hidesAmountsWithACurrency() {
        #expect(AmountPrivacy.masked("Оплатить интернет 35 BYN") == "Оплатить интернет ••• BYN")
        #expect(AmountPrivacy.masked("Кредит 1 250,50 руб.") == "Кредит ••• руб.")
        #expect(AmountPrivacy.masked("Вернуть 20р") == "Вернуть •••р")
        #expect(AmountPrivacy.masked("Netflix $12.99 и 9 €") == "Netflix $••• и ••• €")
        #expect(AmountPrivacy.masked("USD 1,200.00") == "USD •••")
        #expect(AmountPrivacy.masked("Подарок 50 евро, 3 000 рублей") == "Подарок ••• евро, ••• рублей")
        #expect(AmountPrivacy.masked("Коммуналка 84,10 Br") == "Коммуналка ••• Br")
    }

    @Test func keepsOtherNumbers() {
        for text in ["Молоко 2 шт", "Врач в 15:30", "Купить 5 рулонов", "Код 1234", "Брат 3 раза", "Дом 12 к. 2"] {
            #expect(AmountPrivacy.masked(text) == text)
        }
    }
}
