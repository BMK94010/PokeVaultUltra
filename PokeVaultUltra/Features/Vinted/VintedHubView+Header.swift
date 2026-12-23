import SwiftUI
import SwiftData

extension VintedHubView {
    var heroBlock: some View {
        let s = snapshot
        return VStack(alignment: .leading, spacing: KardsMetrics.s3) {
            KardsHeroNumber(
                label: "Dressing Vinted en ligne",
                value: s.onlineValueEUR.formattedEUR(),
                caption: "\(s.onlineCount) en ligne · \(s.toPublishCount) à publier"
            ) {
                if s.monthRevenueEUR > 0 {
                    KardsDelta(
                        text: "\(s.monthRevenueEUR.formattedEUR()) ce mois (\(s.monthProfitEUR.formattedSignedEUR()))",
                        direction: s.monthProfitEUR > 0 ? 1 : (s.monthProfitEUR < 0 ? -1 : 0)
                    )
                }
            }

            HStack(spacing: KardsMetrics.s2) {
                kpiTile("À publier", value: "\(s.toPublishCount)", tint: k.text) { section = .toPublish }
                kpiTile("Relances", value: "\(s.staleCount)", tint: s.staleCount > 0 ? k.warn : k.text) { section = .relist }
                kpiTile("À expédier", value: "\(s.toShipCount)", tint: s.toShipCount > 0 ? k.warn : k.text) { section = .shipping }
            }
        }
    }

    func kpiTile(_ label: String, value: String, tint: Color, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.selection()
            KardsMotion.animate(KardsMotion.quick) { action() }
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(value).kardsText(.amountM).foregroundStyle(tint)
                Text(label).kardsText(.caption).foregroundStyle(k.textMuted).lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .kardsCard(padding: KardsMetrics.s3, radius: KardsMetrics.rM)
        }
        .buttonStyle(KardsPressStyle(scale: 0.98))
        .accessibilityElement(children: .combine)
    }

    var doubleSaleBanner: some View {
        VStack(alignment: .leading, spacing: KardsMetrics.s2) {
            HStack(spacing: KardsMetrics.s2) {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(k.warn)
                Text("\(doubleSaleItems.count) annonce\(doubleSaleItems.count > 1 ? "s" : "") à retirer (stock à 0)")
                    .kardsText(.bodyStrong).foregroundStyle(k.text)
            }
            ForEach(doubleSaleItems.prefix(4)) { item in
                HStack {
                    Text(item.name).kardsText(.callout).foregroundStyle(k.textMuted).lineLimit(1)
                    Spacer()
                    Button("Retirée") {
                        let prevRaw = item.vintedStatusRaw
                        item.vintedStatus = .removed
                        item.updatedAt = Date()
                        try? modelContext.save()
                        Haptics.success()
                        container.showKardsToast("\(item.name) retiré de Vinted") {
                            item.vintedStatusRaw = prevRaw
                            item.isListedOnVinted = true
                            try? modelContext.save()
                        }
                    }
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(k.accent(container.activeWorkspace))
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .kardsCard(tint: k.warn)
    }

    var sectionChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: KardsMetrics.s2) {
                ForEach(VintedHubSection.allCases) { sec in
                    KardsChip(sec.rawValue, isSelected: section == sec) {
                        KardsMotion.animate(KardsMotion.quick) { section = sec }
                    }
                }
            }
            .padding(.horizontal, KardsMetrics.s5)
        }
        .padding(.horizontal, -KardsMetrics.s5)
    }
}
