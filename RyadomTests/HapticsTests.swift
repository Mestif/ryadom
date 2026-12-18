import Foundation
import SwiftUI
import Testing
@testable import Ryadom

/// «Вибрация при действиях»: on by default, silent when switched off, one tap per action.
@MainActor
struct HapticsTests {
    fileprivate func defaults() -> UserDefaults {
        let name = "ryadom.tests.haptics.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    @Test func onByDefault() {
        #expect(Haptics.isEnabled(in: defaults()))
    }

    @Test func everyActionPlaysItsKind() {
        let haptics = Haptics(), defaults = defaults()
        for kind in [HapticKind.success, .selection, .selection, .impact] {
            let before = haptics.pulse.count
            haptics.play(kind, defaults: defaults)
            #expect(haptics.pulse == .init(kind: kind, count: before + 1))
        }
    }

    @Test func switchedOffPlaysNothing() {
        let haptics = Haptics(), defaults = defaults()
        defaults.set(false, forKey: Haptics.enabledKey)
        haptics.play(.success, defaults: defaults)
        haptics.play(.impact, defaults: defaults)
        #expect(haptics.pulse.count == 0)
    }

    @Test func kindsMatchTheTask() {
        #expect(HapticKind.success.feedback == .success)
        #expect(HapticKind.selection.feedback == .selection)
        #expect(HapticKind.impact.feedback == .impact(weight: .light))
    }
}

extension HapticsTests {
    /// «NO» from a launch argument or the switch reads as off.
    @Test func switchReadsTextAndBool() {
        let defaults = defaults()
        defaults.set("NO", forKey: Haptics.enabledKey)
        #expect(!Haptics.isEnabled(in: defaults))
        defaults.set(true, forKey: Haptics.enabledKey)
        #expect(Haptics.isEnabled(in: defaults))
    }
}
