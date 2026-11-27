#if DEBUG
import BandalertsCore
import SwiftUI

/// Development only: every token on one sheet, rendered by `--render-widgets` to check the system.
struct DesignSystemSpecimen: View {
    let sample: Sale

    private let colors: [(String, Color, String)] = [
        ("ground", DS.Palette.ground, "#0C0A09"), ("surface", DS.Palette.surface, "#171413"),
        ("raised", DS.Palette.raised, "#231F1E"), ("border", DS.Palette.border, "#363230"),
        ("text", DS.Palette.text, "#F7F4F4"), ("textMuted", DS.Palette.textMuted, "#9D9795"),
        ("textFaint", DS.Palette.textFaint, "#76706E"), ("brand", DS.Palette.brand, "#FF4D00"),
        ("brandLight", DS.Palette.brandLight, "#FF8A52"), ("action", DS.Palette.action, "#D63B00"),
        ("warning", DS.Palette.warning, "#F7B83D"), ("danger", DS.Palette.danger, "#F55A7D"),
    ]
    private let type: [(String, Font, String)] = [
        ("display 32 bold rounded", DS.Typography.display, "$908.40"),
        ("amountHero 24 bold rounded", DS.Typography.amountHero, "+$49"),
        ("heading 17 semibold", DS.Typography.heading, "Connect Stripe to fill your desk"),
        ("amount 15 semibold rounded", DS.Typography.amount, "$490"),
        ("title 13 semibold", DS.Typography.title, "Sarah · Austin"),
        ("body 12", DS.Typography.body, "No sales yet today."),
        ("metric 12 medium rounded", DS.Typography.metric, "MRR $4,210"),
        ("small 11", DS.Typography.small, "Pro monthly · Main product"),
        ("label 11 semibold", DS.Typography.label, "Latest sales"),
        ("caption 10", DS.Typography.caption, "10:09 AM"),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.group) {
            HStack(spacing: DS.Space.related) {
                Logomark(size: 28)
                Text("Band Alerts design system").font(DS.Typography.heading).foregroundStyle(DS.Palette.text)
            }
            section("Colour roles") {
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(150), spacing: DS.Space.item), count: 6), spacing: DS.Space.item) {
                    ForEach(colors, id: \.0) { name, color, hex in
                        VStack(alignment: .leading, spacing: DS.Space.tight) {
                            RoundedRectangle(cornerRadius: DS.Radius.tile).fill(color).frame(height: 44)
                                .overlay(RoundedRectangle(cornerRadius: DS.Radius.tile).strokeBorder(DS.Palette.border, lineWidth: DS.hairline))
                            Text(name).font(DS.Typography.label).foregroundStyle(DS.Palette.text)
                            Text(hex).font(DS.Typography.caption).foregroundStyle(DS.Palette.textMuted)
                        }
                    }
                }
            }
            HStack(alignment: .top, spacing: DS.Space.desk) {
                section("Type roles") {
                    VStack(alignment: .leading, spacing: DS.Space.item) {
                        ForEach(type, id: \.0) { name, font, sample in
                            HStack(alignment: .firstTextBaseline, spacing: DS.Space.inset) {
                                Text(name).font(DS.Typography.caption).foregroundStyle(DS.Palette.textFaint).frame(width: 170, alignment: .leading)
                                Text(sample).font(font).foregroundStyle(DS.Palette.text).monospacedDigit()
                            }
                        }
                    }
                }
                VStack(alignment: .leading, spacing: DS.Space.group) {
                    section("Space") {
                        HStack(alignment: .bottom, spacing: DS.Space.inset) {
                            ForEach([("tight", DS.Space.tight), ("related", DS.Space.related), ("item", DS.Space.item),
                                     ("inset", DS.Space.inset), ("group", DS.Space.group), ("desk", DS.Space.desk)], id: \.0) { name, v in
                                VStack(spacing: DS.Space.tight) {
                                    Rectangle().fill(DS.Palette.brand).frame(width: v, height: v)
                                    Text("\(name) \(Int(v))").font(DS.Typography.caption).foregroundStyle(DS.Palette.textMuted)
                                }
                            }
                        }
                    }
                    section("Controls") {
                        HStack(spacing: DS.Space.item) {
                            Button("Add Stripe Key…") {}.buttonStyle(.borderedProminent).controlSize(.large)
                            Button("Show Sample Sale") {}.controlSize(.large)
                        }
                        .tint(DS.Palette.action)
                    }
                    section("Status") {
                        VStack(alignment: .leading, spacing: DS.Space.tight) {
                            Label("Couldn't refresh · 10:09 AM", systemImage: "exclamationmark.triangle.fill").foregroundStyle(DS.Palette.warning)
                            Label("Stripe 401: invalid key", systemImage: "xmark.octagon.fill").foregroundStyle(DS.Palette.danger)
                        }
                        .font(DS.Typography.body)
                    }
                }
            }
            section("Components") {
                HStack(alignment: .top, spacing: DS.Space.inset) {
                    SaleBannerView(content: .sale(sample, showAccount: true)) {}
                        .frame(width: 440, height: 128)
                        .padding(-30)
                        .padding(.top, 30)
                }
            }
        }
        .padding(DS.Space.desk)
        .frame(width: 1060, alignment: .topLeading)
        .background(DS.Palette.ground)
        .environment(\.colorScheme, .dark)
    }

    private func section<C: View>(_ title: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: DS.Space.item) {
            Text(title).font(DS.Typography.label).foregroundStyle(DS.Palette.textMuted)
            content()
        }
    }
}
#endif
