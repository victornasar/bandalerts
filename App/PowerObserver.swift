import AppKit

/// Reports whether polling should pause: while the Mac sleeps, the displays sleep,
/// or the screen is locked. Calls back with `false` on wake/unlock so the model refreshes at once.
@MainActor
final class PowerObserver {
    private enum Reason: Hashable { case systemSleep, displaysAsleep, locked }

    private var reasons: Set<Reason> = []
    private let onChange: (Bool) -> Void
    private var tokens: [(NotificationCenter, NSObjectProtocol)] = []

    init(onChange: @escaping (Bool) -> Void) {
        self.onChange = onChange
        let ws = NSWorkspace.shared.notificationCenter
        let dist = DistributedNotificationCenter.default()
        observe(ws, NSWorkspace.willSleepNotification, .systemSleep, active: true)
        observe(ws, NSWorkspace.didWakeNotification, .systemSleep, active: false)
        observe(ws, NSWorkspace.screensDidSleepNotification, .displaysAsleep, active: true)
        observe(ws, NSWorkspace.screensDidWakeNotification, .displaysAsleep, active: false)
        observe(dist, Notification.Name("com.apple.screenIsLocked"), .locked, active: true)
        observe(dist, Notification.Name("com.apple.screenIsUnlocked"), .locked, active: false)
    }

    private func observe(_ center: NotificationCenter, _ name: Notification.Name, _ reason: Reason, active: Bool) {
        let token = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                if active { self.reasons.insert(reason) } else { self.reasons.remove(reason) }
                self.onChange(!self.reasons.isEmpty)
            }
        }
        tokens.append((center, token))
    }
}
