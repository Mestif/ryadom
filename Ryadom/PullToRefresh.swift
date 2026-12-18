import SwiftUI

/// «Потянуть вниз — обновить» on «Сегодня», «Финансах», «Напоминаниях» and «Списках».
struct FamilyRefresh: ViewModifier {
    @Environment(FamilyStore.self) private var store
    @Environment(FamilySyncCoordinator.self) private var synchronization
    @State private var refreshes = 0

    func body(content: Content) -> some View {
        content
            .refreshable {
                await synchronization.refresh(store)
                refreshes += 1
            }
            .sensoryFeedback(.impact(weight: .light), trigger: refreshes)
    }
}

extension View {
    func familyRefresh() -> some View { modifier(FamilyRefresh()) }
}

/// A quiet line at the top of the page when the last pull to refresh could not reach the family folder. No alert.
struct SyncRefreshNote: View {
    @Environment(FamilySyncCoordinator.self) private var synchronization
    @Environment(\.appPalette) private var palette

    var body: some View {
        if let problem = synchronization.refreshProblem {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Image(systemName: "arrow.triangle.2.circlepath")
                    .accessibilityHidden(true)
                    .hiddenAtAccessibilitySizes()
                Text(problem)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .font(.footnote)
            .foregroundStyle(palette.muted)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("sync-refresh-problem")
        }
    }
}
