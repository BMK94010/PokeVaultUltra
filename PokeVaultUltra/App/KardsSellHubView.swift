import SwiftUI

/// "Vendre" space of the dock: Vinted and Ventes & colis behind one switch.
struct KardsSellHubView: View {
    @Environment(AppContainer.self) private var container

    var body: some View {
        VStack(spacing: 0) {
            switcher
            Group {
                if container.selectedTab == .sales {
                    SalesHubView()
                } else {
                    VintedHubView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(KardsTokens.canvas.ignoresSafeArea())
    }

    private var switcher: some View {
        HStack(spacing: KardsMetrics.s1) {
            segment("Vinted", icon: "tag.fill", tab: .vinted, tint: KardsTokens.vinted)
            segment("Ventes & colis", icon: "eurosign.circle.fill", tab: .sales, tint: KardsTokens.gain)
        }
        .padding(KardsMetrics.s1)
        .background(KardsTokens.surface, in: RoundedRectangle(cornerRadius: KardsMetrics.rM, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: KardsMetrics.rM, style: .continuous)
                .strokeBorder(KardsTokens.hairline, lineWidth: 1)
        )
        .padding(.horizontal, KardsMetrics.s5)
        .padding(.top, KardsMetrics.s2)
        .padding(.bottom, KardsMetrics.s1)
    }

    private func segment(_ title: String, icon: String, tab: MainTab, tint: Color) -> some View {
        let selected = container.selectedTab == tab
        return Button {
            guard !selected else { return }
            Haptics.selection()
            KardsMotion.animate(KardsMotion.snappy) { container.selectedTab = tab }
        } label: {
            Label(title, systemImage: icon)
                .font(.subheadline.weight(selected ? .bold : .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .foregroundStyle(selected ? tint : KardsTokens.textSecondary)
                .frame(maxWidth: .infinity, minHeight: KardsMetrics.touch - 4)
                .background {
                    if selected {
                        RoundedRectangle(cornerRadius: KardsMetrics.rS, style: .continuous)
                            .fill(tint.opacity(0.16))
                            .overlay(
                                RoundedRectangle(cornerRadius: KardsMetrics.rS, style: .continuous)
                                    .strokeBorder(tint.opacity(0.45), lineWidth: 1)
                            )
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
