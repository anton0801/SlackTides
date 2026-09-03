import SwiftUI

// MARK: - Backgrounds

/// The shallows up top, the deep water underneath. Every day screen sits on this.
struct TideBackground: View {
    var body: some View {
        LinearGradient(colors: [Palette.shallow, Palette.deep],
                       startPoint: .top, endPoint: .bottom)
            .ignoresSafeArea()
    }
}

/// Light, non-interactive game-art flourishes. They only decorate screens and never carry state.
struct SlotAccent: View {
    let asset: String
    var size: CGFloat = 88
    var opacity: Double = 0.22

    var body: some View {
        Image(asset)
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
            .opacity(opacity)
            .allowsHitTesting(false)
    }
}

/// The one dark screen: on the water.
struct NightBackground: View {
    var body: some View {
        LinearGradient(colors: [Palette.nightTop, Palette.nightBottom],
                       startPoint: .top, endPoint: .bottom)
            .ignoresSafeArea()
    }
}

// MARK: - Cards

/// Fill, rounded top corners, wavy bottom edge, thick outline, no shadow.
struct WaveCard<Content: View>: View {
    var horizontalPadding: CGFloat = 18
    var topPadding: CGFloat = 18
    var accent: Color? = nil
    var animateIn: Bool = true
    @ViewBuilder var content: () -> Content

    @Environment(\.tideTheme) private var theme
    @State private var appeared = false
    @State private var phase: CGFloat = 0

    private var shape: WavyBottomShape {
        WavyBottomShape(amplitude: 8, period: 60, cornerRadius: 20, phase: phase)
    }

    var body: some View {
        content()
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, horizontalPadding)
            .padding(.top, topPadding)
            .padding(.bottom, topPadding + 16)
            .background(shape.fill(theme.cardFill))
            .overlay(shape.strokeBorder(accent ?? theme.line, lineWidth: 2.5))
            .offset(y: appeared || !animateIn ? 0 : 20)
            .opacity(appeared || !animateIn ? 1 : 0)
            .onAppear {
                guard animateIn, !appeared else { return }
                withAnimation(.easeOut(duration: 0.34)) { appeared = true }
                withAnimation(.easeInOut(duration: 0.5)) { phase = .pi * 2 }
            }
    }
}

/// Card that reads as a row you can open.
struct TapCard<Content: View>: View {
    var accent: Color? = nil
    let action: () -> Void
    @ViewBuilder var content: () -> Content

    var body: some View {
        Button(action: action) {
            WaveCard(accent: accent) { content() }
        }
        .buttonStyle(PressableCardStyle())
    }
}

struct PressableCardStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
            .animation(.easeOut(duration: 0.14), value: configuration.isPressed)
    }
}

/// The teal circle in the corner of a spot card, carrying that spot's own rating.
struct RatingBubble: View {
    let value: Int?
    var size: CGFloat = 56
    var tint: Color = Palette.teal

    var body: some View {
        ZStack {
            Circle().fill(value == nil ? Palette.anchor.opacity(0.12) : tint)
            if let value {
                Text("\(value)")
                    .font(Typo.numeric(value >= 100 ? 18 : 22, weight: .black))
                    .foregroundStyle(.white)
            } else {
                Text("—")
                    .font(Typo.numeric(20, weight: .black))
                    .foregroundStyle(Palette.anchor.opacity(0.4))
            }
        }
        .frame(width: size, height: size)
    }
}

// MARK: - Buttons

struct PrimaryButtonStyle: ButtonStyle {
    var fill: Color = Palette.coral
    var enabled: Bool = true

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed && enabled
        configuration.label
            .font(Typo.button)
            .textCase(.uppercase)
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .frame(height: 58)
            .background(
                WavyBottomShape(amplitude: 5, period: 60, cornerRadius: 16,
                                flatten: pressed ? 1 : 0)
                    .fill(enabled ? fill : fill.opacity(0.32))
            )
            .offset(y: pressed ? 3 : 0)
            .animation(.easeOut(duration: 0.16), value: pressed)
    }
}

struct PrimaryButton: View {
    let title: String
    var fill: Color = Palette.coral
    var enabled: Bool = true
    let action: () -> Void

    var body: some View {
        Button(action: {
            guard enabled else { return }
            Haptics.tap()
            action()
        }) {
            Text(title)
        }
        .buttonStyle(PrimaryButtonStyle(fill: fill, enabled: enabled))
        .disabled(!enabled)
    }
}

struct SecondaryButton: View {
    let title: String
    var tint: Color? = nil
    let action: () -> Void

    @Environment(\.tideTheme) private var theme

    var body: some View {
        Button(action: {
            Haptics.tap()
            action()
        }) {
            Text(title)
                .font(Typo.button)
                .textCase(.uppercase)
                .foregroundStyle(tint ?? theme.ink)
                .frame(maxWidth: .infinity)
                .frame(height: 54)
                .overlay(
                    RoundedRectangle(cornerRadius: 16)
                        .strokeBorder(tint ?? theme.line, lineWidth: 2.5)
                )
        }
        .buttonStyle(PressableCardStyle())
    }
}

/// The secondary button's face, for use inside a NavigationLink.
struct SecondaryLinkLabel: View {
    let title: String
    var tint: Color? = nil

    @Environment(\.tideTheme) private var theme

    var body: some View {
        Text(title)
            .font(Typo.button)
            .textCase(.uppercase)
            .foregroundStyle(tint ?? theme.ink)
            .frame(maxWidth: .infinity)
            .frame(height: 54)
            .overlay(
                RoundedRectangle(cornerRadius: 16)
                    .strokeBorder(tint ?? theme.line, lineWidth: 2.5)
            )
    }
}

struct TextLinkButton: View {
    let title: String
    var tint: Color? = nil
    let action: () -> Void

    @Environment(\.tideTheme) private var theme

    var body: some View {
        Button(action: action) {
            Text(title.uppercased())
                .font(Typo.small)
                .tracking(1.2)
                .foregroundStyle(tint ?? Palette.teal)
        }
    }
}

// MARK: - Chips

struct Chip: View {
    let title: String
    var isActive: Bool
    var activeFill: Color = Palette.teal
    var action: () -> Void

    @Environment(\.tideTheme) private var theme

    var body: some View {
        Button(action: {
            Haptics.select()
            action()
        }) {
            Text(title)
                .font(Typo.caption)
                .foregroundStyle(isActive ? .white : theme.ink)
                .padding(.horizontal, 16)
                .frame(height: 40)
                .background(
                    Capsule(style: .continuous)
                        .fill(isActive ? activeFill : Color.clear)
                )
                .overlay(
                    Capsule(style: .continuous)
                        .strokeBorder(isActive ? activeFill : theme.line.opacity(0.55), lineWidth: 2)
                )
        }
        .buttonStyle(PressableCardStyle())
    }
}

/// Chips that wrap onto as many rows as they need.
struct WrapChips<Item: Hashable>: View {
    let items: [Item]
    let title: (Item) -> String
    let isActive: (Item) -> Bool
    let toggle: (Item) -> Void

    var body: some View {
        FlowLayout(spacing: 8, lineSpacing: 8) {
            ForEach(items, id: \.self) { item in
                Chip(title: title(item), isActive: isActive(item)) { toggle(item) }
            }
        }
    }
}

struct FlowLayout: Layout {
    var spacing: CGFloat = 8
    var lineSpacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? UIScreen.main.bounds.width - 40
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x + size.width > maxWidth, x > 0 {
                x = 0
                y += rowHeight + lineSpacing
                rowHeight = 0
            }
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: maxWidth, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x + size.width > bounds.maxX, x > bounds.minX {
                x = bounds.minX
                y += rowHeight + lineSpacing
                rowHeight = 0
            }
            subview.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}

// MARK: - Screen scaffolding

struct ScreenScaffold<Content: View>: View {
    let title: String
    var subtitle: String? = nil
    var titleSize: CGFloat = 38
    var trailing: AnyView? = nil
    @ViewBuilder var content: () -> Content

    @Environment(\.tideTheme) private var theme

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .top) {
                    OutlineTitle(text: title, size: titleSize)
                    if let trailing {
                        trailing.padding(.top, 4)
                    }
                }
                .padding(.top, 8)

                if let subtitle {
                    Text(subtitle)
                        .font(Typo.caption)
                        .foregroundStyle(theme.muted)
                        .padding(.bottom, 2)
                }

                content()
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 130)
            .background(alignment: .topTrailing) {
                SlotAccent(asset: "slot-compass", size: 118, opacity: 0.16)
                    .offset(x: 14, y: -12)
            }
        }
    }
}

// MARK: - States every list has to have

struct EmptyStateCard: View {
    let title: String
    let message: String
    var primaryTitle: String? = nil
    var primaryAction: (() -> Void)? = nil
    var secondaryTitle: String? = nil
    var secondaryAction: (() -> Void)? = nil

    @Environment(\.tideTheme) private var theme

    var body: some View {
        WaveCard {
            ZStack(alignment: .topLeading) {
                Bathymetry(rings: 5, seed: 4, color: theme.line, opacity: 0.12, center: UnitPoint(x: 0.85, y: 0.2))
                    .frame(height: 190)
                    .clipped()
                VStack(alignment: .leading, spacing: 10) {
                    Text(title)
                        .font(Typo.cardTitle)
                        .foregroundStyle(theme.ink)
                    Text(message)
                        .font(Typo.body)
                        .foregroundStyle(theme.ink.opacity(0.75))
                        .fixedSize(horizontal: false, vertical: true)
                    if let primaryTitle, let primaryAction {
                        PrimaryButton(title: primaryTitle, action: primaryAction)
                            .padding(.top, 6)
                    }
                    if let secondaryTitle, let secondaryAction {
                        SecondaryButton(title: secondaryTitle, action: secondaryAction)
                    }
                }
            }
        }
    }
}

struct LoadingCard: View {
    let message: String
    @State private var progress: CGFloat = 0.1
    @Environment(\.tideTheme) private var theme

    var body: some View {
        WaveCard(animateIn: false) {
            VStack(alignment: .leading, spacing: 12) {
                Text(message)
                    .font(Typo.bodyBold)
                    .foregroundStyle(theme.ink)
                RisingWaveFill(progress: progress, amplitude: 4, period: 44)
                    .fill(Palette.teal.opacity(0.55))
                    .frame(height: 26)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(theme.line.opacity(0.35), lineWidth: 1.5))
            }
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 1.1).repeatForever(autoreverses: true)) {
                progress = 0.95
            }
        }
    }
}

struct ErrorCard: View {
    let title: String
    let message: String
    var retryTitle: String = "Try again"
    var retry: (() -> Void)? = nil

    @Environment(\.tideTheme) private var theme

    var body: some View {
        WaveCard(accent: Palette.coral) {
            VStack(alignment: .leading, spacing: 10) {
                Text(title.uppercased())
                    .font(Typo.section)
                    .tracking(1.5)
                    .foregroundStyle(Palette.coral)
                Text(message)
                    .font(Typo.body)
                    .foregroundStyle(theme.ink.opacity(0.8))
                    .fixedSize(horizontal: false, vertical: true)
                if let retry {
                    SecondaryButton(title: retryTitle, tint: Palette.coral, action: retry)
                        .padding(.top, 4)
                }
            }
        }
    }
}

/// A short honest note. Used wherever the app has to say what it does not know.
struct NoteLine: View {
    let text: String
    var tint: Color = Palette.anchor

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Circle()
                .fill(tint.opacity(0.5))
                .frame(width: 6, height: 6)
                .padding(.top, 6)
            Text(text)
                .font(Typo.caption)
                .foregroundStyle(tint.opacity(0.7))
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

// MARK: - Small parts

struct KeyValueRow: View {
    let key: String
    let value: String
    var valueColor: Color? = nil
    var monospaced: Bool = false

    @Environment(\.tideTheme) private var theme

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(key)
                .font(Typo.caption)
                .foregroundStyle(theme.muted)
            Spacer(minLength: 10)
            Text(value)
                .font(monospaced ? Typo.numeric : Typo.bodyBold)
                .foregroundStyle(valueColor ?? theme.ink)
                .multilineTextAlignment(.trailing)
        }
    }
}

struct BigNumber: View {
    let value: String
    var unit: String? = nil
    var size: CGFloat = 62
    var color: Color? = nil

    @Environment(\.tideTheme) private var theme

    var body: some View {
        HStack(alignment: .lastTextBaseline, spacing: 4) {
            Text(value)
                .font(Typo.bigNumber(size))
                .foregroundStyle(color ?? theme.ink)
                .monospacedDigit()
            if let unit {
                Text(unit)
                    .font(Typo.section)
                    .foregroundStyle((color ?? theme.ink).opacity(0.6))
            }
        }
    }
}

struct TagPill: View {
    let text: String
    var color: Color = Palette.teal

    var body: some View {
        Text(text.uppercased())
            .font(Typo.small)
            .tracking(0.8)
            .foregroundStyle(color)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .overlay(Capsule().strokeBorder(color.opacity(0.55), lineWidth: 1.5))
    }
}

/// Horizontal meter drawn as water in a tank.
struct LevelMeter: View {
    var value: Double
    var color: Color = Palette.teal
    var height: CGFloat = 14

    @Environment(\.tideTheme) private var theme

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: height / 2)
                    .fill(theme.line.opacity(0.08))
                RoundedRectangle(cornerRadius: height / 2)
                    .fill(color)
                    .frame(width: max(0, min(1, value)) * geo.size.width)
            }
        }
        .frame(height: height)
    }
}

struct WaveDivider: View {
    var color: Color = Palette.anchor

    var body: some View {
        Canvas { context, size in
            var path = Path()
            let amp: CGFloat = 3
            path.move(to: CGPoint(x: 0, y: size.height / 2))
            var x: CGFloat = 0
            while x < size.width {
                x = min(size.width, x + 2)
                path.addLine(to: CGPoint(x: x, y: size.height / 2 + amp * sin(x / 22)))
            }
            context.stroke(path, with: .color(color.opacity(0.25)), lineWidth: 1.5)
        }
        .frame(height: 10)
    }
}
