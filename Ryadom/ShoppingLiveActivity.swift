import ActivityKit
import Foundation
import UIKit

@MainActor
enum ShoppingLiveActivity {
    private typealias ShoppingActivity = Activity<ShoppingActivityAttributes>
    private typealias Content = ShoppingActivityAttributes.ContentState

    /// Live Activities are an iPhone feature; iPad hides «Показать на экране блокировки».
    static var isSupported: Bool { UIDevice.current.userInterfaceIdiom == .phone }

    static var visibleListID: UUID? {
        guard let activity = ShoppingActivity.activities.first(where: { $0.activityState == .active || $0.activityState == .stale }) else { return nil }
        return UUID(uuidString: activity.attributes.listID)
    }

    static func show(_ list: ShoppingList) async throws {
        let id = list.id.uuidString
        if let current = ShoppingActivity.activities.first(where: { $0.attributes.listID == id && $0.activityState == .active }) {
            await update(current, with: list)
            return
        }
        let activity = try ShoppingActivity.request(attributes: .init(listID: id), content: content(for: list), pushType: nil)
        for previous in ShoppingActivity.activities where previous.id != activity.id {
            await previous.end(nil, dismissalPolicy: .immediate)
        }
    }

    static func hide(_ id: UUID) async {
        for activity in ShoppingActivity.activities where activity.attributes.listID == id.uuidString {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }

    static func refresh(using store: FamilyStore) async {
        // A list on the Lock Screen follows the family's active list once someone has chosen one.
        if store.data.activeList != nil, let active = store.activeShoppingList,
           let shown = visibleListID, shown != active.id, (try? await show(active)) != nil {
            return
        }
        for activity in ShoppingActivity.activities where activity.activityState == .active || activity.activityState == .stale {
            guard let id = UUID(uuidString: activity.attributes.listID), let list = store.list(id) else {
                await activity.end(nil, dismissalPolicy: .immediate)
                continue
            }
            await update(activity, with: list)
        }
    }

    private static func update(_ activity: ShoppingActivity, with list: ShoppingList) async {
        let next = content(for: list)
        if activity.content.state != next.state { await activity.update(next) }
    }

    private static func content(for list: ShoppingList) -> ActivityContent<Content> {
        ActivityContent(
            state: .init(
                name: String(decoding: AmountPrivacy.outside(list.name).utf8.prefix(180), as: UTF8.self),
                remaining: list.remaining,
                symbol: list.displayIcon
            ),
            staleDate: nil
        )
    }
}
