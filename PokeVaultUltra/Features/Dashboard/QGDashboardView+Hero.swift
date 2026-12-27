import SwiftUI
import SwiftData

extension QGDashboardView {
    // MARK: - Greeting & hero card

    var greeting: some View {
        let hour = Calendar.current.component(.hour, from: Date())
        return VStack(alignment: .leading, spacing: 2) {
            Text(Date().formatted(.dateTime.weekday(.wide).day().month(.wide)).uppercased())
                .font(.caption.weight(.semibold))
                .tracking(1.2)
                .foregroundStyle(k.textMuted)
            Text(hour >= 18 || hour < 5 ? "Bonsoir" : "Bonjour")
                .font(.largeTitle.weight(.heavy))
                .foregroundStyle(k.text)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    func heroCard(scoped: [StockItem], snapshots: [PriceSnapshot], accent: Color) -> some View {
        let total = viewModel.portfolioValue(items: scoped)
        let cost = viewModel.portfolioCost(items: scoped)
        let profit = viewModel.unrealizedProfit(items: scoped)
        let fr = scoped.filter { $0.language == .fr }.reduce(0) { $0 + $1.totalMarketValue }
        let jp = scoped.filter { $0.language == .jp }.reduce(0) { $0 + $1.totalMarketValue }
        let frShare = total > 0 ? Int((fr / total * 100).rounded()) : 0
        let jpShare = total > 0 ? Int((jp / total * 100).rounded()) : 0
        let margin = cost > 0 ? profit / cost * 100 : 0
        let shape = RoundedRectangle(cornerRadius: KardsMetrics.rL + 4, style: .continuous)
        return VStack(alignment: .leading, spacing: KardsMetrics.s4) {
            ZStack(alignment: .topTrailing) {
                hero(scoped: scoped, snapshots: snapshots)
                HStack(spacing: KardsMetrics.s1) {
                    sharePill("FR \(frShare) %", tint: KardsTokens.accent(.pro))
                    sharePill("JP \(jpShare) %", tint: KardsTokens.accent(.perso))
                }
                .padding(.top, KardsMetrics.s2)
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Répartition : français \(frShare) %, japonais \(jpShare) %")
            }
            chartBlock(snapshots: snapshots, accent: accent)
            if !privacyManager.isBlurred {
                HStack(spacing: KardsMetrics.s4) {
                    heroStat("Achat", cost.formattedCleanEUR(), color: k.text)
                    heroStat("Plus-value", profit.formattedSignedEUR(fractionDigits: 0), color: profit >= 0 ? k.gain : k.loss)
                    heroStat("Marge", String(format: "%+.0f %%", margin), color: margin >= 0 ? k.gain : k.loss)
                }
            }
        }
        .padding(KardsMetrics.s5)
        .background(
            LinearGradient(colors: [accent.opacity(0.20), k.surface, k.surface],
                           startPoint: .topLeading, endPoint: .bottomTrailing),
            in: shape
        )
        .overlay(shape.strokeBorder(k.line, lineWidth: 1))
        .shadow(color: .black.opacity(k.isLight ? 0.08 : 0.4), radius: 24, y: 12)
    }

    func sharePill(_ text: String, tint: Color) -> some View {
        Text(text)
            .font(.caption.weight(.bold))
            .monospacedDigit()
            .foregroundStyle(tint)
            .padding(.horizontal, KardsMetrics.s2)
            .padding(.vertical, KardsMetrics.s1)
            .background(tint.opacity(0.16), in: Capsule())
    }

    func heroStat(_ label: String, _ value: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.caption2.weight(.medium))
                .foregroundStyle(k.textFaint)
            Text(value)
                .font(.subheadline.weight(.bold))
                .monospacedDigit()
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    // MARK: - Hero

    func hero(scoped: [StockItem], snapshots: [PriceSnapshot]) -> some View {
        let total = viewModel.portfolioValue(items: scoped)
        let profit = viewModel.unrealizedProfit(items: scoped)
        let percent = viewModel.unrealizedProfitPercent(items: scoped)
        let count = scoped.reduce(0) { $0 + $1.quantity }
        let scrubbed = scrubbedIndex.flatMap { $0 >= 0 && $0 < snapshots.count ? snapshots[$0] : nil }
        let label = scrubbed.map { $0.date.formatted(date: .abbreviated, time: .omitted) }
            ?? (container.activeWorkspace == .perso ? "Valeur de la collection" : "Valeur du stock")

        let deltaText: String = {
            if abs(percent) < 0.05 && abs(profit) > 0.01 {
                return profit.formattedSignedEUR(fractionDigits: 0)
            }
            return "\(profit.formattedSignedEUR(fractionDigits: 0)) · \(String(format: "%+.1f", percent).replacingOccurrences(of: ".", with: ","))\u{00A0}%"
        }()

        return KardsHeroNumber(
            label: label,
            value: privacyManager.isBlurred ? "••••\u{00A0}€" : (scrubbed?.valueEUR ?? total).formattedCleanEUR(),
            caption: "\(count) article\(count > 1 ? "s" : "")"
        ) {
            if !privacyManager.isBlurred {
                KardsDelta(
                    text: deltaText,
                    direction: profit > 0 ? 1 : (profit < 0 ? -1 : 0)
                )
            }
        }
        .padding(.top, KardsMetrics.s2)
    }

    // MARK: - Chart

    func chartBlock(snapshots: [PriceSnapshot], accent: Color) -> some View {
        VStack(alignment: .leading, spacing: KardsMetrics.s3) {
            interactiveScrubChart(snapshots: snapshots, accent: accent)
                .frame(height: 148)
                .accessibilityLabel("Courbe de la valeur du stock")

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: KardsMetrics.s2) {
                    ForEach(ChartTimeframe.allCases) { timeframe in
                        KardsChip(timeframe.rawValue, isSelected: viewModel.selectedTimeframe == timeframe) {
                            KardsMotion.animate(KardsMotion.quick) {
                                viewModel.selectedTimeframe = timeframe
                                scrubbedIndex = nil
                                compareStart = nil
                                compareEnd = nil
                            }
                        }
                    }
                    KardsChip("Comparer", icon: "arrow.left.and.right", isSelected: compareMode) {
                        compareMode.toggle()
                        compareStart = nil
                        compareEnd = nil
                    }
                }
                .padding(.horizontal, KardsMetrics.s5)
            }
            .padding(.horizontal, -KardsMetrics.s5)
            if compareMode {
                Text(comparisonText(snapshots: snapshots))
                    .kardsText(.callout)
                    .foregroundStyle(k.text)
            }
        }
    }
}
