import AppKit
import Observation
import SwiftUI

/// The menus in the desk's menu bar, left to right.
enum DeskMenu: Int, CaseIterable, Identifiable {
    case app, accounts, widgets, sales, view
    var id: Int { rawValue }
    var title: String {
        switch self {
        case .app: "Band Alerts"
        case .accounts: "Accounts"
        case .widgets: "Widgets"
        case .sales: "Sales"
        case .view: "View"
        }
    }
}

/// Runs the desk's menus like the Mac's menu bar: click a title to open its menu; while one is
/// open, moving the pointer onto another title switches to that menu. The open title stays highlighted.
@MainActor @Observable
final class DeskMenuController: NSObject, NSMenuDelegate {
    static let space = "deskMenuBar"

    /// The menu that's open, for the title highlight.
    private(set) var open: DeskMenu?
    /// Title frames in the menu bar's coordinate space (top-left origin), reported by each title.
    @ObservationIgnored var frames: [DeskMenu: CGRect] = [:]
    /// The view the menu bar is drawn in, to place menus and read the pointer.
    @ObservationIgnored weak var hostView: NSView?

    @ObservationIgnored private var model: AppModel?
    @ObservationIgnored private var layout: DeskLayout?
    @ObservationIgnored private var prefs: Preferences?
    @ObservationIgnored private var current: NSMenu?
    @ObservationIgnored private var switchTo: DeskMenu?
    @ObservationIgnored private var tracker: Timer?

    func configure(model: AppModel, layout: DeskLayout, prefs: Preferences) {
        self.model = model; self.layout = layout; self.prefs = prefs
    }

    func toggle(_ menu: DeskMenu) {
        if open == menu { current?.cancelTrackingWithoutAnimation() } else { show(menu) }
    }

    private func show(_ menu: DeskMenu) {
        guard let host = hostView, let frame = frames[menu] else { return }
        let nsMenu = build(menu)
        nsMenu.delegate = self
        current = nsMenu
        open = menu
        switchTo = nil

        // While the menu tracks the mouse, watch for the pointer reaching another title.
        // 120 Hz so switching keeps up with the pointer.
        let timer = Timer(timeInterval: 1.0 / 120, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.watchPointer() }
        }
        RunLoop.main.add(timer, forMode: .eventTracking)
        RunLoop.main.add(timer, forMode: .common)
        tracker = timer

        // `host` is the menu bar's own view; its coordinates match the SwiftUI frames.
        let origin = host.isFlipped ? CGPoint(x: frame.minX, y: frame.maxY + 3)
                                    : CGPoint(x: frame.minX, y: host.bounds.height - frame.maxY - 3)
        nsMenu.popUp(positioning: nil, at: origin, in: host)   // returns when the menu closes

        tracker?.invalidate()
        tracker = nil
        current = nil
        open = nil
        if let next = switchTo {
            switchTo = nil
            show(next)
        }
    }

    private func watchPointer() {
        guard let host = hostView, let window = host.window, let open else { return }
        let inWindow = window.convertPoint(fromScreen: NSEvent.mouseLocation)
        var p = host.convert(inWindow, from: nil)
        if !host.isFlipped { p.y = host.bounds.height - p.y }
        guard let hit = frames.first(where: { $0.value.contains(p) })?.key, hit != open else { return }
        switchTo = hit
        // No fade-out: the next menu appears immediately, as in the Mac menu bar.
        current?.cancelTrackingWithoutAnimation()
    }

    // MARK: Menus

    private func build(_ menu: DeskMenu) -> NSMenu {
        let m = NSMenu(title: menu.title)
        m.autoenablesItems = false
        guard let model, let layout, let prefs else { return m }
        switch menu {
        case .app:
            m.addItem(ActionItem("Desk") { model.showDesk() })
            m.addItem(ActionItem("Settings…", key: ",") { model.showSettings() })
            m.addItem(.separator())
            m.addItem(ActionItem("Quit Band Alerts", key: "q") { NSApp.terminate(nil) })
        case .accounts:
            m.addItem(ActionItem("All accounts", on: prefs.accountFilter == nil) { model.showAccount(nil) })
            if !model.accounts.isEmpty { m.addItem(.separator()) }
            for a in model.accounts {
                m.addItem(ActionItem(a.label, on: prefs.accountFilter == a.id) { model.showAccount(a.id) })
            }
            m.addItem(.separator())
            m.addItem(ActionItem("Manage Accounts…") { model.showSettings(.accounts) })
        case .widgets:
            for kind in DeskWidgetKind.allCases {
                let onDesk = !layout.missing.contains(kind)
                let item = ActionItem(kind.title, on: onDesk) {
                    withAnimation(DS.Motion.standard) { onDesk ? layout.remove(kind) : layout.add(kind) }
                }
                m.addItem(item)
            }
            m.addItem(.separator())
            let sizes = NSMenuItem(title: "Size", action: nil, keyEquivalent: "")
            let sub = NSMenu(title: "Size")
            for kind in DeskWidgetKind.allCases where !layout.missing.contains(kind) {
                let k = NSMenuItem(title: kind.title, action: nil, keyEquivalent: "")
                let kSub = NSMenu(title: kind.title)
                for size in WidgetSize.allCases {
                    kSub.addItem(ActionItem(size.title, on: layout.size(of: kind) == size) { layout.setSize(kind, size) })
                }
                k.submenu = kSub
                sub.addItem(k)
            }
            sizes.submenu = sub
            sizes.isEnabled = !sub.items.isEmpty
            m.addItem(sizes)
            m.addItem(ActionItem("Reset Layout") { withAnimation(DS.Motion.standard) { layout.reset() } })
        case .sales:
            let refresh = ActionItem("Refresh Now", key: "r") { model.refreshNow() }
            refresh.isEnabled = !model.isPaused && !model.isRefreshing && !model.accounts.isEmpty
            m.addItem(refresh)
            m.addItem(ActionItem("Show Today's Summary") { model.showSummary() })
            m.addItem(ActionItem("Show Sample Sale") { model.showSampleSale() })
            m.addItem(.separator())
            m.addItem(ActionItem("Play Sale Sound", on: prefs.saleSound) { prefs.saleSound.toggle() })
        case .view:
            for bg in Preferences.DeskBackground.allCases {
                m.addItem(ActionItem(bg.title, on: prefs.deskBackground == bg) { prefs.deskBackground = bg })
            }
        }
        return m
    }
}

/// A menu item that runs a closure.
final class ActionItem: NSMenuItem {
    private let handler: () -> Void

    init(_ title: String, key: String = "", on: Bool = false, handler: @escaping () -> Void) {
        self.handler = handler
        super.init(title: title, action: #selector(run), keyEquivalent: key)
        target = self
        state = on ? .on : .off
    }

    required init(coder: NSCoder) { fatalError("not used") }

    @objc private func run() { handler() }
}

/// One title in the desk's menu bar: click to open; highlighted while its menu is open or hovered.
struct MenuTitle: View {
    let menu: DeskMenu
    let controller: DeskMenuController
    @State private var hovering = false
    @State private var pressed = false

    var body: some View {
        Text(menu.title)
            .font(menu == .app ? DS.Typography.menuBold : DS.Typography.menu)
            .foregroundStyle(DS.Palette.text)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(controller.open == menu ? DS.Palette.border : (hovering ? DS.Palette.raised : .clear),
                        in: .rect(cornerRadius: 5))
            .contentShape(.rect)
            .onHover { hovering = $0 }
            // Open on press, like the Mac menu bar (not on release).
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { _ in
                    guard !pressed else { return }
                    pressed = true
                    controller.toggle(menu)   // returns when the menu closes
                    pressed = false
                }
                .onEnded { _ in pressed = false })
            .background(GeometryReader { g in
                Color.clear
                    .onAppear { controller.frames[menu] = g.frame(in: .named(DeskMenuController.space)) }
                    .onChange(of: g.frame(in: .named(DeskMenuController.space))) { _, f in controller.frames[menu] = f }
            })
            .accessibilityAddTraits(.isButton)
            .accessibilityLabel("\(menu.title) menu")
    }
}

/// Hands back the AppKit view a SwiftUI view is drawn in, sized to it.
struct HostViewReader: NSViewRepresentable {
    let onView: (NSView) -> Void
    func makeNSView(context: Context) -> NSView {
        let v = NSView()
        DispatchQueue.main.async { onView(v) }
        return v
    }
    func updateNSView(_ nsView: NSView, context: Context) {}
}
