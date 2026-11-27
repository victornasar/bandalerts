import AppKit
import BandalertsCore
import SwiftUI

@main
struct BandalertsApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        MenuBarExtra {
            MenuContent(openDesk: appDelegate.showDesk)
                .environment(appDelegate.model)
        } label: {
            MenuBarLabel(model: appDelegate.model)
        }
        .menuBarExtraStyle(.menu)
        .commands {
            CommandGroup(replacing: .appSettings) {
                Button("Settings…") { appDelegate.model.showSettings() }
                    .keyboardShortcut(",")
            }
            CommandGroup(replacing: .newItem) {}
            CommandMenu("Desk") {
                Button("Show Desk") { appDelegate.model.showDesk() }
                    .keyboardShortcut("0")
                Button("Refresh Now") { appDelegate.model.refreshNow() }
                    .keyboardShortcut("r")
                Divider()
                Button("Show Sample Sale") { appDelegate.showSampleSale() }
                Button("Show Today's Summary") { appDelegate.model.showSummary() }
            }
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = AppModel()
    private lazy var banner = SaleBannerController(prefs: model.prefs)
    private let desk = DeskWindowController()
    private var summaryTimer: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        #if DEBUG
        if let i = CommandLine.arguments.firstIndex(of: "--render-widgets"), i + 1 < CommandLine.arguments.count {
            renderWidgets(to: URL(fileURLWithPath: CommandLine.arguments[i + 1]))
            NSApp.terminate(nil)
            return
        }
        #endif
        model.onNewSales = { [weak self] sales in
            guard let self else { return }
            banner.show(sales, multipleAccounts: model.accounts.count > 1)
        }
        model.showSampleSale = { [weak self] in self?.showSampleSale() }
        model.onGoal = { [weak self] event, currency in
            guard let self else { return }
            let next = model.mrrGoal.map { Goals.mrrTarget(for: $0.current, custom: model.prefs.mrrGoal) }
            banner.show(SummaryText.goalCard(event, currency: currency, nextTarget: next))
        }
        model.onSummaryDue = { [weak self] summary in self?.banner.show(.summary(summary)) }
        banner.onOpenSummary = { [weak self] in self?.model.showSummary() }
        // Every minute, not only after refreshes (they pause during sleep, and could stall):
        // the evening summary, and the clock that marks old data stale.
        summaryTimer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.model.tick() }
        }
        model.revealWindow = { [weak self] in self?.showDesk() }
        model.start()
        showDesk()
    }

    /// Closing the desk keeps Band Alerts running: the menu bar total and sale cards carry on.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    /// Clicking the Dock icon brings the desk back.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag { showDesk() }
        return true
    }

    /// Brings the Band Alerts window forward (whatever screen it's on).
    func showDesk() {
        desk.show(model: model, layout: model.layout, prefs: model.prefs)
    }

    /// Lets you see and hear the sale card without waiting for a real sale. Clearly marked as a sample.
    func showSampleSale() {
        let sample = Sale(id: "sample-\(UUID().uuidString)", accountLabel: model.accounts.first?.label ?? "Band Alerts",
                          amount: 4900, currency: "usd", created: .now, kind: .new,
                          customerFirstName: "Sample", place: "Austin, US", plan: "Pro monthly")
        banner.show([sample], multipleAccounts: false)
    }

    #if DEBUG
    /// Development only: draws the desk and the sale card with sample data to PNGs so the design can be checked.
    private func renderWidgets(to dir: URL) {
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        func save<V: View>(_ view: V, _ name: String) {
            let r = ImageRenderer(content: view)
            r.scale = 2
            guard let cg = r.cgImage else { return }
            let rep = NSBitmapImageRep(cgImage: cg)
            try? rep.representation(using: .png, properties: [:])?.write(to: dir.appendingPathComponent(name + ".png"))
        }
        let layout = DeskLayout(preview: DeskLayout.defaultLayout)
        model.loadRenderSample(salesCount: 5)
        save(DeskView(layout: layout, prefs: model.prefs).environment(model).frame(width: 1000, height: 640), "desk")
        let empty = AppModel()
        save(DeskView(layout: layout, prefs: model.prefs).environment(empty).frame(width: 1000, height: 640), "desk-empty")
        save(SaleBannerView(content: .sale(model.sales[0], showAccount: true)) {}.frame(width: 440, height: 128)
            .background(Color(white: 0.2)), "banner")
        save(MenuBarLabel(model: model).padding(6), "menubar")
        save(DesignSystemSpecimen(sample: model.sales[0]), "specimen")
        let mrr = Goals.Progress(current: 421_000, target: 500_000), daily = Goals.Progress(current: 90_840, target: 100_000)
        save(DeskCard(size: DeskWidgetKind.goal.baseSize(.regular)) { GoalWidgetView(mrr: mrr, daily: daily, currency: "usd") }
            .padding(DS.Space.group).background(DS.Palette.ground), "goal")
        save(HStack(alignment: .top, spacing: DS.Space.group) {
            ForEach(WidgetSize.allCases) { size in
                DeskCard(size: DeskWidgetKind.today.baseSize(size)) { TodayWidgetView(snapshot: self.model.widgetSnapshot, date: .now) }
                    .scaleEffect(DeskWidgetKind.today.scale(size), anchor: .topLeading)
                    .frame(width: DeskWidgetKind.today.frame(size).width, height: DeskWidgetKind.today.frame(size).height, alignment: .topLeading)
            }
            DeskCard(size: DeskWidgetKind.sales.baseSize(.large)) { SalesWidgetView(snapshot: model.widgetSnapshot, date: .now, maxRows: 6) }
        }.padding(DS.Space.group).background(DS.Palette.ground), "sizes")
        save(SaleBannerView(content: SummaryText.goalCard(.mrrMilestone(500_000), currency: "usd", nextTarget: 1_000_000)) {}
            .frame(width: 440, height: 128).background(DS.Palette.ground), "banner-goal")
        let day = DaySummary(total: 90_840, currency: "usd", salesCount: 14, salesHaveMore: false, bestAccount: "Main product",
                             topCountry: "US", mrrGoal: mrr)
        save(SaleBannerView(content: .summary(day)) {}.frame(width: 440, height: 128).background(DS.Palette.ground), "banner-summary")
        model.screen = .settings(.desk)
        save(DeskView(layout: layout, prefs: model.prefs).environment(model).frame(width: 1180, height: 760), "settings")
        model.screen = .desk
        for (name, view) in [("settings-desk", AnyView(DeskSettingsView())), ("settings-sales", AnyView(SalesSettingsView())),
                             ("settings-accounts", AnyView(AccountsSettingsView()))] {
            save(view.environment(model).frame(width: 600).padding(DS.Space.group).background(DS.Palette.ground)
                .environment(\.colorScheme, .dark), name)
        }
    }
    #endif
}
