import SwiftUI

/// Five spaces around the scanner orb (Home, Stock | Orb | Vinted, Sales, Studio).
/// Left-handed mode mirrors the order for thumb ergonomics.
struct KardsMagneticDock: View {
    @Environment(AppContainer.self) private var container
    let theme: KardsSurfaceTheme
    let vintedPendingCount: Int
    let overdueParcelsCount: Int

    var body: some View {
        let k = theme.palette
        let home: (MainTab, String, String, Int) = (.dashboard, "Accueil", "house", 0)
        let stock: (MainTab, String, String, Int) = (.stocks, container.activeWorkspace == .perso ? "Collection" : "Stock", "square.stack", 0)
        let vinted: (MainTab, String, String, Int) = (.vinted, "Vinted", "tag", vintedPendingCount)
        let sales: (MainTab, String, String, Int) = (.sales, "Ventes", "eurosign.circle", overdueParcelsCount)
        let studio: (MainTab, String, String, Int) = (.social, "Studio", "play.rectangle", 0)
        let leftTabs = container.leftHandedMode ? [studio, sales, vinted] : [home, stock]
        let rightTabs = container.leftHandedMode ? [stock, home] : [vinted, sales, studio]
        let scanning = container.selectedTab == .scanner

        HStack(spacing: 0) {
            ForEach(leftTabs, id: \.0) { tab in
                capsuleItem(tab.0, title: tab.1, icon: tab.2, palette: k, badge: tab.3)
            }

            scannerOrb(palette: k, scanning: scanning)

            ForEach(rightTabs, id: \.0) { tab in
                capsuleItem(tab.0, title: tab.1, icon: tab.2, palette: k, badge: tab.3)
            }
        }
        .padding(.horizontal, 10)
        .frame(height: 62)
        .background(.ultraThinMaterial, in: Capsule())
        .background(k.surfaceFloating.opacity(0.84), in: Capsule())
        .overlay(
            Capsule().strokeBorder(
                LinearGradient(
                    colors: [Color.white.opacity(k.isLight ? 0.3 : 0.18), Color.white.opacity(0.04)],
                    startPoint: .top,
                    endPoint: .bottom
                ),
                lineWidth: 1
            )
        )
        .shadow(color: .black.opacity(k.isLight ? 0.12 : 0.48), radius: 22, y: 10)
        .padding(.horizontal, 14)
        .padding(.top, 6)
        .padding(.bottom, 4)
        .gesture(
            DragGesture(minimumDistance: 18)
                .onEnded { value in
                    if value.translation.height < -24 {
                        Haptics.impact(.light)
                        container.showUniversalPortal = true
                    }
                }
        )
    }

    private func scannerOrb(palette k: KardsPalette, scanning: Bool) -> some View {
        Button {
            Haptics.impact(.medium)
            KardsMotion.animate(KardsMotion.snappy) { container.selectedTab = .scanner }
        } label: {
            ZStack {
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [
                                k.accent(container.activeWorkspace),
                                k.accent(container.activeWorkspace).opacity(0.82)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 54, height: 54)
                    .overlay(Circle().strokeBorder(Color.white.opacity(0.28), lineWidth: 1))
                    .shadow(color: k.accent(container.activeWorkspace).opacity(scanning ? 0.55 : 0.32), radius: scanning ? 14 : 8, y: 4)
                Image(systemName: "viewfinder")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(k.onAccent(container.activeWorkspace))
            }
            .scaleEffect(scanning ? 1.07 : 1.0)
        }
        .accessibilityLabel("Scanner")
        .buttonStyle(KardsPressStyle(scale: 0.94))
        .simultaneousGesture(
            LongPressGesture(minimumDuration: 0.35).onEnded { _ in
                Haptics.impact(.heavy)
                container.showUniversalPortal = true
            }
        )
        .offset(y: -8)
        .padding(.horizontal, 4)
        .accessibilityHint("Appui long pour ouvrir tous les outils")
        .accessibilityAddTraits(scanning ? .isSelected : [])
        .accessibilityAction(named: "Ouvrir tous les outils") { container.showUniversalPortal = true }
    }

    private func capsuleItem(_ tab: MainTab, title: String, icon: String, palette k: KardsPalette, badge: Int) -> some View {
        let isSelected = container.selectedTab == tab
        let isVintedHighlight = (tab == .vinted)
        let vintedColor = Color(kardsHex: 0x09B1BA)
        let activeColor = isVintedHighlight ? vintedColor : k.accent(container.activeWorkspace)
        return Button {
            guard !isSelected else { return }
            Haptics.selection()
            KardsMotion.animate(KardsMotion.snappy) { container.selectedTab = tab }
        } label: {
            VStack(spacing: 3) {
                ZStack(alignment: .topTrailing) {
                    Image(systemName: isSelected ? "\(icon).fill" : icon)
                        .font(.system(size: 18, weight: (isSelected || isVintedHighlight) ? .semibold : .medium))
                        .frame(height: 22)
                    if badge > 0 {
                        Text("\(min(badge, 99))")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1)
                            .background(k.loss, in: Capsule())
                            .offset(x: 9, y: -4)
                    } else if isVintedHighlight && !isSelected {
                        Circle()
                            .fill(vintedColor)
                            .frame(width: 6, height: 6)
                            .offset(x: 6, y: -1)
                    }
                }
                Text(title)
                    .font(.system(size: 10, weight: (isSelected || isVintedHighlight) ? .semibold : .medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .foregroundStyle(isSelected ? activeColor : (isVintedHighlight ? vintedColor.opacity(0.95) : k.textMuted))
            .padding(.horizontal, 4)
            .padding(.vertical, 5)
            .frame(maxWidth: .infinity, minHeight: 46)
            .background {
                if isSelected {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(activeColor.opacity(0.14))
                } else if isVintedHighlight {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(vintedColor.opacity(0.08))
                        .overlay(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .strokeBorder(vintedColor.opacity(0.28), lineWidth: 0.75)
                        )
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(badge > 0 ? "\(title), \(badge) en attente" : title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
