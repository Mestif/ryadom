import AppIntents
import SwiftUI
import WidgetKit

@main
struct RyadomWidgets: WidgetBundle {
    var body: some Widget {
        ShoppingWidget()
        ShoppingListWidget()
        BudgetWidget()
        RemindersWidget()
        if #available(iOS 18.0, *) { ExpenseControl() }
    }
}

@available(iOS 18.0, *)
struct ExpenseControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "RyadomOpenExpense") {
            ControlWidgetButton(action: OpenExpenseIntent()) {
                Label("Расход", systemImage: "plus")
            }
        }
        .displayName("Расход")
        .description("Открывает ввод нового расхода.")
    }
}

private struct ShoppingEntry: TimelineEntry {
    let date = Date()
    let list: QuickJournal.Shopping?
}

private struct ShoppingProvider: TimelineProvider {
    func placeholder(in context: Context) -> ShoppingEntry {
        ShoppingEntry(list: .init(id: UUID(), name: String(localized: "Покупки"), icon: "basket", items: [
            .init(id: UUID(), name: String(localized: "Молоко")),
            .init(id: UUID(), name: String(localized: "Хлеб"))
        ]))
    }

    func getSnapshot(in context: Context, completion: @escaping (ShoppingEntry) -> Void) {
        completion(context.isPreview ? placeholder(in: context) : current())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<ShoppingEntry>) -> Void) {
        completion(Timeline(entries: [current()], policy: .never))
    }

    private func current() -> ShoppingEntry {
        let commands = QuickJournal.commands()
        let lists = (QuickJournal.snapshot() ?? []).map { snapshot in
            var list = snapshot
            for (_, command) in commands {
                if case .check(let listID, let itemID) = command.edit, listID == list.id {
                    list.items.removeAll { $0.id == itemID }
                }
            }
            return list
        }
        return ShoppingEntry(list: lists.first { !$0.items.isEmpty } ?? lists.first)
    }
}

struct ShoppingListWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: QuickJournal.widgetKind, provider: ShoppingProvider()) { entry in
            VStack(alignment: .leading, spacing: 5) {
                if let list = entry.list {
                    Label(AmountPrivacy.outside(list.name), systemImage: list.icon).font(.headline).lineLimit(1)
                    if list.items.isEmpty {
                        Text("Всё куплено").font(.subheadline)
                    } else {
                        Text("Осталось: \(list.items.count)").font(.caption).foregroundStyle(.secondary)
                        ForEach(list.items.prefix(2)) { item in
                            Button(intent: CheckShoppingItemIntent(listID: list.id, itemID: item.id)) {
                                Label(AmountPrivacy.outside(item.name), systemImage: "circle")
                                    .font(.subheadline)
                                    .lineLimit(1)
                                    .frame(maxWidth: .infinity, minHeight: 26, alignment: .leading)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                } else {
                    Label("Покупки", systemImage: "basket").font(.headline)
                    Text("Откройте список в «Рядом».").font(.caption)
                }
                Spacer(minLength: 0)
            }
            .foregroundStyle(Color(red: 0.10, green: 0.21, blue: 0.17))
            .containerBackground(for: .widget) { Color(red: 0.95, green: 0.94, blue: 0.90) }
            .widgetURL(entry.list.flatMap { ShoppingActivityAttributes(listID: $0.id.uuidString).openURL })
        }
        .configurationDisplayName("Покупки")
        .description("Отмечайте покупки на экране «Домой».")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}
