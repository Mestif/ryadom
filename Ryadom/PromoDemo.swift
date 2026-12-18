#if DEBUG
import SwiftUI
import UIKit

/// Debug-only demo for the promo videos: `-ryadom-ui-testing -ryadom-demo [-demoDate 2026-12-17]`.
/// It rides on the UI-testing store (own defaults suite and a temporary journal, never the working data),
/// but uses the fixed suite `ryadom.demo`, wiped on every launch, seeds `FamilyData.promo` and keeps animations on.
enum PromoDemo {
    static let suiteName = "ryadom.demo"

    static func isOn(_ arguments: [String] = ProcessInfo.processInfo.arguments) -> Bool {
        arguments.contains("-ryadom-ui-testing") && arguments.contains("-ryadom-demo")
    }

    /// The day the data is built around: `-demoDate yyyy-MM-dd` at 9:41, the time in the status bar; otherwise now.
    static func day(_ arguments: [String] = ProcessInfo.processInfo.arguments) -> Date {
        guard let index = arguments.firstIndex(of: "-demoDate"), arguments.indices.contains(index + 1) else { return .now }
        let parts = arguments[index + 1].split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return .now }
        return Calendar.current.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: 9, minute: 41)) ?? .now
    }

    /// A clean suite and journal file for this launch.
    static func freshStorage(defaults standard: UserDefaults = .standard) -> (UserDefaults, URL) {
        standard.removePersistentDomain(forName: suiteName)
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(suiteName, isDirectory: true)
        try? FileManager.default.removeItem(at: folder)
        return (UserDefaults(suiteName: suiteName) ?? standard, folder.appendingPathComponent("journal.json"))
    }
}

extension PromoDemo {
    /// `-ryadom-demo-banner <seconds>`: a reminder saved in the form fires after this many seconds instead of
    /// 15 minutes or more before its event, so the real banner fits in the recording. Title, text, buttons
    /// and thread are the app's own; only the time moves.
    static var bannerDelay: TimeInterval? {
        let arguments = ProcessInfo.processInfo.arguments
        guard isOn(arguments), let index = arguments.firstIndex(of: "-ryadom-demo-banner"),
              arguments.indices.contains(index + 1) else { return nil }
        return Double(arguments[index + 1])
    }

    /// Its own identifier, so the app's reconciliation leaves it alone while it keeps the real one at its time.
    static let soonPrefix = "promo-soon-"

    static func soon(_ reminder: JournalReminder, after delay: TimeInterval) -> JournalReminder {
        let date = Date.now.addingTimeInterval(delay)
        return JournalReminder(id: soonPrefix + reminder.id, date: date, title: reminder.title, body: reminder.body,
                               event: reminder.event, occurrence: reminder.occurrence)
    }

    static var myName: String { text("Аня") }
    static var partnerName: String { text("Миша") }
    /// The demo data in the device language: the same journal with invented names that are natural in English and
    /// Spanish. Amounts, dates and the currency stay as in the Russian demo.
    static func text(_ russian: String, language: String? = Bundle.main.preferredLocalizations.first) -> String {
        switch language {
        case "en": translations[russian]?.en ?? russian
        case "es": translations[russian]?.es ?? russian
        default: russian
        }
    }

    /// The main currency of the demo journal: US dollars in English, euros in Spanish, Belarusian rubles otherwise.
    /// Set the way the app's own currency setting does; amounts stay the same, the app formats them as usual.
    static func currency(language: String? = Bundle.main.preferredLocalizations.first) -> Currency {
        switch language {
        case "en": .usd
        case "es": .eur
        default: .byn
        }
    }

    static let translations: [String: (en: String, es: String)] = [
        "Аня": ("Emma", "Lucía"),
        "Миша": ("Ben", "Diego"),
        "Рынок у дома": ("Farmers market", "Mercado del barrio"),
        "Пекарня": ("Bakery", "Panadería"),
        "Аптека": ("Pharmacy", "Farmacia"),
        "Зарплата": ("Salary", "Nómina"),
        "Такси до вокзала": ("Taxi to the station", "Taxi a la estación"),
        "Подарок для мамы": ("Gift for Mom", "Regalo para mamá"),
        "Лампы и мелочи для дома": ("Lamps and bits for home", "Lámparas y cosas para casa"),
        "Продукты на неделю": ("Weekly groceries", "Compra de la semana"),
        "Ремонт зонта": ("Umbrella repair", "Arreglo del paraguas"),
        "Коммунальные платежи": ("Utility bills", "Luz, agua y gas"),
        "Подписка на музыку": ("Music subscription", "Suscripción de música"),
        "Кружок рисования": ("Art class", "Clase de dibujo"),
        "Стоматолог": ("Dentist", "Dentista"),
        "Проездной": ("Transit pass", "Abono de transporte"),
        "Пекарня «Колосок»": ("Golden Crust Bakery", "Panadería La Espiga"),
        "Городское такси": ("City Cab", "Taxi Ciudad"),
        "Книжный магазин": ("Corner Bookshop", "Librería del Centro"),
        "Пример · Apple Pay": ("Example · Apple Pay", "Ejemplo · Apple Pay"),
        "Пример · SMS банка": ("Example · Bank SMS", "Ejemplo · SMS del banco"),
        "Родительское собрание": ("Parent-teacher meeting", "Reunión de padres"),
        "Бассейн": ("Swimming", "Natación"),
        "Приём у педиатра": ("Pediatrician visit", "Cita con el pediatra"),
        "Ярмарка на площади": ("Fair in the square", "Mercadillo en la plaza"),
        "Обед у бабушки": ("Lunch at Grandma’s", "Comida en casa de la abuela"),
        "Продукты": ("Groceries", "Compra"),
        "Молоко": ("Milk", "Leche"),
        "Яблоки": ("Apples", "Manzanas"),
        "Хлеб": ("Bread", "Pan"),
        "Чай": ("Tea", "Té"),
        "Для дома": ("For the home", "Para casa"),
        "Лампочки": ("Light bulbs", "Bombillas"),
        "Губки": ("Sponges", "Esponjas"),
        "Батарейки": ("Batteries", "Pilas"),
        "Подарки": ("Gifts", "Regalos"),
        "Книга для Ани": ("Book for Emma", "Libro para Lucía"),
        "Шарф": ("Scarf", "Bufanda"),
        "Открытки": ("Cards", "Postales")
    ]

    static let myID = UUID(uuidString: "0A0A0A0A-0000-4000-8000-00000000A001")!
    static let partnerID = UUID(uuidString: "0A0A0A0A-0000-4000-8000-00000000B002")!

    /// `-ryadom-demo-relay <file> -ryadom-demo-relay-role send|receive`: the «общие списки» scene with two phones.
    /// The sending phone appends every item it checks to a file on the Mac; the receiving phone reads the file and
    /// marks the same item as checked by the partner, as a merge from the family folder would. Each arrival is
    /// logged for the video. The real family-folder sync cannot run between two simulators (the folder must be
    /// picked in Files), so this demo relay stands in for the transport only.
    @MainActor static func startRelay(in store: FamilyStore, arguments: [String] = ProcessInfo.processInfo.arguments) {
        guard let index = arguments.firstIndex(of: "-ryadom-demo-relay"), arguments.indices.contains(index + 1),
              let roleIndex = arguments.firstIndex(of: "-ryadom-demo-relay-role"), arguments.indices.contains(roleIndex + 1)
        else { return }
        let file = URL(fileURLWithPath: arguments[index + 1])
        let sending = arguments[roleIndex + 1] == "send"
        let partner = FamilyMember(id: partnerID, name: partnerName)
        Task { @MainActor in
            var known = Set(store.lists.flatMap(\.items).filter(\.isChecked).map(\.name))
            var handled = 0
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(100))
                if sending {
                    let checked = Set(store.lists.flatMap(\.items).filter(\.isChecked).map(\.name))
                    for name in checked.subtracting(known).sorted() {
                        if let handle = try? FileHandle(forWritingTo: file) {
                            handle.seekToEndOfFile()
                            handle.write(Data((name + "\n").utf8))
                            try? handle.close()
                        }
                    }
                    known = checked
                    continue
                }
                let names = ((try? String(contentsOf: file, encoding: .utf8)) ?? "").split(separator: "\n").map(String.init)
                guard names.count > handled else { continue }
                for name in names[handled...] {
                    try? await Task.sleep(for: .milliseconds(450))
                    guard let list = store.lists.firstIndex(where: { $0.items.contains { $0.name == name && !$0.isChecked } }),
                          let item = store.lists[list].items.firstIndex(where: { $0.name == name }) else { continue }
                    TouchLog.append(["kind": "remote", "t": Date().timeIntervalSince1970, "name": name])
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.72)) {
                        store.update { $0.lists[list].items[item].setChecked(at: .now, by: partner.id) }
                    }
                }
                handled = names.count
            }
        }
    }

    /// `-ryadom-demo-tab lists`: the tab the demo opens on (`today`, `expenses`, `calendar`, `lists`).
    static var initialTab: String? {
        let arguments = ProcessInfo.processInfo.arguments
        guard isOn(arguments), let index = arguments.firstIndex(of: "-ryadom-demo-tab"), arguments.indices.contains(index + 1) else { return nil }
        return arguments[index + 1]
    }
}

/// Demo-only touch log for the promo videos (`-ryadom-demo-touches`): every touch on the app window goes to
/// `tmp/promo-touches.jsonl` in the app container, with wall-clock time and coordinates normalized to the window.
/// The recogniser never cancels or delays a touch.
enum TouchLog {
    static let fileURL = FileManager.default.temporaryDirectory.appendingPathComponent("promo-touches.jsonl")
    @MainActor private static var attached = false

    @MainActor static func startIfNeeded(arguments: [String] = ProcessInfo.processInfo.arguments) {
        guard arguments.contains("-ryadom-demo-touches") else { return }
        try? FileManager.default.removeItem(at: fileURL)
        FileManager.default.createFile(atPath: fileURL.path, contents: nil)
        NotificationCenter.default.addObserver(forName: UIWindow.didBecomeKeyNotification, object: nil, queue: .main) { note in
            MainActor.assumeIsolated {
                guard !attached, let window = note.object as? UIWindow else { return }
                attached = true
                window.addGestureRecognizer(Recorder())
            }
        }
    }

    static func append(_ fields: [String: Any]) {
        guard PromoDemo.isOn(), var line = try? JSONSerialization.data(withJSONObject: fields, options: [.sortedKeys]),
              let handle = try? FileHandle(forWritingTo: fileURL) else { return }
        line.append(0x0A)
        handle.seekToEndOfFile()
        handle.write(line)
        try? handle.close()
    }

    private final class Recorder: UIGestureRecognizer, UIGestureRecognizerDelegate {
        private var began: (time: TimeInterval, point: CGPoint)?

        init() {
            super.init(target: nil, action: nil)
            cancelsTouchesInView = false
            delaysTouchesBegan = false
            delaysTouchesEnded = false
            delegate = self
        }

        func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }

        private func normalized(_ touch: UITouch) -> CGPoint {
            guard let window = view else { return .zero }
            let point = touch.location(in: window)
            return CGPoint(x: point.x / window.bounds.width, y: point.y / window.bounds.height)
        }

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
            if let touch = touches.first { began = (Date().timeIntervalSince1970, normalized(touch)) }
        }

        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
            if let began, let touch = touches.first {
                let end = normalized(touch)
                TouchLog.append(["kind": "touch", "t": began.time, "x": began.point.x, "y": began.point.y,
                                 "endT": Date().timeIntervalSince1970, "endX": end.x, "endY": end.y])
            }
            began = nil
            state = .failed
        }

        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
            touchesEnded(touches, with: event)
        }
    }
}

extension FamilyData {
    /// Rich invented data: every category, income, three payments to review, a busy week and three lists.
    static func promo(now: Date) -> Self {
        let calendar = Calendar.current
        let morning = calendar.startOfDay(for: now)
        let month = calendar.dateInterval(of: .month, for: now)?.start ?? morning
        func ago(_ days: Int, hour: Double = 12) -> Date {
            let day = calendar.date(byAdding: .day, value: -days, to: morning) ?? morning
            return min(now, max(month, day.addingTimeInterval(hour * 3600)))
        }
        func on(_ days: Int, _ hour: Double) -> Date {
            (calendar.date(byAdding: .day, value: days, to: morning) ?? morning).addingTimeInterval(hour * 3600)
        }
        func expense(_ cents: Int64, _ category: Category, _ date: Date, _ note: String) -> LedgerEntry {
            LedgerEntry(cents: cents, categoryID: category.rawValue, date: date, note: note)
        }
        let me = FamilyMember(id: PromoDemo.myID, name: PromoDemo.myName)
        let partner = FamilyMember(id: PromoDemo.partnerID, name: PromoDemo.partnerName)
        var data = FamilyData(
            entries: [
                expense(4680, .groceries, ago(0, hour: 8.5), PromoDemo.text("Рынок у дома")),
                expense(980, .groceries, ago(1, hour: 8), PromoDemo.text("Пекарня")),
                expense(2735, .health, ago(1, hour: 19), PromoDemo.text("Аптека")),
                LedgerEntry(cents: 245_000, kind: .income, categoryID: Category.other.rawValue, date: ago(2, hour: 10), note: PromoDemo.text("Зарплата")),
                expense(1420, .transport, ago(2, hour: 21), PromoDemo.text("Такси до вокзала")),
                expense(8500, .family, ago(3), PromoDemo.text("Подарок для мамы")),
                expense(3890, .home, ago(4), PromoDemo.text("Лампы и мелочи для дома")),
                expense(13260, .groceries, ago(5), PromoDemo.text("Продукты на неделю")),
                expense(1500, .other, ago(6), PromoDemo.text("Ремонт зонта")),
                expense(18240, .home, ago(7), PromoDemo.text("Коммунальные платежи")),
                expense(999, .other, ago(9), PromoDemo.text("Подписка на музыку")),
                expense(6000, .family, ago(10), PromoDemo.text("Кружок рисования")),
                expense(12000, .health, ago(12), PromoDemo.text("Стоматолог")),
                expense(5500, .transport, ago(16), PromoDemo.text("Проездной"))
            ],
            inbox: [
                .init(merchant: PromoDemo.text("Пекарня «Колосок»"), cents: 840, date: now.addingTimeInterval(-40 * 60), source: PromoDemo.text("Пример · Apple Pay"), suggestion: .groceries),
                .init(merchant: PromoDemo.text("Городское такси"), cents: 1260, date: ago(1, hour: 22), source: PromoDemo.text("Пример · SMS банка"), suggestion: .transport),
                .init(merchant: PromoDemo.text("Книжный магазин"), cents: 2490, date: ago(2, hour: 17), source: PromoDemo.text("Пример · Apple Pay"), suggestion: .other)
            ],
            events: [
                .init(title: PromoDemo.text("Родительское собрание"), date: on(-2, 19), person: me.name, memberID: me.id),
                .init(title: PromoDemo.text("Бассейн"), date: on(0, 18.5), person: partner.name, reminderMinutes: 60, memberID: partner.id),
                .init(title: PromoDemo.text("Приём у педиатра"), date: on(1, 16.5), person: "Вся семья", reminderMinutes: 60),
                .init(title: PromoDemo.text("Ярмарка на площади"), date: on(2, 11), person: "Вся семья"),
                .init(title: PromoDemo.text("Обед у бабушки"), date: on(3, 14), person: "Вся семья")
            ],
            lists: [
                .init(name: PromoDemo.text("Продукты"), icon: "basket", items: [.init(name: PromoDemo.text("Молоко")), .init(name: PromoDemo.text("Яблоки")), .init(name: PromoDemo.text("Хлеб")), .init(name: PromoDemo.text("Чай"), isChecked: true)]),
                .init(name: PromoDemo.text("Для дома"), icon: "house", items: [.init(name: PromoDemo.text("Лампочки")), .init(name: PromoDemo.text("Губки")), .init(name: PromoDemo.text("Батарейки"), isChecked: true)]),
                .init(name: PromoDemo.text("Подарки"), icon: "gift", items: [.init(name: PromoDemo.text("Книга для Ани")), .init(name: PromoDemo.text("Шарф")), .init(name: PromoDemo.text("Открытки"))])
            ]
        )
        data.members = [me, partner]
        let currency = PromoDemo.currency()
        if currency != .byn {
            data.currency = currency
            for index in data.entries.indices { data.entries[index].currency = currency }
            for index in data.inbox.indices { data.inbox[index].paymentCurrency = currency }
        }
        // «Бюджет по категориям» (shown with `-ryadom.categoryBudgets YES`): what is left in each category.
        data.categoryLimits = [(Category.groceries, 25_000), (.home, 30_000), (.health, 20_000), (.family, 20_000), (.transport, 10_000)]
            .map { CategoryLimit(categoryID: $0.0.rawValue, currency: currency.rawValue, cents: $0.1) }
        return data
    }
}
#endif

/// Widgets are not fed during UI tests; the promo demo (`-ryadom-demo-widgets`, debug builds only) feeds them
/// so the home-screen scene shows the real widgets with the demo journal.
enum PromoWidgets {
    static let on: Bool = {
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        return PromoDemo.isOn(arguments) && arguments.contains("-ryadom-demo-widgets")
        #else
        return false
        #endif
    }()
}
