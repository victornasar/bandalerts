import AppKit
import BandalertsCore
import SwiftUI

/// Shows each new sale as an orange band that slides down from the top of the screen, holds for
/// five seconds and slides back up. Sales that arrive together queue; a burst of more than three
/// collapses into one summary card so the screen doesn't fill with cards.
@MainActor
final class SaleBannerController {
    static let holdSeconds = DS.Motion.saleHold
    private static let size = CGSize(width: 380, height: 68)
    private static let margin: CGFloat = 30            // room for the card's shadow

    private let prefs: Preferences
    private var queue: [BannerContent] = []
    private var showing = false
    private var panel: NSPanel?
    private var host: NSHostingView<SaleBannerView>?
    private var dismissTask: Task<Void, Never>?

    init(prefs: Preferences) { self.prefs = prefs }

    /// What a click on a summary card does (opens the summary on the desk).
    var onOpenSummary: () -> Void = {}

    /// A goal was crossed, or the evening summary is due: one card, same slide.
    func show(_ content: BannerContent) {
        queue.append(content)
        if !showing { next() }
    }

    func show(_ sales: [Sale], multipleAccounts: Bool) {
        if sales.count > 3 {
            queue.append(.burst(sales))
        } else {
            queue += sales.map { .sale($0, showAccount: multipleAccounts) }
        }
        if !showing { next() }
    }

    private func next() {
        guard !queue.isEmpty else { showing = false; return }
        showing = true
        let content = queue.removeFirst()
        let panel = self.panel ?? makePanel()
        host?.rootView = SaleBannerView(content: content) { [weak self] in
            if case .summary = content { self?.onOpenSummary() }
            self?.dismiss()
        }

        guard let screen = NSScreen.main else { return }
        let w = Self.size.width + Self.margin * 2, h = Self.size.height + Self.margin * 2
        let x = screen.frame.midX - w / 2
        let shown = CGRect(x: x, y: screen.visibleFrame.maxY - h + Self.margin - 6, width: w, height: h)
        let hidden = shown.offsetBy(dx: 0, dy: h)
        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion

        panel.setFrame(reduceMotion ? shown : hidden, display: false)
        panel.alphaValue = reduceMotion ? 0 : 1
        panel.orderFrontRegardless()
        if prefs.saleSound { NSSound(named: "Glass")?.play() }
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = reduceMotion ? 0.2 : DS.Motion.saleIn
            ctx.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0.9, 0.25, 1.05)
            if reduceMotion { panel.animator().alphaValue = 1 } else { panel.animator().setFrame(shown, display: true) }
        }

        dismissTask = Task { [weak self] in
            // The summary has more to read, so it stays twice as long.
            let hold: Double = if case .summary = content { Self.holdSeconds * 2 } else { Self.holdSeconds }
            try? await Task.sleep(for: .seconds(hold))
            guard !Task.isCancelled else { return }
            self?.dismiss()
        }
    }

    private func dismiss() {
        dismissTask?.cancel()
        guard let panel else { return }
        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let away = panel.frame.offsetBy(dx: 0, dy: panel.frame.height)
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = reduceMotion ? 0.2 : DS.Motion.saleOut
            ctx.timingFunction = CAMediaTimingFunction(name: .easeIn)
            if reduceMotion { panel.animator().alphaValue = 0 } else { panel.animator().setFrame(away, display: true) }
        } completionHandler: { [weak self] in
            Task { @MainActor in
                panel.orderOut(nil)
                self?.next()
            }
        }
    }

    private func makePanel() -> NSPanel {
        let w = Self.size.width + Self.margin * 2, h = Self.size.height + Self.margin * 2
        let p = NSPanel(contentRect: CGRect(x: 0, y: 0, width: w, height: h),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.level = .statusBar
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        p.hidesOnDeactivate = false
        p.isReleasedWhenClosed = false
        let host = NSHostingView(rootView: SaleBannerView(content: .burst([])) {})
        host.sizingOptions = []
        p.contentView = host
        self.host = host
        self.panel = p
        return p
    }
}

enum BannerContent {
    case sale(Sale, showAccount: Bool)
    case burst([Sale])
    /// A goal was crossed: the title says which, the subtitle what's next.
    case goal(title: String, subtitle: String)
    /// The evening summary; clicking it opens the full summary on the desk.
    case summary(DaySummary)
}

struct SaleBannerView: View {
    let content: BannerContent
    var onTap: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            BandMark()
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(DS.Typography.title)
                Text(subtitle).font(DS.Typography.body)
            }
            .lineLimit(1)
            Spacer(minLength: 8)
            Text(amount)
                .font(DS.Typography.amountHero)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .foregroundStyle(DS.Palette.onAction)
        .padding(.leading, 14)
        .padding(.trailing, 18)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // Deep brand orange: white text on it passes 4.5:1 (the bright brand orange doesn't).
        .background(DS.Palette.action, in: .rect(cornerRadius: DS.Radius.banner, style: .continuous))
        .shadow(color: DS.Palette.brand.opacity(0.3), radius: 16, y: 8)
        .elevation(DS.Elevation.banner)
        .padding(30)
        .contentShape(.rect)
        .onTapGesture(perform: onTap)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }

    private var title: String {
        switch content {
        case let .sale(s, _): SaleText.who(s, fullPlace: true)
        case let .burst(sales): "\(sales.count) new sales"
        case let .goal(title, _): title
        case let .summary(d): "Today: \(d.salesCount)\(d.salesHaveMore ? "+" : "") \(d.salesCount == 1 ? "sale" : "sales")"
        }
    }

    private var subtitle: String {
        switch content {
        case let .sale(s, showAccount): SaleText.what(s, showAccount: showAccount)
        case let .burst(sales):
            Set(sales.map(\.accountLabel)).sorted().joined(separator: " · ")
        case let .goal(_, subtitle): subtitle
        case let .summary(d): SummaryText.headline(d)
        }
    }

    /// "+$49"; a burst sums per currency and shows the largest.
    private var amount: String {
        switch content {
        case let .sale(s, _): "+" + Money.formatShort(s.amount, currency: s.currency)
        case let .burst(sales):
            Dictionary(grouping: sales, by: \.currency)
                .map { ($0.key, $0.value.reduce(0) { $0 + $1.amount }) }
                .max { $0.1 < $1.1 }
                .map { "+" + Money.formatShort($0.1, currency: $0.0) } ?? ""
        case .goal: ""
        case let .summary(d): d.total.map { Money.formatShort($0, currency: d.currency) } ?? "—"
        }
    }
}

/// The logomark in white on a darker tile.
struct BandMark: View {
    var body: some View {
        Image(nsImage: BrandImages.menuBarIcon())
            .renderingMode(.template)
            .resizable()
            .scaledToFit()
            .foregroundStyle(DS.Palette.onAction)
            .frame(width: 22, height: 22)
            .frame(width: 38, height: 38)
        .background(DS.Palette.ground.opacity(0.2), in: .rect(cornerRadius: DS.Radius.tile, style: .continuous))
        .accessibilityHidden(true)
    }
}

/// Short descriptions of the day summary, shared by the card and the summary dialog.
enum SummaryText {
    /// The one fact that fits on the card: distance to the MRR goal, else the best account, else the top country.
    static func headline(_ d: DaySummary) -> String {
        if let g = d.mrrGoal, !g.isReached {
            return "\(Money.formatShort(g.remaining, currency: d.currency)) to \(Money.formatShort(g.target, currency: d.currency)) MRR"
        }
        if let best = d.bestAccount { return "Best: \(best)" }
        if let c = d.topCountry { return "Top country: \(c)" }
        return "Click to see your day"
    }

    static func goalCard(_ event: GoalEvent, currency: String, nextTarget: Int64?) -> BannerContent {
        switch event {
        case let .mrrMilestone(m):
            .goal(title: "You crossed \(Money.formatShort(m, currency: currency)) MRR",
                  subtitle: nextTarget.map { "Next milestone: \(Money.formatShort($0, currency: currency))" } ?? "Goal reached")
        case let .dailyGoal(g):
            .goal(title: "Daily goal reached: \(Money.formatShort(g, currency: currency))",
                  subtitle: "Everything from here is extra today")
        }
    }
}
