import SwiftUI

// MARK: - v7.0 Pro Design System Components

/// Subtle ambient OLED radial glow behind top of screen
struct PVProAmbientBackdrop: View {
    var accent: Color = PVTheme.accentPrimary

    var body: some View {
        ZStack(alignment: .top) {
            PVTheme.bgPrimary.ignoresSafeArea()
            RadialGradient(
                colors: [accent.opacity(0.16), accent.opacity(0.04), .clear],
                center: .top,
                startRadius: 20,
                endRadius: 360
            )
            .ignoresSafeArea()
            .allowsHitTesting(false)
        }
    }
}

/// Clean section header with optional trailing action
struct PVProSectionHeader<Trailing: View>: View {
    let title: String
    var subtitle: String? = nil
    @ViewBuilder var trailing: () -> Trailing

    init(_ title: String, subtitle: String? = nil, @ViewBuilder trailing: @escaping () -> Trailing = { EmptyView() }) {
        self.title = title
        self.subtitle = subtitle
        self.trailing = trailing
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(PVTheme.textPrimary)
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(PVTheme.textSecondary)
                }
            }
            Spacer()
            trailing()
        }
    }
}

/// Compact semantic pill with glowing dot
struct PVProPill: View {
    let text: String
    var tint: Color = PVTheme.accentPrimary
    var showDot: Bool = true

    var body: some View {
        HStack(spacing: 5) {
            if showDot {
                Circle()
                    .fill(tint)
                    .frame(width: 6, height: 6)
            }
            Text(text)
                .font(.system(size: 11, weight: .semibold))
                .lineLimit(1)
        }
        .foregroundStyle(tint)
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .background(tint.opacity(0.14), in: Capsule())
        .overlay(
            Capsule().strokeBorder(tint.opacity(0.28), lineWidth: 0.8)
        )
    }
}

/// Tabular KPI tile for executive dashboards
struct PVProKPITile: View {
    let label: String
    let value: String
    var delta: String? = nil
    var tint: Color = PVTheme.accentPrimary
    var icon: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                if let icon {
                    Image(systemName: icon)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(tint)
                        .frame(width: 24, height: 24)
                        .background(tint.opacity(0.14), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                }
                Text(label.uppercased())
                    .font(.system(size: 10, weight: .bold))
                    .tracking(0.6)
                    .foregroundStyle(PVTheme.textSecondary)
                    .lineLimit(1)
            }

            Text(value)
                .font(.system(size: 20, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(PVTheme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)

            if let delta, !delta.isEmpty {
                Text(delta)
                    .font(.system(size: 11, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(tint)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .pvCardSurface(padding: 14, cornerRadius: 16)
    }
}

/// Smooth 120 Hz matchedGeometryEffect segmented switcher
struct PVProSegmentedBar<Item: Hashable & Identifiable>: View {
    let items: [Item]
    @Binding var selection: Item
    let title: (Item) -> String
    @Namespace private var pillNS

    var body: some View {
        HStack(spacing: 4) {
            ForEach(items) { item in
                let isSelected = selection == item
                Button {
                    withAnimation(PVTheme.snappySpring) {
                        selection = item
                    }
                    Haptics.selection()
                } label: {
                    Text(title(item))
                        .font(.system(size: 12, weight: isSelected ? .bold : .medium))
                        .foregroundStyle(isSelected ? Color.white : PVTheme.textSecondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                        .background {
                            if isSelected {
                                RoundedRectangle(cornerRadius: 11, style: .continuous)
                                    .fill(PVTheme.accentPrimary)
                                    .matchedGeometryEffect(id: "pv_seg_pill", in: pillNS)
                                    .shadow(color: PVTheme.accentPrimary.opacity(0.35), radius: 8, y: 3)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(PVTheme.bgSurface, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .strokeBorder(PVTheme.borderSubtle, lineWidth: 1)
        )
    }
}
