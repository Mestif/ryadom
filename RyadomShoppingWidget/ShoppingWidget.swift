import ActivityKit
import SwiftUI
import WidgetKit

struct ShoppingWidget: Widget {
    private let accent = Color(red: 0.68, green: 0.93, blue: 0.79)

    var body: some WidgetConfiguration {
        ActivityConfiguration(for: ShoppingActivityAttributes.self) { context in
            card(context.state)
                .padding(14)
                .activityBackgroundTint(Color(red: 0.07, green: 0.16, blue: 0.13))
                .activitySystemActionForegroundColor(.white)
                .foregroundStyle(.white)
                .widgetURL(context.attributes.openURL)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.bottom) {
                    card(context.state)
                }
            } compactLeading: {
                Image(systemName: context.state.symbol ?? "basket").foregroundStyle(accent)
            } compactTrailing: {
                Text(context.state.remaining.formatted()).monospacedDigit()
            } minimal: {
                Image(systemName: context.state.symbol ?? "basket").foregroundStyle(accent)
            }
            .widgetURL(context.attributes.openURL)
        }
    }

    private func card(_ state: ShoppingActivityAttributes.ContentState) -> some View {
        HStack(spacing: 12) {
            Image(systemName: state.symbol ?? "basket")
                .font(.title3.weight(.semibold))
                .foregroundStyle(accent)
                .frame(width: 44, height: 44)
                .background(accent.opacity(0.13), in: RoundedRectangle(cornerRadius: 13))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(state.name).font(.headline).lineLimit(1)
                Text("Открыть список")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(accent)
            }
            Spacer(minLength: 4)
            Image(systemName: "chevron.right")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(accent)
                .accessibilityHidden(true)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}
