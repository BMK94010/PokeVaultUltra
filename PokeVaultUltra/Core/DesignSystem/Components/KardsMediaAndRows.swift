import SwiftUI

/// Picture of a Pokémon card: always 63 x 88, never cropped.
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
