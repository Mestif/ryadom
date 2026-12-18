import Observation
import SwiftUI

/// A light tap on the result of a key action: a saved operation, a ticked item, a done reminder, a deletion and its undo,
/// a chosen category or period. Never on scrolling, typing or navigation.
/// Played by one `.sensoryFeedback` at the root of the app, so every screen and sheet shares it; «Вибрация при действиях»
/// in Settings turns it off on this phone, and the system switch for vibration is respected by iOS itself.
enum HapticKind: String, Equatable {
    /// Saved expense, income or transfer; a reminder done.
    case success
    /// Ticking or unticking an item, «Отменить», a category in the form, the period on «Финансы».
    case selection
    /// A deletion that shows «Отменить».
    case impact

    var feedback: SensoryFeedback {
        switch self {
        case .success: .success
        case .selection: .selection
        case .impact: .impact(weight: .light)
        }
    }
}

@MainActor @Observable
final class Haptics {
    static let shared = Haptics()
    init() {}
    nonisolated static let enabledKey = "ryadom.haptics"

    struct Pulse: Equatable {
        var kind: HapticKind
        var count: Int
    }

    /// The latest tap; `count` grows with every one, so the same kind twice still plays twice.
    private(set) var pulse = Pulse(kind: .selection, count: 0)

    /// On unless switched off in Settings.
    nonisolated static func isEnabled(in defaults: UserDefaults = .standard) -> Bool {
        // `bool(forKey:)` also reads «NO» given as a launch argument.
        defaults.object(forKey: enabledKey) == nil ? true : defaults.bool(forKey: enabledKey)
    }

    func play(_ kind: HapticKind, defaults: UserDefaults = .standard) {
        guard Self.isEnabled(in: defaults) else { return }
        pulse = Pulse(kind: kind, count: pulse.count + 1)
    }

    static func play(_ kind: HapticKind) { shared.play(kind) }
}

extension View {
    /// The one player of `Haptics`, at the root of the app.
    func hapticsPlayer() -> some View { modifier(HapticsPlayer()) }
}

private struct HapticsPlayer: ViewModifier {
    private let haptics = Haptics.shared
    private let uiTesting = ProcessInfo.processInfo.arguments.contains("-ryadom-ui-testing")

    func body(content: Content) -> some View {
        content
            .sensoryFeedback(trigger: haptics.pulse) { _, pulse in pulse.kind.feedback }
            .overlay(alignment: .topLeading) {
                // UI tests read what was played: «kind count». Not drawn and absent outside tests.
                if uiTesting {
                    Color.clear
                        .frame(width: 1, height: 1)
                        .accessibilityElement()
                        .accessibilityLabel(Text(verbatim: "\(haptics.pulse.kind.rawValue) \(haptics.pulse.count)"))
                        .accessibilityIdentifier("haptic-log")
                        .allowsHitTesting(false)
                }
            }
    }
}
