import AppKit
import BandalertsCore
import Observation
import SwiftUI

// MARK: Widget kinds and layout

/// The widgets that can live on the desk. Each appears at most once.
enum DeskWidgetKind: String, Codable, CaseIterable, Identifiable {
    case today, sales, accounts, goal
    var id: String { rawValue }

    var title: String {
        switch self {
        case .today: "Today"
        case .sales: "Latest Sales"
        case .accounts: "Accounts"
        case .goal: "Goals"
        }
    }

    /// Drawing size before scaling. Lists grow taller when Large so they show more rows.
    func baseSize(_ size: WidgetSize) -> CGSize {
        switch (self, size) {
        case (.today, _): CGSize(width: 170, height: 170)
        case (.sales, .large), (.accounts, .large): CGSize(width: 360, height: 300)
        case (.sales, _), (.accounts, _), (.goal, _): CGSize(width: 360, height: 170)
        }
    }

    /// Compact shrinks everything; Large enlarges the glanceable widgets and lengthens the lists.
    func scale(_ size: WidgetSize) -> CGFloat {
        switch size {
        case .compact: 0.85
        case .regular: 1
        case .large: (self == .sales || self == .accounts) ? 1 : 1.35
        }
    }

    func frame(_ size: WidgetSize) -> CGSize {
        let base = baseSize(size), k = scale(size)
        return CGSize(width: base.width * k, height: base.height * k)
    }

    /// How many rows a list widget shows at this size.
    func rows(_ size: WidgetSize) -> Int {
        switch (self, size) {
        case (.sales, .large): 6
        case (.accounts, .large): 8
        case (.accounts, _): 4
        default: 3
        }
    }
}

enum WidgetSize: String, Codable, CaseIterable, Identifiable {
    case compact, regular, large
    var id: String { rawValue }
    var title: String { rawValue.capitalized }
}

struct PlacedWidget: Codable, Equatable, Identifiable {
    var kind: DeskWidgetKind
    /// Top-left corner on the desk, in points.
    var origin: CGPoint
    var size: WidgetSize = .regular
    var id: DeskWidgetKind { kind }
    var frame: CGSize { kind.frame(size) }

    init(kind: DeskWidgetKind, origin: CGPoint, size: WidgetSize = .regular) {
        self.kind = kind; self.origin = origin; self.size = size
    }

    // Layouts saved before sizes existed have no `size`.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        kind = try c.decode(DeskWidgetKind.self, forKey: .kind)
        origin = try c.decode(CGPoint.self, forKey: .origin)
        size = try c.decodeIfPresent(WidgetSize.self, forKey: .size) ?? .regular
    }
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
            // Layouts saved before the Goals widget existed get it once, below the others.
            if !UserDefaults.standard.bool(forKey: "desk.layout.hasGoal"), !saved.contains(where: { $0.kind == .goal }) {
                placed.append(PlacedWidget(kind: .goal, origin: CGPoint(x: 420, y: 250)))
            }
            UserDefaults.standard.set(true, forKey: "desk.layout.hasGoal")
        } else {
            UserDefaults.standard.set(true, forKey: "desk.layout.hasGoal")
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
        PlacedWidget(kind: .goal, origin: CGPoint(x: 420, y: 250)),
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
        placed[i].origin = Self.clamp(snapped, size: placed[i].frame, canvas: canvas)
        save()
    }

    func size(of kind: DeskWidgetKind) -> WidgetSize {
        placed.first { $0.kind == kind }?.size ?? .regular
    }

    func setSize(_ kind: DeskWidgetKind, _ size: WidgetSize) {
        guard let i = placed.firstIndex(where: { $0.kind == kind }) else { return }
        placed[i].size = size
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
                        DeskWidgetView(item: item, snapshot: snap, date: model.wallClock, canvas: geo.size, layout: layout)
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
        .blur(radius: model.screen == .desk ? 0 : 8)
        .overlay {
            if let tab = settingsTab {
                SettingsDialog(tab: tab)
                    .transition(.opacity.combined(with: .scale(scale: 0.98)))
            } else if model.screen == .summary {
                SummaryDialog()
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

    @Environment(AppModel.self) private var model
    @GestureState private var drag: CGSize = .zero
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let frame = item.frame
        let base = item.kind.baseSize(item.size)
        let rows = item.kind.rows(item.size)
        let resting = DeskLayout.clamp(item.origin, size: frame, canvas: canvas)
        let dragging = drag != .zero

        DeskCard(size: base) {
            switch item.kind {
            case .today: TodayWidgetView(snapshot: snapshot, date: date)
            case .sales: SalesWidgetView(snapshot: snapshot, date: date, maxRows: rows)
            case .accounts: AccountsWidgetView(snapshot: snapshot, date: date, maxRows: rows)
            case .goal: GoalWidgetView(mrr: model.mrrGoal, daily: model.dailyGoal, currency: snapshot.totalCurrency)
            }
        }
        .scaleEffect(item.kind.scale(item.size), anchor: .topLeading)
        .frame(width: frame.width, height: frame.height, alignment: .topLeading)
        .animation(DS.Motion.standard, value: item.size)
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
            Picker("Size", selection: Binding(get: { item.size }, set: { layout.setSize(item.kind, $0) })) {
                ForEach(WidgetSize.allCases) { Text($0.title).tag($0) }
            }
            Divider()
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
    @State private var menus = DeskMenuController()

    var body: some View {
        HStack(spacing: 2) {
            Button { model.showDesk() } label: { Logomark(size: 15).padding(.horizontal, 8) }
                .buttonStyle(.plain)
                .help("Desk")

            ForEach(DeskMenu.allCases) { menu in
                MenuTitle(menu: menu, controller: menus)
            }

            Spacer(minLength: DS.Space.group)

            statusItems
        }
        .coordinateSpace(.named(DeskMenuController.space))
        .background(HostViewReader { menus.hostView = $0 })
        .onAppear { menus.configure(model: model, layout: layout, prefs: prefs) }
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
                if model.visibleAccounts.count != model.accounts.count {
                    Text(model.visibleAccountsTitle)
                        .padding(.horizontal, DS.Space.related)
                        .padding(.vertical, 2)
                        .background(DS.Palette.raised, in: Capsule())
                }
                if model.isPaused {
                    Text("Paused").foregroundStyle(DS.Palette.textMuted)
                } else if model.totalIsStale || s.totalIsIncomplete {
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

// MARK: Summary

/// Today's summary as a dialog over the desk: the evening card, in full.
struct SummaryDialog: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let d = model.daySummary
        ZStack {
            DS.Palette.ground.opacity(0.55)
                .contentShape(.rect)
                .onTapGesture { model.showDesk() }

            VStack(alignment: .leading, spacing: DS.Space.inset) {
                HStack {
                    Logomark(size: 18)
                    Text(Date.now.formatted(.dateTime.weekday(.wide).month(.wide).day()))
                        .font(DS.Typography.label)
                        .foregroundStyle(DS.Palette.textMuted)
                    Spacer()
                    Button { model.showDesk() } label: {
                        Image(systemName: "xmark").font(DS.Typography.label).foregroundStyle(DS.Palette.textMuted)
                    }
                    .buttonStyle(.plain)
                    .keyboardShortcut(.cancelAction)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(d.total.map { Money.format($0, currency: d.currency) } ?? "—")
                        .font(DS.Typography.display)
                        .monospacedDigit()
                        .foregroundStyle(DS.Palette.text)
                    Text(model.visibleAccountsTitle == "All accounts" ? "Today, all accounts" : "Today, \(model.visibleAccountsTitle)")
                        .font(DS.Typography.small)
                        .foregroundStyle(DS.Palette.textMuted)
                }
                VStack(spacing: 0) {
                    row("Sales", d.salesCount == 0 ? "None yet" : "\(d.salesCount)\(d.salesHaveMore ? "+" : "")")
                    if let best = d.bestAccount { row("Best account", best) }
                    row("Top country", d.topCountry ?? "—")
                    if let lastWeek = d.lastWeekByNow, let cutoff = d.lastWeekCutoff, !model.totalIsStale {
                        row(ComparisonText.title(cutoff), Money.format(lastWeek, currency: d.currency))
                    }
                    if let g = d.mrrGoal {
                        row("MRR goal", g.isReached ? "Reached" : "\(Money.formatShort(g.remaining, currency: d.currency)) to \(Money.formatShort(g.target, currency: d.currency))")
                    }
                    if let g = model.dailyGoal {
                        row("Daily goal", g.isReached ? "Reached" : "\(Money.formatShort(g.remaining, currency: d.currency)) to go")
                    }
                }
                .background(DS.Palette.surface, in: .rect(cornerRadius: 10, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(DS.Palette.border, lineWidth: DS.hairline))
            }
            .padding(DS.Space.group)
            .frame(width: 420)
            .background(DS.Palette.ground, in: .rect(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(DS.Palette.border, lineWidth: DS.hairline))
            .shadow(color: .black.opacity(0.5), radius: 40, y: 20)
        }
        .onExitCommand { model.showDesk() }
    }

    private func row(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title).font(DS.Typography.title).foregroundStyle(DS.Palette.textMuted)
            Spacer()
            Text(value).font(DS.Typography.title).foregroundStyle(DS.Palette.text).monospacedDigit()
        }
        .padding(.horizontal, DS.Space.inset)
        .padding(.vertical, DS.Space.item)
        .overlay(alignment: .bottom) { Rectangle().fill(DS.Palette.border).frame(height: DS.hairline) }
    }
}
