import SwiftUI

// MARK: - Numbers

/// Signed variation. Never relies on color alone: it always carries its sign and an arrow.
struct KardsDelta: View {
    let text: String
    let direction: Int
    var pill = true
    @Environment(\.kards) private var k

    /// Builds the label from a percentage, e.g. +12 % / −4 %.
    init(percent: Double, pill: Bool = true) {
        let rounded = (percent * 10).rounded() / 10
        self.direction = rounded > 0 ? 1 : (rounded < 0 ? -1 : 0)
        let magnitude = abs(rounded).formatted(.number.precision(.fractionLength(0...1)))
        self.text = (rounded > 0 ? "+" : (rounded < 0 ? "−" : "")) + magnitude + "\u{00A0}%"
        self.pill = pill
    }

    init(text: String, direction: Int, pill: Bool = true) {
        self.text = text
        self.direction = direction
        self.pill = pill
    }

    var body: some View {
        let color = direction > 0 ? k.gain : (direction < 0 ? k.loss : k.textMuted)
        HStack(spacing: 3) {
            Image(systemName: direction > 0 ? "arrow.up.right" : (direction < 0 ? "arrow.down.right" : "minus"))
                .font(.caption2.weight(.bold))
            Text(text)
                .font(.footnote.weight(.semibold).monospacedDigit())
                .lineLimit(1)
        }
        .foregroundStyle(color)
        .padding(.horizontal, pill ? 8 : 0)
        .padding(.vertical, pill ? 4 : 0)
        .background(pill ? color.opacity(0.14) : Color.clear, in: Capsule())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text.replacingOccurrences(of: "+", with: "plus ").replacingOccurrences(of: "−", with: "moins "))
    }
}

/// The dominant figure of a screen. One per screen.
struct KardsHeroNumber<Accessory: View>: View {
    let label: String
    let value: String
    var caption: String? = nil
    private let accessory: () -> Accessory
    @Environment(\.kards) private var k

    init(label: String, value: String, caption: String? = nil,
         @ViewBuilder accessory: @escaping () -> Accessory = { EmptyView() }) {
        self.label = label
        self.value = value
        self.caption = caption
        self.accessory = accessory
    }

    var body: some View {
        VStack(alignment: .leading, spacing: KardsMetrics.s1) {
            KardsMicroLabel(text: label)
            Text(value)
                .kardsText(value.count > 9 ? .display : .hero)
                .foregroundStyle(k.text)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .contentTransition(.numericText())
                .currencyStyle()
            HStack(spacing: KardsMetrics.s2) {
                accessory()
                if let caption {
                    Text(caption)
                        .kardsText(.callout)
                        .foregroundStyle(k.textMuted)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// Secondary figure tile.
struct KardsStatTile: View {
    let label: String
    let value: String
    var delta: String? = nil
    var tint: Color = KardsTokens.accent()
    var icon: String? = nil
    @Environment(\.kards) private var k

    var body: some View {
        VStack(alignment: .leading, spacing: KardsMetrics.s2) {
            HStack(spacing: 6) {
                if let icon {
                    Image(systemName: icon)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(tint)
                }
                Text(label)
                    .kardsText(.caption)
                    .foregroundStyle(k.textMuted)
                    .lineLimit(1)
            }
            Text(value)
                .kardsText(.amountM)
                .foregroundStyle(k.text)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .contentTransition(.numericText())
            if let delta {
                Text(delta)
                    .font(.caption.weight(.semibold).monospacedDigit())
                    .foregroundStyle(tint)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .kardsCard(padding: KardsMetrics.s4)
        .accessibilityElement(children: .combine)
    }
}

/// Monospaced figure that animates when it changes.
struct KardsNumericText: View {
    let value: String
    var font: Font = .headline.bold()
    var color: Color = KardsTokens.text

    var body: some View {
        Text(value)
            .font(font.monospacedDigit())
            .foregroundStyle(color)
            .contentTransition(.numericText())
    }
}

/// Measured progress: bar or ring.
struct KardsProgress: View {
    enum Style { case bar, ring }
    let value: Double
    var style: Style = .bar
    var tint: Color? = nil
    @Environment(\.kards) private var k

    var body: some View {
        let clamped = min(max(value, 0), 1)
        let color = tint ?? (clamped >= 1 ? k.gain : KardsTokens.accent())
        Group {
            switch style {
            case .bar:
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(k.surfaceRaised)
                        Capsule().fill(color).frame(width: max(6, geo.size.width * clamped))
                    }
                }
                .frame(height: 6)
            case .ring:
                ZStack {
                    Circle().stroke(k.surfaceRaised, lineWidth: 6)
                    Circle()
                        .trim(from: 0, to: clamped)
                        .stroke(color, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    Text("\(Int((clamped * 100).rounded()))\u{00A0}%")
                        .font(.caption.weight(.bold).monospacedDigit())
                        .foregroundStyle(k.text)
                }
                .frame(width: 64, height: 64)
            }
        }
        .kardsAnimation(KardsMotion.standard, value: clamped)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Progression")
        .accessibilityValue("\(Int((clamped * 100).rounded())) pour cent")
    }
}

// MARK: - Images

/// Picture of a Pokémon card: always 63 × 88, never cropped.
struct KardsCardImage: View {
    enum Size { case thumb, medium, hero }

    let urlString: String?
    var localFilename: String? = nil
    let name: String
    var size: Size = .medium
    var dimmed = false
    @Environment(\.kards) private var k

    private var corner: CGFloat {
        switch size {
        case .thumb: return 5
        case .medium: return 9
        case .hero: return 14
        }
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: corner, style: .continuous)
        AsyncCachedImage(urlString: urlString, localFilename: localFilename, fallbackText: name, contentMode: .fit)
            .aspectRatio(KardsMetrics.cardRatio, contentMode: .fit)
            .clipShape(shape)
            .overlay(shape.strokeBorder(k.line, lineWidth: 1))
            .saturation(dimmed ? 0.2 : 1)
            .opacity(dimmed ? 0.45 : 1)
            .shadow(color: size == .hero ? Color.black.opacity(k.isLight ? 0.18 : 0.45) : .clear, radius: 24, y: 12)
            .accessibilityLabel(name)
    }
}

/// Initials of a client.
struct KardsAvatar: View {
    let name: String
    var diameter: CGFloat = 40
    @Environment(\.kards) private var k

    var body: some View {
        let initials = name.split(separator: " ").prefix(2).compactMap(\.first).map(String.init).joined().uppercased()
        Text(initials.isEmpty ? "?" : initials)
            .font(.system(size: diameter * 0.38, weight: .semibold, design: .rounded))
            .foregroundStyle(k.text)
            .frame(width: diameter, height: diameter)
            .background(k.surfaceRaised, in: Circle())
            .overlay(Circle().strokeBorder(k.line, lineWidth: 1))
            .accessibilityHidden(true)
    }
}

// MARK: - Rows and tiles

/// List row: leading element, title and subtitle, trailing value.
struct KardsRow<Leading: View, Trailing: View>: View {
    let title: String
    var subtitle: String? = nil
    var showsChevron = false
    private let leading: () -> Leading
    private let trailing: () -> Trailing
    @Environment(\.kards) private var k

    init(_ title: String, subtitle: String? = nil, showsChevron: Bool = false,
         @ViewBuilder leading: @escaping () -> Leading = { EmptyView() },
         @ViewBuilder trailing: @escaping () -> Trailing = { EmptyView() }) {
        self.title = title
        self.subtitle = subtitle
        self.showsChevron = showsChevron
        self.leading = leading
        self.trailing = trailing
    }

    var body: some View {
        HStack(spacing: KardsMetrics.s3) {
            leading()
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .kardsText(.body)
                    .foregroundStyle(k.text)
                    .lineLimit(2)
                if let subtitle {
                    Text(subtitle)
                        .kardsText(.caption)
                        .foregroundStyle(k.textMuted)
                        .lineLimit(2)
                }
            }
            Spacer(minLength: KardsMetrics.s2)
            trailing()
            if showsChevron {
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(k.textFaint)
                    .accessibilityHidden(true)
            }
        }
        .frame(minHeight: KardsMetrics.rowHeight)
        .contentShape(Rectangle())
    }
}

/// Icon in a rounded square, used at the start of rows and tiles.
struct KardsIconBadge: View {
    let icon: String
    var tint: Color? = nil
    var side: CGFloat = 40
    @Environment(\.kards) private var k

    var body: some View {
        Image(systemName: icon)
            .font(.system(size: side * 0.45, weight: .medium))
            .symbolRenderingMode(.hierarchical)
            .foregroundStyle(tint ?? k.text)
            .frame(width: side, height: side)
            .background(k.surfaceRaised, in: RoundedRectangle(cornerRadius: side * 0.3, style: .continuous))
            .accessibilityHidden(true)
    }
}

/// Square shortcut tile: icon and title.
struct KardsActionSquare: View {
    let title: String
    let icon: String
    let tint: Color
    let action: () -> Void
    @Environment(\.kards) private var k

    var body: some View {
        Button {
            Haptics.selection()
            action()
        } label: {
            VStack(alignment: .leading, spacing: KardsMetrics.s3) {
                KardsIconBadge(icon: icon, tint: tint)
                Text(title)
                    .kardsText(.callout)
                    .fontWeight(.semibold)
                    .foregroundStyle(k.text)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }
            .frame(maxWidth: .infinity, minHeight: 84, alignment: .leading)
            .kardsCard(padding: KardsMetrics.s4)
        }
        .buttonStyle(KardsPressStyle())
    }
}

/// Dated events along a vertical line.
struct KardsTimeline: View {
    struct Event: Identifiable {
        let id = UUID()
        let title: String
        let detail: String
        var value: String? = nil
        var isCurrent = false
    }

    let events: [Event]
    @Environment(\.kards) private var k

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(events.enumerated()), id: \.element.id) { index, event in
                HStack(alignment: .top, spacing: KardsMetrics.s3) {
                    VStack(spacing: 0) {
                        Circle()
                            .fill(event.isCurrent ? KardsTokens.accent() : k.textFaint)
                            .frame(width: 10, height: 10)
                            .padding(.top, 5)
                        if index < events.count - 1 {
                            Rectangle().fill(k.line).frame(width: 1).frame(maxHeight: .infinity)
                        }
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(event.title).kardsText(.callout).fontWeight(.semibold).foregroundStyle(k.text)
                        Text(event.detail).kardsText(.caption).foregroundStyle(k.textMuted)
                    }
                    Spacer(minLength: KardsMetrics.s2)
                    if let value = event.value {
                        Text(value).kardsText(.amountS).foregroundStyle(k.text)
                    }
                }
                .padding(.bottom, KardsMetrics.s4)
                .accessibilityElement(children: .combine)
            }
        }
    }
}

// MARK: - Feedback

/// Empty state: the same stack of three card outlines everywhere, a serif title, one sentence, one action.
struct KardsEmptyState: View {
    let title: String
    let message: String
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil
    @Environment(\.kards) private var k

    var body: some View {
        VStack(spacing: KardsMetrics.s4) {
            ZStack {
                ForEach(0..<3, id: \.self) { index in
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(k.surface)
                        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(k.lineStrong, lineWidth: 1))
                        .frame(width: 56, height: 78)
                        .rotationEffect(.degrees(Double(index - 1) * 10))
                        .offset(x: CGFloat(index - 1) * 18, y: index == 1 ? -4 : 2)
                }
            }
            .frame(height: 96)
            .accessibilityHidden(true)

            VStack(spacing: KardsMetrics.s2) {
                Text(title)
                    .kardsText(.serifTitle)
                    .foregroundStyle(k.text)
                    .multilineTextAlignment(.center)
                Text(message)
                    .kardsText(.callout)
                    .foregroundStyle(k.textMuted)
                    .multilineTextAlignment(.center)
            }
            .accessibilityElement(children: .combine)

            if let actionTitle, let action {
                KardsButton(actionTitle, kind: .secondary, compact: true, action: action)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, KardsMetrics.s8)
        .padding(.horizontal, KardsMetrics.s5)
    }
}

/// Loading placeholder with a slow light sweep. The sweep stops with "Reduce Motion".
struct KardsSkeleton: View {
    @State private var phase: CGFloat = -1
    @Environment(\.kards) private var k

    var body: some View {
        GeometryReader { geo in
            let width = max(geo.size.width, 1)
            k.surfaceRaised
                .overlay(
                    LinearGradient(colors: [.clear, k.lineStrong, .clear], startPoint: .leading, endPoint: .trailing)
                        .frame(width: width * 0.7)
                        .offset(x: phase * width * 1.4)
                )
                .clipped()
                .onAppear {
                    guard !KardsMotion.reduceMotion else { return }
                    KardsMotion.animate(.linear(duration: 1.4).repeatForever(autoreverses: false)) { phase = 1 }
                }
        }
        .accessibilityHidden(true)
    }
}
