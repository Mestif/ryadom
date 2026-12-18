import LocalAuthentication
import SwiftUI
import UIKit

/// How long «Рядом» may stay in the background before it asks to unlock again.
enum AppLockDelay: Int, CaseIterable, Identifiable {
    case immediately = 0
    case oneMinute = 60
    case fiveMinutes = 300

    var id: Int { rawValue }
    var title: LocalizedStringKey {
        switch self {
        case .immediately: "Сразу"
        case .oneMinute: "Через 1 минуту"
        case .fiveMinutes: "Через 5 минут"
        }
    }
}

/// What this iPhone can unlock with. The passcode always works as the fallback.
enum DeviceAuthentication: Equatable {
    case faceID, touchID, opticID, passcode, unavailable

    static var current: Self {
        if AppLock.uiTesting { return .faceID }
        let context = LAContext()
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: nil) else { return .unavailable }
        guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil) else { return .passcode }
        switch context.biometryType {
        case .faceID: return .faceID
        case .touchID: return .touchID
        case .opticID: return .opticID
        default: return .passcode
        }
    }

    var toggleTitle: LocalizedStringKey {
        switch self {
        case .faceID: "Вход по Face ID"
        case .touchID: "Вход по Touch ID"
        case .opticID: "Вход по Optic ID"
        case .passcode, .unavailable: "Вход по код-паролю"
        }
    }

    var symbol: String {
        switch self {
        case .faceID: "faceid"
        case .touchID: "touchid"
        case .opticID: "opticid"
        case .passcode, .unavailable: "lock"
        }
    }
}

/// The optional lock: asks for Face ID, Touch ID or the passcode at launch and after the app was in the background
/// for the chosen time. While locked, and whenever the app is not active, a cover with the stitch mark hides the content,
/// sheets and the app switcher snapshot included. Off by default.
@MainActor @Observable
final class AppLock {
    static let shared = AppLock()
    static let enabledKey = "ryadom.appLock"
    static let delayKey = "ryadom.appLockDelay"
    nonisolated static let uiTesting = ProcessInfo.processInfo.arguments.contains("-ryadom-ui-testing")
    /// UI tests ignore a lock left on by an earlier run unless they test the lock itself.
    private static let allowed = !uiTesting || ProcessInfo.processInfo.arguments.contains("-ryadom-ui-app-lock")

    private(set) var locked: Bool
    private(set) var authenticating = false
    private var phase = ScenePhase.active
    private var backgroundedAt: Date?
    private var promptWhenActive: Bool
    private var window: UIWindow?

    var enabled: Bool { Self.allowed && UserDefaults.standard.bool(forKey: Self.enabledKey) }
    var delay: AppLockDelay {
        (UserDefaults.standard.object(forKey: Self.delayKey) as? Int).flatMap(AppLockDelay.init(rawValue:)) ?? .oneMinute
    }
    /// The cover is up while locked and, with the option on, whenever the app is not in front.
    var coverShown: Bool { enabled && (locked || phase != .active) }

    private init() {
        let locked = Self.allowed && UserDefaults.standard.bool(forKey: Self.enabledKey) && DeviceAuthentication.current != .unavailable
        self.locked = locked
        promptWhenActive = locked
    }

    func sceneChanged(to newPhase: ScenePhase) {
        phase = newPhase
        switch newPhase {
        case .background:
            if enabled {
                if backgroundedAt == nil { backgroundedAt = .now }
                if delay == .immediately { locked = true }
                promptWhenActive = true
            }
        case .active:
            if !enabled {
                locked = false
            } else if let since = backgroundedAt, Date.now.timeIntervalSince(since) >= Double(delay.rawValue) {
                locked = true
            }
            backgroundedAt = nil
            // Only after launch or the background: the unlock sheet itself makes the app inactive, and a cancelled
            // request must not ask again by itself.
            if locked, promptWhenActive, !Self.uiTesting {
                Task { await unlock() }
            }
            promptWhenActive = false
        default:
            break
        }
        updateCover()
    }

    /// Asks for Face ID, Touch ID or the passcode and opens the app when it passes.
    func unlock() async {
        guard locked, !authenticating else { return }
        authenticating = true
        updateCover()
        let passed = await Self.authenticate(reason: String(localized: "Откройте «Рядом»"))
        authenticating = false
        // No passcode on the iPhone any more: there is nothing to check against, so the family is not locked out.
        if passed || DeviceAuthentication.current == .unavailable { locked = false }
        updateCover()
    }

    /// Turning the option on or off needs the owner of the iPhone too.
    func setEnabled(_ on: Bool) async -> Bool {
        guard on != UserDefaults.standard.bool(forKey: Self.enabledKey) else { return true }
        let reason = on ? String(localized: "Включите вход в «Рядом»") : String(localized: "Выключите вход в «Рядом»")
        guard await Self.authenticate(reason: reason) else {
            return false
        }
        UserDefaults.standard.set(on, forKey: Self.enabledKey)
        if !on { locked = false }
        updateCover()
        return true
    }

    private static func authenticate(reason: String) async -> Bool {
        if uiTesting { return true }
        let context = LAContext()
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: nil) else { return false }
        return (try? await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)) ?? false
    }

    /// A window above the app and its sheets, so nothing shows through the cover.
    private func updateCover() {
        guard coverShown else {
            window?.isHidden = true
            return
        }
        if window == nil {
            guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else { return }
            let window = UIWindow(windowScene: scene)
            let host = UIHostingController(rootView: AppLockCover())
            host.view.accessibilityViewIsModal = true
            window.rootViewController = host
            window.windowLevel = .alert + 1
            self.window = window
        }
        window?.isHidden = false
    }
}

/// The lock screen: the app mark on the paper colour of the theme, and «Разблокировать» while locked.
struct AppLockCover: View {
    @AppStorage("ryadom.theme") private var theme = AppTheme.original
    @AppStorage(AppDesign.storageKey) private var design = AppDesign.confident
    @State private var lock = AppLock.shared
    /// The copy under the lock window only keeps the first frame hidden: no button, nothing for VoiceOver.
    var backdrop = false

    var body: some View {
        let palette = theme.palette
        VStack(spacing: 18) {
            Spacer()
            AppMark(size: 84)
                .accessibilityHidden(true)
            Text("Рядом")
                .font(.title2.weight(.semibold))
            Spacer()
            if lock.locked && !lock.authenticating && !backdrop {
                ActionPill(title: "Разблокировать", icon: DeviceAuthentication.current.symbol) {
                    Task { await lock.unlock() }
                }
                .accessibilityIdentifier("app-unlock")
            }
        }
        .padding(.bottom, 40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(palette.ink)
        .background(palette.paper.ignoresSafeArea())
        .environment(\.appPalette, palette)
        .environment(\.appDesign, design)
        .environment(\.locale, appLocale)
        .preferredColorScheme(theme.colorScheme)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("app-lock-cover")
        .accessibilityHidden(backdrop)
    }
}
