import Foundation
import Testing
@testable import BandalertsCore

@Suite("Los Angeles day boundary")
struct DayWindowTests {
    @Test func ordinaryDayIsMidnightToMidnightPacific() {
        let w = DayWindow.containing(LA.nov26Noon)
        #expect(w.startUnix == 1795680000)        // 2026-11-26 00:00 PST = 08:00 UTC
        #expect(w.endUnix == 1795766400)          // 2026-11-27 00:00 PST
        #expect(w.end.timeIntervalSince(w.start) == 24 * 3600)
    }

    @Test func elevenFiftyNineBelongsToYesterdayAndMidnightToToday() {
        let w = DayWindow.containing(LA.nov26Noon)
        #expect(!w.contains(unix: 1795679940))    // 2026-11-25 23:59:00
        #expect(!w.contains(unix: 1795679999))    // 2026-11-25 23:59:59
        #expect(w.contains(unix: 1795680000))     // 2026-11-26 00:00:00
        #expect(w.contains(unix: 1795766399))     // 2026-11-26 23:59:59
        #expect(!w.contains(unix: 1795766400))    // 2026-11-27 00:00:00, end is exclusive
    }

    @Test func midnightItselfOpensTheNewDay() {
        let atMidnight = DayWindow.containing(Date(timeIntervalSince1970: 1795680000))
        let justBefore = DayWindow.containing(Date(timeIntervalSince1970: 1795679999))
        #expect(atMidnight.startUnix == 1795680000)
        #expect(justBefore.endUnix == 1795680000)
        #expect(justBefore.startUnix == 1795680000 - 86400)
    }

    @Test func springForwardDayIs23Hours() {
        // 2026-03-08, clocks jump 02:00 → 03:00 PDT
        let w = DayWindow.containing(Date(timeIntervalSince1970: 1773037800)) // 23:30 that day
        #expect(w.startUnix == 1772956800)       // 00:00 PST = 08:00 UTC
        #expect(w.endUnix == 1773039600)         // 00:00 PDT next day = 07:00 UTC
        #expect(w.end.timeIntervalSince(w.start) == 23 * 3600)
    }

    @Test func fallBackDayIs25Hours() {
        // 2026-11-01, clocks fall back 02:00 PDT → 01:00 PST
        let w = DayWindow.containing(Date(timeIntervalSince1970: 1793521800)) // 01:30 (first pass)
        #expect(w.startUnix == 1793516400)       // 00:00 PDT = 07:00 UTC
        #expect(w.endUnix == 1793606400)         // 00:00 PST next day = 08:00 UTC
        #expect(w.end.timeIntervalSince(w.start) == 25 * 3600)
        #expect(w.contains(unix: 1793604600))    // 23:30 PST, would be "tomorrow" with a naive 24h window
    }
}
