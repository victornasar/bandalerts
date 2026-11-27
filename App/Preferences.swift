import Foundation
import Observation

/// App-wide choices. UserDefaults only.
@MainActor @Observable
final class Preferences {
    enum DeskBackground: String, CaseIterable, Identifiable {
        case bands, wallpaper
        var id: String { rawValue }
        var title: String {
            switch self {
            case .bands: "Band Alerts dark"
            case .wallpaper: "My Mac's wallpaper"
            }
        }
    }

    var saleSound: Bool { didSet { UserDefaults.standard.set(saleSound, forKey: "sales.sound") } }
    var deskBackground: DeskBackground { didSet { UserDefaults.standard.set(deskBackground.rawValue, forKey: "desk.background") } }

    /// The account switcher: nil shows every account combined.
    var accountFilter: UUID? { didSet { UserDefaults.standard.set(accountFilter?.uuidString, forKey: "accounts.filter") } }
    /// Custom MRR goal in minor units; nil follows the $1k / $5k / $10k… milestones.
    var mrrGoal: Int64? { didSet { Self.store(mrrGoal, "goals.mrr") } }
    /// Daily revenue goal in minor units; nil is off.
    var dailyGoal: Int64? { didSet { Self.store(dailyGoal, "goals.daily") } }
    var summaryEnabled: Bool { didSet { UserDefaults.standard.set(summaryEnabled, forKey: "summary.enabled") } }
    /// Minutes after local midnight when the evening summary slides in (default 8:00 PM).
    var summaryMinutes: Int { didSet { UserDefaults.standard.set(summaryMinutes, forKey: "summary.minutes") } }
    var summaryLastShown: Date? { didSet { UserDefaults.standard.set(summaryLastShown, forKey: "summary.lastShown") } }

    init() {
        let d = UserDefaults.standard
        d.register(defaults: ["sales.sound": true, "desk.background": DeskBackground.bands.rawValue,
                              "summary.enabled": true, "summary.minutes": 20 * 60])
        saleSound = d.bool(forKey: "sales.sound")
        deskBackground = DeskBackground(rawValue: d.string(forKey: "desk.background") ?? "") ?? .bands
        accountFilter = d.string(forKey: "accounts.filter").flatMap(UUID.init(uuidString:))
        mrrGoal = (d.object(forKey: "goals.mrr") as? NSNumber)?.int64Value
        dailyGoal = (d.object(forKey: "goals.daily") as? NSNumber)?.int64Value
        summaryEnabled = d.bool(forKey: "summary.enabled")
        summaryMinutes = d.integer(forKey: "summary.minutes")
        summaryLastShown = d.object(forKey: "summary.lastShown") as? Date
    }

    private static func store(_ value: Int64?, _ key: String) {
        if let value, value > 0 { UserDefaults.standard.set(NSNumber(value: value), forKey: key) }
        else { UserDefaults.standard.removeObject(forKey: key) }
    }
}
