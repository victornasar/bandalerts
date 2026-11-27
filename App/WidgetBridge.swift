import BandalertsCore
import Foundation
import WidgetKit

/// Writes the latest numbers to the App Group container and asks WidgetKit to redraw.
/// macOS decides when the widget actually redraws; reloads are only requested when the
/// visible content changed, or every `heartbeat` seconds, to stay inside the system budget.
@MainActor
final class WidgetBridge {
    static let widgetKind = "BandAlertsRevenue"

    private var lastPublished: WidgetSnapshot?
    private var lastReload: Date = .distantPast
    private(set) var lastError: String?

    func publish(_ snapshot: WidgetSnapshot, heartbeat: TimeInterval) {
        guard let url = SharedStore.url() else {
            lastError = "App Group container unavailable"
            return
        }
        do {
            try SharedStore.write(snapshot, to: url)
            lastError = nil
        } catch {
            lastError = error.localizedDescription
            return
        }
        let changed = lastPublished.map { !$0.sameContent(as: snapshot) } ?? true
        if changed || snapshot.generatedAt.timeIntervalSince(lastReload) >= heartbeat {
            WidgetCenter.shared.reloadTimelines(ofKind: Self.widgetKind)
            lastReload = snapshot.generatedAt
        }
        lastPublished = snapshot
    }
}
