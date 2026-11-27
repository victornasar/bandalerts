import SwiftUI

/// Band Alerts design system. Views use these semantic tokens, never raw values.
/// Values, contrast pairs and the rules for using them: DESIGN-SYSTEM.md.
enum DS {
    // MARK: Primitives (only referenced from the semantic tokens below)

    /// The brand. oklch(0.668 0.224 37). From the logomark and app icon.
    fileprivate static let bandOrange = Color(hex: 0xFF4D00)
    /// Deep brand orange for orange surfaces that carry text. oklch(0.581 0.199 36). White on it: 4.68:1.
    fileprivate static let bandOrangeDeep = Color(hex: 0xD63B00)
    /// Light brand orange for highlights on dark. oklch(0.76 0.146 37).
    fileprivate static let bandOrangeLight = Color(hex: 0xFF8A52)
    /// Warm "ink" neutrals on the brand hue (chroma ≤ 0.008), so the greys belong to the orange.
    fileprivate static let ink950 = Color(hex: 0x0C0A09)
    fileprivate static let ink900 = Color(hex: 0x171413)
    fileprivate static let ink850 = Color(hex: 0x231F1E)
    fileprivate static let ink700 = Color(hex: 0x363230)
    fileprivate static let ink500 = Color(hex: 0x76706E)
    fileprivate static let ink400 = Color(hex: 0x9D9795)
    fileprivate static let ink50 = Color(hex: 0xF7F4F4)
    fileprivate static let amber = Color(hex: 0xF7B83D)
    fileprivate static let rose = Color(hex: 0xF55A7D)

    // MARK: Colour roles

    enum Palette {
        /// The desk behind the widgets.
        static let ground = ink950
        /// Widget cards and other solid surfaces on the desk.
        static let surface = ink900
        /// Controls and hover states that sit on a surface.
        static let raised = ink850
        /// Hairline edges and dividers.
        static let border = ink700

        /// Primary text and figures. 16.8:1 on surface.
        static let text = ink50
        /// Labels and secondary lines. 6.4:1 on surface.
        static let textMuted = ink400
        /// Timestamps and other tertiary text, never body copy. 3.8:1 on surface.
        static let textFaint = ink500

        /// The brand mark colour: logo, sale bands, new-sale ticks. 5.5:1 on surface.
        static let brand = bandOrange
        /// The newest band, for a moment after a sale lands.
        static let brandLight = bandOrangeLight
        /// Buttons, toggles, focus, and orange surfaces with text (the sale card). White on it: 4.68:1.
        static let action = bandOrangeDeep
        static let onAction = Color.white

        /// A renewal: a sale, but not a new one. 3.8:1 on surface (meaningful graphic).
        static let renewal = ink500
        /// Something needs attention, said in words alongside. 10.4:1 on surface.
        static let warning = amber
        /// Something failed. 5.8:1 on surface.
        static let danger = rose
    }

    // MARK: Type roles (SF Pro for words, SF Pro Rounded for money)

    enum Typography {
        /// Today's total.
        static let display = Font.system(size: 32, weight: .bold, design: .rounded)
        /// The amount on the sale card.
        static let amountHero = Font.system(size: 24, weight: .bold, design: .rounded)
        /// Amounts in lists.
        static let amount = Font.system(size: 15, weight: .semibold, design: .rounded)
        /// A total under a list.
        static let amountStrong = Font.system(size: 15, weight: .bold, design: .rounded)
        /// Secondary figures (MRR).
        static let metric = Font.system(size: 12, weight: .medium, design: .rounded)
        /// Screen headings (the Connect card).
        static let heading = Font.system(size: 17, weight: .semibold)
        /// Desk menu bar titles and status, like the Mac's menu bar.
        static let menu = Font.system(size: 13, weight: .medium)
        static let menuBold = Font.system(size: 13, weight: .bold)
        /// Names and row titles.
        static let title = Font.system(size: 13, weight: .semibold)
        static let body = Font.system(size: 12)
        static let bodyMedium = Font.system(size: 12, weight: .medium)
        /// Row subtitles.
        static let small = Font.system(size: 11)
        /// Widget headers and field labels.
        static let label = Font.system(size: 11, weight: .semibold)
        /// Timestamps and status lines.
        static let caption = Font.system(size: 10)
    }

    // MARK: Space (named by relationship)

    enum Space {
        /// Inside one element: icon to its label.
        static let tight: CGFloat = 4
        /// Between lines that belong together.
        static let related: CGFloat = 8
        /// Between items in a list.
        static let item: CGFloat = 10
        /// Inside a card: content to edge.
        static let inset: CGFloat = 16
        /// Between groups.
        static let group: CGFloat = 24
        /// Desk margin and widget spacing.
        static let desk: CGFloat = 40
    }

    // MARK: Shape

    enum Radius {
        /// Widget cards and the Connect card.
        static let card: CGFloat = 24
        /// The sale card.
        static let banner: CGFloat = 20
        /// Small tiles (the logomark tile on the sale card).
        static let tile: CGFloat = 10
        /// Bands and ticks.
        static let mark: CGFloat = 2
    }

    /// Hairline used for card edges.
    static let hairline: CGFloat = 0.5

    // MARK: Elevation

    enum Elevation {
        /// A widget resting on the desk.
        static let card = (color: Color.black.opacity(0.45), radius: CGFloat(16), y: CGFloat(8))
        /// A widget being dragged.
        static let lifted = (color: Color.black.opacity(0.35), radius: CGFloat(24), y: CGFloat(16))
        /// The sale card, over any app.
        static let banner = (color: Color.black.opacity(0.4), radius: CGFloat(14), y: CGFloat(8))
    }

    // MARK: Motion

    enum Motion {
        static let quick = Animation.spring(duration: 0.25)
        static let standard = Animation.spring(duration: 0.35)
        /// A band dropping onto the stack.
        static let band = Animation.spring(duration: 0.55, bounce: 0.3)
        /// Sale card in and out (AppKit timings, seconds).
        static let saleIn: Double = 0.45
        static let saleOut: Double = 0.3
        static let saleHold: Double = 5
    }
}

extension Color {
    /// sRGB from 0xRRGGBB.
    init(hex: UInt32) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
    }
}

extension View {
    func elevation(_ e: (color: Color, radius: CGFloat, y: CGFloat)) -> some View {
        shadow(color: e.color, radius: e.radius, y: e.y)
    }
}
