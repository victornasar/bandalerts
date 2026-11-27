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

    init() {
        let d = UserDefaults.standard
        d.register(defaults: ["sales.sound": true, "desk.background": DeskBackground.bands.rawValue])
        saleSound = d.bool(forKey: "sales.sound")
        deskBackground = DeskBackground(rawValue: d.string(forKey: "desk.background") ?? "") ?? .bands
    }
}
