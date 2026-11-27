import Foundation
import Testing
@testable import BandalertsCore

/// Counts refreshes; a refresh can be held open to simulate a slow Stripe call.
@MainActor
final class RefreshProbe {
    var count = 0
    var sawCancellation = false
    var holdNext = false
    private var held: CheckedContinuation<Void, Never>?

    func refresh() async {
        count += 1
        if holdNext {
            holdNext = false
            await withCheckedContinuation { held = $0 }
        }
        if Task.isCancelled { sawCancellation = true }
    }

    var isHeld: Bool { held != nil }
    func release() { held?.resume(); held = nil }
}

@MainActor
func waitUntil(_ timeout: Duration = .seconds(2), _ condition: () -> Bool) async -> Bool {
    let deadline = ContinuousClock.now + timeout
    while ContinuousClock.now < deadline {
        if condition() { return true }
        try? await Task.sleep(for: .milliseconds(5))
    }
    return condition()
}

@Suite("Poll loop") @MainActor
struct PollLoopTests {
    @Test func refreshesImmediatelyOnStartThenWaitsForTheInterval() async {
        let probe = RefreshProbe()
        let loop = PollLoop(interval: .seconds(60)) { await probe.refresh() }
        loop.start()
        #expect(await waitUntil { probe.count == 1 })
        try? await Task.sleep(for: .milliseconds(150))
        #expect(probe.count == 1)
        loop.stop()
    }

    @Test func intervalTriggersTheNextRefresh() async {
        let probe = RefreshProbe()
        let loop = PollLoop(interval: .milliseconds(50)) { await probe.refresh() }
        loop.start()
        #expect(await waitUntil { probe.count >= 3 })
        loop.stop()
    }

    @Test func kickWhileIdleRefreshesRightAway() async {
        let probe = RefreshProbe()
        let loop = PollLoop(interval: .seconds(60)) { await probe.refresh() }
        loop.start()
        #expect(await waitUntil { probe.count == 1 })
        loop.kick()
        #expect(await waitUntil(.milliseconds(500)) { probe.count == 2 })
        loop.stop()
    }

    /// The original bug: a kick during a refresh cancelled it and the new refresh was skipped.
    @Test func kickDuringRefreshDoesNotCancelItAndRunsAnotherRightAfter() async {
        let probe = RefreshProbe()
        probe.holdNext = true
        let loop = PollLoop(interval: .seconds(60)) { await probe.refresh() }
        loop.start()
        #expect(await waitUntil { probe.isHeld })
        loop.kick()                         // e.g. "Refresh" pressed or account added mid-refresh
        try? await Task.sleep(for: .milliseconds(50))
        #expect(probe.count == 1)          // no overlapping refresh
        probe.release()
        #expect(await waitUntil(.milliseconds(500)) { probe.count == 2 })   // not 60 s later
        #expect(!probe.sawCancellation)
        loop.stop()
    }

    @Test func pausedLoopDoesNotPollAndResumeRefreshesImmediately() async {
        let probe = RefreshProbe()
        let loop = PollLoop(interval: .milliseconds(40)) { await probe.refresh() }
        loop.start()
        #expect(await waitUntil { probe.count == 1 })
        loop.setPaused(true)                // sleep / lock
        let pausedAt = probe.count
        try? await Task.sleep(for: .milliseconds(250))   // > 6 intervals
        #expect(probe.count == pausedAt)
        loop.kick()                         // "Refresh" while paused does nothing either
        try? await Task.sleep(for: .milliseconds(60))
        #expect(probe.count == pausedAt)
        loop.setPaused(false)               // wake / unlock
        #expect(await waitUntil(.milliseconds(30)) { probe.count == pausedAt + 1 })
        loop.stop()
    }

    @Test func pauseDuringRefreshLetsItFinishUncancelled() async {
        let probe = RefreshProbe()
        probe.holdNext = true
        let loop = PollLoop(interval: .milliseconds(40)) { await probe.refresh() }
        loop.start()
        #expect(await waitUntil { probe.isHeld })
        loop.setPaused(true)
        probe.release()
        try? await Task.sleep(for: .milliseconds(200))
        #expect(probe.count == 1 && !probe.sawCancellation)
        loop.stop()
    }
}
