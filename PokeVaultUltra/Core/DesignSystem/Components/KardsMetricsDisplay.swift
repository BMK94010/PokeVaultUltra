import SwiftUI

/// Signed variation. Never relies on color alone: it always carries its sign and an arrow.
struct KardsDelta: View {
    let text: String
    let direction: Int
    var pill = true
    @Environment(\.kards) private var k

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
