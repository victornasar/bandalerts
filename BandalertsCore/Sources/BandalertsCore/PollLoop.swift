import Foundation

/// One long-lived refresh loop. It is never cancelled to force a refresh: "Refresh", adding an
/// account and wake/unlock all `kick()` it. A kick that arrives mid-refresh is remembered, so
/// another refresh runs as soon as the current one finishes. While paused there is no timer;
/// only a kick (resume) wakes it.
@MainActor
public final class PollLoop {
    public private(set) var isPaused = false

    private let interval: Duration
    private let refresh: @MainActor () async -> Void
    private var task: Task<Void, Never>?
    private var waiter: CheckedContinuation<Void, Never>?
    private var pendingKick = false

    public init(interval: Duration, refresh: @escaping @MainActor () async -> Void) {
        self.interval = interval
        self.refresh = refresh
    }

    public func start() {
        guard task == nil else { return }
        task = Task { [weak self] in
            while let self, !Task.isCancelled {
                if !self.isPaused { await self.refresh() }
                await self.waitForNextTick()
            }
        }
    }

    public func stop() {
        task?.cancel()
        task = nil
        kick()
    }

    public func kick() {
        if let waiter {
            self.waiter = nil
            waiter.resume()
        } else {
            pendingKick = true
        }
    }

    public func setPaused(_ paused: Bool) {
        guard paused != isPaused else { return }
        isPaused = paused
        kick()   // resume: refresh now. pause: drop the pending timer.
    }

    private func waitForNextTick() async {
        if pendingKick {
            pendingKick = false
            return
        }
        let timer: Task<Void, Never>? = isPaused ? nil : Task { [weak self, interval] in
            try? await Task.sleep(for: interval)
            if !Task.isCancelled { self?.kick() }
        }
        await withCheckedContinuation { waiter = $0 }
        timer?.cancel()
    }
}
