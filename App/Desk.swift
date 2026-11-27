import AppKit
import BandalertsCore
import Observation
import SwiftUI

// MARK: Widget kinds and layout

/// The widgets that can live on the desk. Each appears at most once.
enum DeskWidgetKind: String, Codable, CaseIterable, Identifiable {
    case today, sales, accounts
    var id: String { rawValue }

    var title: String {
        switch self {
        case .today: "Today"
        case .sales: "Latest Sales"
        case .accounts: "Accounts"
        }
    }

    var size: CGSize {
        switch self {
        case .today: CGSize(width: 170, height: 170)
        case .sales, .accounts: CGSize(width: 360, height: 170)
        }
    }
}

struct PlacedWidget: Codable, Equatable, Identifiable {
    var kind: DeskWidgetKind
    /// Top-left corner on the desk, in points.
    var origin: CGPoint
    var id: DeskWidgetKind { kind }
}

/// Which widgets are on the desk and where. Saved to UserDefaults; the last-touched widget
/// is drawn on top.
@MainActor @Observable
final class DeskLayout {
    private static let key = "desk.layout.v1"
    static let grid: CGFloat = 10
    /// Keep widgets below the desk's menu bar.
    static let topInset: CGFloat = DeskMenuBar.height + 12
    /// Set by the window: in full screen the traffic lights are gone, so the menu bar starts at the edge.
    var isFullScreen = false

    private(set) var placed: [PlacedWidget]

    init() {
        if let data = UserDefaults.standard.data(forKey: Self.key),
           let saved = try? JSONDecoder().decode([PlacedWidget].self, from: data) {
            placed = saved
        } else {
            placed = Self.defaultLayout
        }
    }

    #if DEBUG
    /// For development renders: a fixed layout that never touches saved settings.
    init(preview: [PlacedWidget]) {
        placed = preview
        isPreview = true
    }
    #endif
    private var isPreview = false

    static let defaultLayout: [PlacedWidget] = [
        PlacedWidget(kind: .today, origin: CGPoint(x: 40, y: 60)),
        PlacedWidget(kind: .sales, origin: CGPoint(x: 230, y: 60)),
        PlacedWidget(kind: .accounts, origin: CGPoint(x: 40, y: 250)),
    ]

    var missing: [DeskWidgetKind] { DeskWidgetKind.allCases.filter { k in !placed.contains { $0.kind == k } } }

    func add(_ kind: DeskWidgetKind) {
        guard !placed.contains(where: { $0.kind == kind }) else { return }
        // Cascade from the top-left so a new widget is easy to find.
        var origin = CGPoint(x: 40, y: 60)
        while placed.contains(where: { abs($0.origin.x - origin.x) < 20 && abs($0.origin.y - origin.y) < 20 }) {
            origin.x += 30; origin.y += 30
        }
        placed.append(PlacedWidget(kind: kind, origin: origin))
        save()
    }

    func remove(_ kind: DeskWidgetKind) {
        placed.removeAll { $0.kind == kind }
        save()
    }

    func bringToFront(_ kind: DeskWidgetKind) {
        guard let i = placed.firstIndex(where: { $0.kind == kind }), i != placed.count - 1 else { return }
        placed.append(placed.remove(at: i))
    }

    func move(_ kind: DeskWidgetKind, to origin: CGPoint, within canvas: CGSize) {
        guard let i = placed.firstIndex(where: { $0.kind == kind }) else { return }
        let snapped = CGPoint(x: (origin.x / Self.grid).rounded() * Self.grid,
                              y: (origin.y / Self.grid).rounded() * Self.grid)
        placed[i].origin = Self.clamp(snapped, size: kind.size, canvas: canvas)
        save()
    }

    func reset() {
        placed = Self.defaultLayout
        save()
    }

    /// Keeps a widget fully inside the desk.
    static func clamp(_ p: CGPoint, size: CGSize, canvas: CGSize) -> CGPoint {
        CGPoint(x: min(max(p.x, 0), max(canvas.width - size.width, 0)),
                y: min(max(p.y, topInset), max(canvas.height - size.height, topInset)))
    }

    private func save() {
        guard !isPreview else { return }
        if let data = try? JSONEncoder().encode(placed) { UserDefaults.standard.set(data, forKey: Self.key) }
    }
}

// MARK: The desk

struct DeskView: View {
    @Environment(AppModel.self) private var model
    let layout: DeskLayout
    let prefs: Preferences

    private var settingsTab: SettingsTab? {
        if case let .settings(tab) = model.screen { tab } else { nil }
    }

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .topLeading) {
                DeskBackground(style: prefs.deskBackground)

                if model.accounts.isEmpty {
                    ConnectCard()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    let snap = model.widgetSnapshot
                    ForEach(layout.placed) { item in
                        DeskWidgetView(item: item, snapshot: snap, date: model.now, canvas: geo.size, layout: layout)
                    }
                    if layout.placed.isEmpty {
                        Text("Add a widget from Widgets in the menu bar.")
                            .font(.callout)
                            .foregroundStyle(DS.Palette.textMuted)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
            }
            .coordinateSpace(.named("desk"))
        }
        .overlay(alignment: .top) {
            DeskMenuBar(layout: layout, prefs: prefs)
        }
        // Settings opens as a dialog: the whole desk blurs and dims behind it.
        .blur(radius: settingsTab == nil ? 0 : 8)
        .overlay {
            if let tab = settingsTab {
                SettingsDialog(tab: tab)
                    .transition(.opacity.combined(with: .scale(scale: 0.98)))
            }
        }
        .ignoresSafeArea()
        .frame(minWidth: 640, minHeight: 440)
        .environment(\.colorScheme, .dark)
    }
}

/// One widget on the desk: drag it anywhere, right-click to remove.
struct DeskWidgetView: View {
    let item: PlacedWidget
    let snapshot: WidgetSnapshot
    let date: Date
    let canvas: CGSize
    let layout: DeskLayout

    @GestureState private var drag: CGSize = .zero
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let size = item.kind.size
        let resting = DeskLayout.clamp(item.origin, size: size, canvas: canvas)
        let dragging = drag != .zero

        DeskCard(size: size) {
            switch item.kind {
            case .today: TodayWidgetView(snapshot: snapshot, date: date)
            case .sales: SalesWidgetView(snapshot: snapshot, date: date)
            case .accounts: AccountsWidgetView(snapshot: snapshot, date: date)
            }
        }
        .scaleEffect(dragging && !reduceMotion ? 1.03 : 1)
        .shadow(color: dragging ? DS.Elevation.lifted.color : .clear, radius: DS.Elevation.lifted.radius, y: DS.Elevation.lifted.y)
        .animation(DS.Motion.quick, value: dragging)
        .offset(x: resting.x + drag.width, y: resting.y + drag.height)
        .gesture(
            DragGesture(minimumDistance: 3, coordinateSpace: .named("desk"))
                .updating($drag) { value, state, _ in state = value.translation }
                .onChanged { _ in layout.bringToFront(item.kind) }
                .onEnded { value in
                    layout.move(item.kind,
                                to: CGPoint(x: resting.x + value.translation.width, y: resting.y + value.translation.height),
                                within: canvas)
                }
        )
        .contextMenu {
            Button("Remove \(item.kind.title) Widget") { withAnimation { layout.remove(item.kind) } }
        }
        .transition(.scale(scale: 0.9).combined(with: .opacity))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(item.kind.title) widget")
    }
}

/// The desk's menu bar, laid out like the Mac's: brand and menus on the left, status and the
/// clock on the right. Sits behind the window's traffic lights, which share its height.
struct DeskMenuBar: View {
    static let height: CGFloat = 28

    @Environment(AppModel.self) private var model
    let layout: DeskLayout
    @Bindable var prefs: Preferences

    var body: some View {
        HStack(spacing: 2) {
            Button { model.showDesk() } label: { Logomark(size: 15).padding(.horizontal, 8) }
                .buttonStyle(.plain)
                .help("Desk")

            BarMenu("Band Alerts", bold: true) {
                Button("Desk") { model.showDesk() }
                Button("Settings…") { model.showSettings() }.keyboardShortcut(",")
                Divider()
                Button("Quit Band Alerts") { NSApp.terminate(nil) }.keyboardShortcut("q")
            }
            BarMenu("Widgets") {
                ForEach(DeskWidgetKind.allCases) { kind in
                    let onDesk = !layout.missing.contains(kind)
                    Button(onDesk ? "Remove \(kind.title)" : "Add \(kind.title)") {
                        withAnimation(DS.Motion.standard) { onDesk ? layout.remove(kind) : layout.add(kind) }
                    }
                }
                Divider()
                Button("Reset Layout") { withAnimation(DS.Motion.standard) { layout.reset() } }
            }
            BarMenu("Sales") {
                Button("Refresh Now") { model.refreshNow() }.keyboardShortcut("r")
                Button("Show Sample Sale") { model.showSampleSale() }
                Toggle("Play Sale Sound", isOn: $prefs.saleSound)
            }
            BarMenu("View") {
                Picker("Background", selection: $prefs.deskBackground) {
                    ForEach(Preferences.DeskBackground.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.inline)
            }

            Spacer(minLength: DS.Space.group)

            statusItems
        }
        .padding(.leading, layout.isFullScreen ? 6 : 76)     // clear of the traffic lights
        .padding(.trailing, 12)
        .frame(height: Self.height)
        .frame(maxWidth: .infinity)
        .background(DS.Palette.ground.opacity(0.72))
        .background(.ultraThinMaterial)
        .overlay(alignment: .bottom) { Rectangle().fill(DS.Palette.border).frame(height: DS.hairline) }
        .font(DS.Typography.title)
        .foregroundStyle(DS.Palette.text)
    }

    @ViewBuilder private var statusItems: some View {
        HStack(spacing: DS.Space.inset) {
            if !model.accounts.isEmpty {
                let s = model.summary
                if model.isPaused {
                    Text("Paused").foregroundStyle(DS.Palette.textMuted)
                } else if s.totalIsStale || s.totalIsIncomplete {
                    Label("Couldn't refresh", systemImage: "exclamationmark.triangle.fill").foregroundStyle(DS.Palette.warning)
                }
                if !model.sales.isEmpty {
                    Text("\(model.sales.count)\(model.salesHaveMore ? "+" : "") \(model.sales.count == 1 ? "sale" : "sales")")
                        .foregroundStyle(DS.Palette.textMuted)
                }
                Text(s.formattedTotal ?? "—").monospacedDigit()
            }
            Button { model.showSettings() } label: { Image(systemName: "gearshape") }
                .buttonStyle(.plain)
                .help("Settings")
            TimelineView(.everyMinute) { context in
                // Like the Mac's clock: "Fri Nov 27  10:18 AM".
                HStack(spacing: DS.Space.related) {
                    Text(context.date.formatted(.dateTime.weekday(.abbreviated))
                         + " " + context.date.formatted(.dateTime.month(.abbreviated).day()))
                    Text(context.date.formatted(date: .omitted, time: .shortened))
                }
                .monospacedDigit()
            }
        }
        .font(DS.Typography.menu)
        .lineLimit(1)
    }
}

/// One title in the desk's menu bar. Highlights like a Mac menu title.
struct BarMenu<Content: View>: View {
    let title: String
    var bold = false
    @ViewBuilder var content: Content
    @State private var hovering = false

    init(_ title: String, bold: Bool = false, @ViewBuilder content: () -> Content) {
        self.title = title
        self.bold = bold
        self.content = content()
    }

    var body: some View {
        Menu { content } label: {
            Text(title).font(bold ? DS.Typography.menuBold : DS.Typography.menu)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(hovering ? DS.Palette.raised : .clear, in: .rect(cornerRadius: 5))
        .onHover { hovering = $0 }
    }
}

/// First run: nothing to show until a Stripe key is added.
struct ConnectCard: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(spacing: 14) {
            Logomark(size: 64)
            Text("Connect Stripe to fill your desk")
                .font(DS.Typography.heading)
                .foregroundStyle(DS.Palette.text)
            Text("Add a restricted key and Band Alerts shows today's total, MRR and every sale as it happens.")
                .font(DS.Typography.body)
                .foregroundStyle(DS.Palette.textMuted)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 300)
            Button("Add Stripe Key…") { model.showSettings() }
                .controlSize(.large)
                .keyboardShortcut(.defaultAction)
        }
        .padding(DS.Space.group + 4)
        .background(DS.Palette.surface, in: .rect(cornerRadius: DS.Radius.card, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: DS.Radius.card, style: .continuous).strokeBorder(DS.Palette.border, lineWidth: DS.hairline))
        .elevation(DS.Elevation.card)
    }
}

/// The desk surface: Band Alerts' dark desk with a faint dot grid, or the Mac's own wallpaper.
struct DeskBackground: View {
    let style: Preferences.DeskBackground

    var body: some View {
        switch style {
        case .wallpaper:
            if let image = Self.wallpaper() {
                Image(nsImage: image).resizable().scaledToFill()
                    .overlay(DS.Palette.ground.opacity(0.2))
            } else {
                bands
            }
        case .bands:
            bands
        }
    }

    private var bands: some View {
        ZStack {
            LinearGradient(colors: [DS.Palette.surface, DS.Palette.ground], startPoint: .top, endPoint: .bottom)
            Canvas { ctx, size in
                let step: CGFloat = 24
                for x in stride(from: step / 2, to: size.width, by: step) {
                    for y in stride(from: step / 2, to: size.height, by: step) {
                        ctx.fill(Path(ellipseIn: CGRect(x: x - 0.75, y: y - 0.75, width: 1.5, height: 1.5)),
                                 with: .color(DS.Palette.border.opacity(0.6)))
                    }
                }
            }
        }
    }

    private static func wallpaper() -> NSImage? {
        guard let screen = NSScreen.main, let url = NSWorkspace.shared.desktopImageURL(for: screen) else { return nil }
        return NSImage(contentsOf: url)
    }
}

// MARK: Window

@MainActor
final class DeskWindowController: NSObject, NSWindowDelegate {
    private var window: NSWindow?
    private weak var layout: DeskLayout?

    func windowWillEnterFullScreen(_ notification: Notification) { layout?.isFullScreen = true }
    func windowWillExitFullScreen(_ notification: Notification) { layout?.isFullScreen = false }

    func show(model: AppModel, layout: DeskLayout, prefs: Preferences) {
        if window == nil {
            let host = NSHostingController(rootView: DeskView(layout: layout, prefs: prefs).environment(model))
            host.sizingOptions = []
            let w = NSWindow(contentViewController: host)
            w.title = "Band Alerts"
            w.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
            w.titlebarAppearsTransparent = true
            w.titleVisibility = .hidden
            w.isMovableByWindowBackground = false
            w.backgroundColor = NSColor(DS.Palette.ground)
            w.appearance = NSAppearance(named: .darkAqua)
            w.collectionBehavior = [.fullScreenPrimary]
            w.isReleasedWhenClosed = false
            w.setFrameAutosaveName("bandalerts.desk")
            w.delegate = self
            self.layout = layout
            if w.frame.width < 700, let screen = NSScreen.main?.visibleFrame {
                let size = CGSize(width: min(1180, screen.width * 0.85), height: min(760, screen.height * 0.85))
                w.setFrame(CGRect(x: screen.midX - size.width / 2, y: screen.midY - size.height / 2,
                                  width: size.width, height: size.height), display: false)
            }
            window = w
        }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }
}
