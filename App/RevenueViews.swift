import AppKit
import BandalertsCore
import SwiftUI

/// Menu bar: the logomark plus today's net across all accounts. Never shows 0 for an error.
/// Drawn into one template image, because the menu bar label drops asset images placed
/// next to text.
struct MenuBarLabel: View {
    let model: AppModel

    var body: some View {
        let s = model.summary
        Image(nsImage: Self.render(warning: model.totalIsStale || s.totalIsIncomplete,
                                   text: model.accounts.isEmpty ? nil : (s.formattedTotal ?? "—")))
    }

    @MainActor
    static func render(warning: Bool, text: String?) -> NSImage {
        let content = HStack(spacing: 5) {
            if warning {
                Image(systemName: "exclamationmark.circle").font(.system(size: 14, weight: .medium))
            } else {
                Image(nsImage: BrandImages.menuBarIcon()).renderingMode(.template).resizable().scaledToFit().frame(width: 16, height: 16)
            }
            if let text {
                Text(text).font(.system(size: 13, weight: .medium)).monospacedDigit()
            }
        }
        .foregroundStyle(.black)
        .frame(height: 18)
        let renderer = ImageRenderer(content: content)
        renderer.scale = NSScreen.main?.backingScaleFactor ?? 2
        let image = renderer.nsImage ?? NSImage()
        image.isTemplate = true
        return image
    }
}

/// The menu bar dropdown: a quick glance, and the way back to the desk. Everything else is in the app.
struct MenuContent: View {
    @Environment(AppModel.self) private var model
    var openDesk: () -> Void

    var body: some View {
        if model.accounts.isEmpty {
            Text("No Stripe accounts yet")
        } else {
            let s = model.summary
            Section(header) {
                Text("Total: \(s.formattedTotal ?? "—")" + (s.totalIsIncomplete ? " (some accounts missing)" : model.totalIsStale ? " (cached)" : ""))
                Text("MRR ≈ " + (s.formattedMRR ?? "—"))
                Text(model.sales.isEmpty ? "No sales yet today" : "\(model.sales.count)\(model.salesHaveMore ? "+" : "") \(model.sales.count == 1 ? "sale" : "sales") today")
            }
        }
        Divider()
        Button("Open Band Alerts") { model.showDesk() }
            .keyboardShortcut("0")
        Button("Settings…") { model.showSettings() }
            .keyboardShortcut(",")
        Divider()
        Button("Quit Band Alerts") { NSApp.terminate(nil) }
            .keyboardShortcut("q")
    }

    /// "Today · updated 4:45 PM", or why there's no fresh number.
    private var header: String {
        if model.isPaused { return "Today · paused while asleep" }
        if let updated = model.lastUpdated {
            return "Today · updated " + updated.formatted(.dateTime.hour().minute())
        }
        return model.isRefreshing ? "Today · loading…" : "Today"
    }
}
