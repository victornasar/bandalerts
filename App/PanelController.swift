import AppKit
import SwiftUI

/// Optional floating panel that stays above other windows. Off by default: the desktop
/// display is the WidgetKit widget. Draggable, resizable, frame remembered via autosave.
@MainActor
final class PanelController {
    private static let autosaveName = "bandalerts.panel"
    private static let visibleKey = "panel.floating.visible"

    private var panel: NSPanel?

    var isVisible: Bool { panel?.isVisible ?? false }

    func attach(model: AppModel) {
        let panel = RevenuePanel(
            contentRect: NSRect(x: 0, y: 0, width: 300, height: 220),
            styleMask: [.titled, .fullSizeContentView, .resizable, .nonactivatingPanel, .utilityWindow],
            backing: .buffered,
            defer: false
        )
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        for button in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
            panel.standardWindowButton(button)?.isHidden = true
        }
        panel.isMovableByWindowBackground = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.minSize = NSSize(width: 220, height: 140)
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]

        let host = NSHostingView(rootView: PanelView().environment(model))
        host.sizingOptions = []          // the user sizes the panel, not the content
        panel.contentView = host

        if !panel.setFrameUsingName(Self.autosaveName) {
            if let screen = NSScreen.main?.visibleFrame {
                panel.setFrameOrigin(NSPoint(x: screen.maxX - 320, y: screen.maxY - 240))
            }
        }
        panel.setFrameAutosaveName(Self.autosaveName)

        self.panel = panel
        if UserDefaults.standard.bool(forKey: Self.visibleKey) {
            panel.orderFrontRegardless()
        }
    }

    func toggleVisible() {
        guard let panel else { return }
        if panel.isVisible { panel.orderOut(nil) } else { panel.orderFrontRegardless() }
        UserDefaults.standard.set(panel.isVisible, forKey: Self.visibleKey)
    }
}

private final class RevenuePanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}
