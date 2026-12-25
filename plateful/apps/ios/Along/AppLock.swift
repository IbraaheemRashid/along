import LocalAuthentication
import SwiftUI

/// An optional Face ID, Touch ID or passcode check before the journal is shown.
/// The cover is its own window, so it also hides open sheets and the picture
/// iOS keeps for the app switcher.
@MainActor @Observable final class AppLock {
    static let shared = AppLock()
    static let storageKey: String = {
        #if DEBUG
        // UI tests open their own empty journal, so the real setting never reaches
        // them. Release builds have no such journal, and always honour the lock.
        if ProcessInfo.processInfo.arguments.contains("--ui-testing") { return "along.appLock.uiTesting" }
        #endif
        return "along.appLock.enabled"
    }()
    /// Coming straight back, say after reading a message, doesn't ask again.
    private static let grace: TimeInterval = 60

    private(set) var isEnabled = UserDefaults.standard.bool(forKey: storageKey)
    private(set) var isLocked = false
    private(set) var isChecking = false
    @ObservationIgnored private var covers: [ObjectIdentifier: UIWindow] = [:]
    @ObservationIgnored private var observers: [NSObjectProtocol] = []
    @ObservationIgnored private var leftAt: Date?
    /// The Face ID panel itself makes the app inactive and active again, so the
    /// automatic check runs once per return instead of every activation.
    @ObservationIgnored private var asksOnActivation = false

    /// Registered before any scene connects, so a locked journal never flashes up.
    func start() {
        guard observers.isEmpty else { return }
        isLocked = isEnabled
        asksOnActivation = isEnabled
        observe(UIScene.willConnectNotification) { lock, scene in
            if lock.isEnabled { lock.cover(scene) }
        }
        observe(UIScene.willDeactivateNotification) { lock, scene in
            // The app switcher shows the live page until the app is really in the
            // background. Face ID also deactivates it, and needs no cover.
            if lock.isEnabled, !lock.isChecking { lock.cover(scene) }
        }
        observe(UIScene.didEnterBackgroundNotification) { lock, scene in
            guard lock.isEnabled else { return }
            lock.cover(scene)
            for window in scene.windows { window.endEditing(true) }
            let others = UIApplication.shared.connectedScenes.filter { $0 !== scene }
            if !others.contains(where: { $0.activationState == .foregroundActive || $0.activationState == .foregroundInactive }) {
                lock.leftAt = .now
            }
        }
        observe(UIScene.didActivateNotification) { lock, scene in
            guard lock.isEnabled else { return }
            if let left = lock.leftAt, !lock.isLocked, Date.now.timeIntervalSince(left) > Self.grace {
                lock.isLocked = true
            }
            if lock.leftAt != nil { lock.asksOnActivation = true; lock.leftAt = nil }
            guard lock.isLocked else { lock.uncover(); return }
            lock.cover(scene)
            if lock.asksOnActivation { Task { await lock.unlock() } }
        }
        observe(UIScene.didDisconnectNotification) { lock, scene in
            lock.covers[ObjectIdentifier(scene)] = nil
        }
    }

    // MARK: What this device can check with

    enum Method {
        case faceID, touchID, opticID, passcode, unavailable
        var title: String {
            switch self {
            case .faceID: "Face ID"
            case .touchID: "Touch ID"
            case .opticID: "Optic ID"
            case .passcode, .unavailable: "passcode"
            }
        }
        var symbol: String {
            switch self {
            case .faceID: "faceid"
            case .touchID: "touchid"
            case .opticID: "opticid"
            case .passcode, .unavailable: "lock.fill"
            }
        }
    }

    var method: Method {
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

    // MARK: Changing and passing the lock

    /// Turning it on or off asks first, so neither can happen by accident or by
    /// someone who was only handed the phone.
    func setEnabled(_ on: Bool) async {
        guard on != isEnabled, await check(reason: on ? "Turn on App Lock for Along." : "Turn off App Lock for Along.") else { return }
        isEnabled = on
        UserDefaults.standard.set(on, forKey: Self.storageKey)
        isLocked = false
        leftAt = nil
        if !on { uncover() }
    }

    func unlock() async {
        asksOnActivation = false
        guard isLocked else { uncover(); return }
        guard method != .unavailable else {
            // The passcode was removed from this device, so there is nothing left
            // to check. Holding the journal shut would lose it for good.
            isEnabled = false
            UserDefaults.standard.set(false, forKey: Self.storageKey)
            isLocked = false
            uncover()
            return
        }
        guard await check(reason: "Open your Along journal.") else { return }
        isLocked = false
        uncover()
    }

    private func check(reason: String) async -> Bool {
        guard !isChecking else { return false }
        isChecking = true
        defer { isChecking = false }
        let context = LAContext()
        return (try? await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)) == true
    }

    // MARK: Cover windows

    private func observe(_ name: Notification.Name, _ handle: @escaping @MainActor (AppLock, UIWindowScene) -> Void) {
        observers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
            MainActor.assumeIsolated {
                guard let self, let scene = note.object as? UIWindowScene else { return }
                handle(self, scene)
            }
        })
    }

    private func cover(_ scene: UIWindowScene) {
        let id = ObjectIdentifier(scene)
        guard covers[id] == nil else { return }
        let window = UIWindow(windowScene: scene)
        window.windowLevel = .alert + 1
        window.rootViewController = UIHostingController(rootView: AppLockCover(lock: self))
        window.isHidden = false
        covers[id] = window
    }

    private func uncover() {
        let windows = Array(covers.values)
        covers.removeAll()
        guard !windows.isEmpty else { return }
        UIView.animate(withDuration: 0.22, delay: 0, options: .curveEaseOut) {
            windows.forEach { $0.alpha = 0 }
        } completion: { _ in
            windows.forEach { $0.isHidden = true }
        }
    }
}

private struct AppLockCover: View {
    var lock: AppLock
    var body: some View {
        VStack(spacing: 0) {
            Spacer()
            AlongMark(size: 92).shadow(color: Color(red: 0.10, green: 0.20, blue: 0.70).opacity(0.28), radius: 18, y: 10)
            Text("Along").font(.system(.largeTitle, weight: .bold)).tracking(-0.6)
                .foregroundStyle(Daybook.ink).padding(.top, 22)
            Text("Your journal is locked.").font(.subheadline).foregroundStyle(Daybook.muted).padding(.top, 4)
                .opacity(lock.isLocked ? 1 : 0)
            Spacer()
            if lock.isLocked {
                SetupPrimaryButton(title: "Unlock", symbol: lock.method.symbol, enabled: !lock.isChecking, identifier: "lock.unlock") {
                    Task { await lock.unlock() }
                }
                .padding(.horizontal, 28).padding(.bottom, 24)
            }
        }
        .frame(maxWidth: 520).frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Daybook.paper.ignoresSafeArea())
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityIdentifier("lock.cover")
    }
}
