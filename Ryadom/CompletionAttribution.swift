import SwiftUI

enum CompletionAttribution {
    static let enabledKey = "ryadom.showCompletionAttribution"
}

struct ReminderCompletionLabel: View {
    @Environment(FamilyStore.self) private var store
    @Environment(\.appPalette) private var palette
    @AppStorage(CompletionAttribution.enabledKey) private var showsAttribution = true
    let date: Date
    let memberID: UUID?

    var body: some View {
        label
            .font(.caption)
            .foregroundStyle(palette.muted)
            .accessibilityIdentifier("reminder-completion")
    }

    private var label: Text {
        guard showsAttribution else { return Text("Выполнено") }
        let time = clock(date)
        if let name = store.authorName(memberID) {
            return Text("Выполнено · \(name), \(time)")
        }
        return Text("Выполнено · \(time)")
    }
}
