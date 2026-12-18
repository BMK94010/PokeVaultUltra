import SwiftUI
import SwiftData

// MARK: - Suite Intelligence & Arbitrage Pro (10 Moteurs · v7.3)

enum ProIntelligenceTool: String, CaseIterable, Identifiable {
    case sealedVsTikTok = "1. Scellé vs TikTok"
    case underpricedArbitrage = "2. Arbitrage +15 %"
    case liquidityIndex = "3. Liquidité 0–100"
    case vintedFloorPrice = "4. Prix Plancher Vinted"
    case pruAllocation = "5. PRU Prorata Display"
    case deadStockRadar = "6. Capital Dormant"
    case retentionScore = "7. Score Rétention /100"
    case brocanteCashOffer = "8. Rachat Cash Brocante"
    case roiByLanguage = "9. ROI FR vs KR vs JP"
    case resellWindow = "10. Fenêtre Revente"

    var id: String { rawValue }
    var icon: String {
        switch self {
        case .sealedVsTikTok: return "chart.line.uptrend.xyaxis"
        case .underpricedArbitrage: return "bolt.badge.a.fill"
        case .liquidityIndex: return "gauge.with.dots.needle.67percent"
        case .vintedFloorPrice: return "shield.lefthalf.filled"
        case .pruAllocation: return "divide.circle.fill"
        case .deadStockRadar: return "hourglass.bottomhalf.filled"
        case .retentionScore: return "waveform.path.ecg"
        case .brocanteCashOffer: return "banknote.fill"
        case .roiByLanguage: return "globe.asia.australia.fill"
        case .resellWindow: return "clock.arrow.2.circlepath"
        }
    }
}

enum ProIntelligenceMath {
    nonisolated static func liquidityScore(language: CardLanguage, marketQuote: Double, condition: CardCondition) -> Int {
        var score = 50
        switch language {
        case .fr: score += 25
        case .jp: score += 15
        case .en: score += 12
        case .kr: score += 8
        default: score += 4
        }
        if marketQuote >= 5 && marketQuote <= 80 { score += 15 }
        else if marketQuote > 80 { score += 8 }
        else { score -= 5 }
        switch condition {
        case .mint, .nearMint: score += 10
        case .excellent: score += 4
        case .good: score -= 5
        default: score -= 18
        }
        return min(max(score, 5), 100)
    }

    nonisolated static func vintedFloorPrice(purchasePrice: Double, urssafPercent: Double, isPersonal: Bool) -> Double {
        let tax = isPersonal ? 0.0 : (urssafPercent / 100.0)
        return max(1.0, (purchasePrice / max(0.5, 1.0 - tax)) + 0.50)
    }

    nonisolated static func tiktokRetentionScore(durationSec: Double, firstHitSec: Double, hitCount: Int, hasMaxiHit: Bool) -> Int {
        var score = 50
        if firstHitSec <= 6.0 { score += 18 } else if firstHitSec <= 12.0 { score += 8 } else { score -= 12 }
        if durationSec >= 20 && durationSec <= 55 { score += 15 } else if durationSec > 75 { score -= 10 }
        if hitCount >= 3 { score += 10 } else if hitCount == 0 { score -= 20 }
        if hasMaxiHit { score += 12 }
        return min(max(score, 10), 100)
    }

    nonisolated static func allocatePRUProrata(boxCostEUR: Double, hitValuesEUR: [Double]) -> [Double] {
        let total = hitValuesEUR.reduce(0, +)
        guard total > 0, boxCostEUR > 0 else { return hitValuesEUR.map { _ in 0 } }
        return hitValuesEUR.map { ($0 / total) * boxCostEUR }
    }
}

struct ProIntelligenceSuiteView: View {
    @Environment(\.dismiss) private var dismiss
    @Query private var items: [StockItem]
    @Query(sort: \PriceSnapshot.date) private var snapshots: [PriceSnapshot]

    @State private var selectedTool: ProIntelligenceTool = .sealedVsTikTok

    // Tool 1: Sealed vs TikTok
    @State private var sealedBuyCost: Double = 145.0
    @State private var sealedResalePrice: Double = 185.0
    @State private var expectedHitsValue: Double = 165.0
    @State private var estimatedViewsTrafficEUR: Double = 35.0

    // Tool 5: PRU Prorata
    @State private var boxCostInput: Double = 55.0
    @State private var hitValuesText: String = "35, 18, 12, 4"

    // Tool 7: Retention Score
    @State private var vidDurationSec: Double = 42
    @State private var vidFirstHitSec: Double = 4.5
    @State private var vidHitCount: Int = 4
    @State private var vidHasMaxiHit: Bool = true

    // Tool 8: Brocante Cash Offer
    @State private var lotMarketTotalEUR: Double = 120.0
    @State private var buyoutPercent: Double = 62.0

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    // Horizontal 10-tool pill selector
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(ProIntelligenceTool.allCases) { tool in
                                Button {
                                    withAnimation(PVTheme.snappySpring) { selectedTool = tool }
                                    Haptics.selection()
                                } label: {
                                    Label(tool.rawValue, systemImage: tool.icon)
                                        .font(.caption.bold())
                                        .foregroundStyle(selectedTool == tool ? .white : PVTheme.textSecondary)
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 9)
                                        .background(
                                            selectedTool == tool ? PVTheme.accentPrimary : PVTheme.bgSurface,
                                            in: Capsule()
                                        )
                                        .overlay(Capsule().strokeBorder(PVTheme.borderSubtle, lineWidth: 1))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    activeToolView
                }
                .padding(16)
            }
            .background(PVProAmbientBackdrop(accent: PVTheme.accentPrimary))
            .navigationTitle("Intelligence & Arbitrage (10)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fermer") { dismiss() }
                }
            }
        }
    }

    @ViewBuilder
    private var activeToolView: some View {
        switch selectedTool {
        case .sealedVsTikTok:
            let sealedNet = sealedResalePrice - sealedBuyCost
            let openNet = (expectedHitsValue + estimatedViewsTrafficEUR) - sealedBuyCost
            let recommendOpen = openNet >= sealedNet
            VStack(alignment: .leading, spacing: 12) {
                PVProSectionHeader("1. Vendre Scellé vs Ouvrir en TikTok", subtitle: "Compare le gain immédiat scellé vs ouverture + trafic PokéPoka")
                HStack(spacing: 10) {
                    PVProKPITile(label: "Gain Scellé Net", value: formatSignedEUR(sealedNet), tint: PVTheme.accentPrimary)
                    PVProKPITile(label: "Gain Ouvrir+TikTok", value: formatSignedEUR(openNet), tint: recommendOpen ? PVTheme.positive : PVTheme.warning)
                }
                Text(recommendOpen ? "VERDICT : OUVRIR POUR TIKTOK / SHORTS (+\(formatEUR(openNet - sealedNet)) d'avantage estimé)" : "VERDICT : GARDER / VENDRE SCELLÉ (+\(formatEUR(sealedNet - openNet)) d'avantage)")
                    .font(.caption.bold())
                    .foregroundStyle(recommendOpen ? PVTheme.positive : PVTheme.accentGold)
                numberRow("Coût d'achat (€)", value: $sealedBuyCost)
                numberRow("Prix vente scellé (€)", value: $sealedResalePrice)
                numberRow("Moyenne hits estimée (€)", value: $expectedHitsValue)
                numberRow("Valeur trafic boutique / vues (€)", value: $estimatedViewsTrafficEUR)
            }
            .pvCardSurface()

        case .underpricedArbitrage:
            let flagged = items.filter { $0.quantity > 0 && $0.targetSalePriceUnit > 0 && $0.marketQuoteUnit >= $0.targetSalePriceUnit * 1.15 }
            VStack(alignment: .leading, spacing: 12) {
                PVProSectionHeader("2. Détecteur d'Arbitrage (+15 %)", subtitle: "Cartes en stock dont la cote dépasse ton prix affiché")
                if flagged.isEmpty {
                    Text("Aucune carte sous-cotée (+15 %) détectée — tes prix de vente sont à jour !")
                        .font(.caption).foregroundStyle(PVTheme.positive)
                } else {
                    ForEach(flagged.prefix(20)) { it in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(it.name).font(.subheadline.bold())
                                Text("Affiché : \(formatEUR(it.targetSalePriceUnit)) → Cote : \(formatEUR(it.marketQuoteUnit))")
                                    .font(.caption2.monospacedDigit()).foregroundStyle(PVTheme.textSecondary)
                            }
                            Spacer()
                            PVProPill(text: "+\(formatEUR(it.marketQuoteUnit - it.targetSalePriceUnit))", tint: PVTheme.positive, showDot: false)
                        }
                    }
                }
            }
            .pvCardSurface()

        case .liquidityIndex:
            let scored = items.filter { $0.quantity > 0 }.prefix(25).map { it in
                (it, ProIntelligenceMath.liquidityScore(language: it.language, marketQuote: it.marketQuoteUnit, condition: it.condition))
            }.sorted { $0.1 > $1.1 }
            VStack(alignment: .leading, spacing: 10) {
                PVProSectionHeader("3. Indice de Liquidité (0–100)", subtitle: "Vitesse de vente estimée par langue, état et tranche de prix")
                ForEach(scored, id: \.0.id) { pair in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(pair.0.name) [\(pair.0.language.shortCode)]").font(.caption.bold())
                            Text("État \(pair.0.condition.code) · \(formatEUR(pair.0.marketQuoteUnit))")
                                .font(.caption2.monospacedDigit()).foregroundStyle(PVTheme.textSecondary)
                        }
                        Spacer()
                        PVProPill(text: "\(pair.1)/100", tint: pair.1 >= 75 ? PVTheme.positive : (pair.1 >= 50 ? PVTheme.warning : PVTheme.negative), showDot: false)
                    }
                }
            }
            .pvCardSurface()

        case .vintedFloorPrice:
            VStack(alignment: .leading, spacing: 10) {
                PVProSectionHeader("4. Prix Plancher Négociation Vinted", subtitle: "Prix minimum rentable après PRU + URSSAF (12,3 % en Pro)")
                ForEach(items.filter { $0.quantity > 0 && $0.purchasePriceUnit > 0 }.prefix(25)) { it in
                    let floor = ProIntelligenceMath.vintedFloorPrice(purchasePrice: it.purchasePriceUnit, urssafPercent: 12.3, isPersonal: it.isPersonal)
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(it.name) (\(it.isPersonal ? "Perso" : "Pro"))").font(.caption.bold())
                            Text("PRU : \(formatEUR(it.purchasePriceUnit))").font(.caption2.monospacedDigit()).foregroundStyle(PVTheme.textSecondary)
                        }
                        Spacer()
                        PVProPill(text: "Min \(formatEUR(floor))", tint: PVTheme.accentGold, showDot: false)
                    }
                }
            }
            .pvCardSurface()

        case .pruAllocation:
            let vals = hitValuesText.split(separator: ",").compactMap { Double($0.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")) }
            let allocated = ProIntelligenceMath.allocatePRUProrata(boxCostEUR: boxCostInput, hitValuesEUR: vals)
            VStack(alignment: .leading, spacing: 12) {
                PVProSectionHeader("5. Répartition Auto PRU Display / Coffret", subtitle: "Ventile le coût d'achat au prorata de la valeur de chaque hit")
                numberRow("Coût coffret / display (€)", value: $boxCostInput)
                TextField("Cotes des hits séparées par virgule (ex: 35, 18, 12, 4)", text: $hitValuesText)
                    .textFieldStyle(.roundedBorder)
                ForEach(Array(zip(vals, allocated).enumerated()), id: \.offset) { idx, pair in
                    HStack {
                        Text("Hit #\(idx + 1) (Cote \(formatEUR(pair.0)))").font(.caption.bold())
                        Spacer()
                        Text("PRU : \(formatEUR(pair.1))").font(.caption.bold().monospacedDigit()).foregroundStyle(PVTheme.accentPrimary)
                    }
                }
            }
            .pvCardSurface()

        case .deadStockRadar:
            let dormant = items.filter { $0.quantity > 0 && $0.isDormant }
            let dormantVal = dormant.reduce(0.0) { $0 + $1.totalMarketValue }
            VStack(alignment: .leading, spacing: 10) {
                PVProSectionHeader("6. Radar Capital Dormant (> 30 j)", subtitle: "Libère du cash réinvestissable en lots -10 % / -15 %")
                PVProKPITile(label: "Capital Bloqué", value: formatEUR(dormantVal), delta: "\(dormant.count) articles > 30j", tint: dormant.isEmpty ? PVTheme.positive : PVTheme.warning)
                ForEach(dormant.prefix(15)) { it in
                    HStack {
                        Text(it.name).font(.caption.bold())
                        Spacer()
                        Text("Lot -15 % : \(formatEUR(it.marketQuoteUnit * 0.85))")
                            .font(.caption2.bold().monospacedDigit()).foregroundStyle(PVTheme.warning)
                    }
                }
            }
            .pvCardSurface()

        case .retentionScore:
            let score = ProIntelligenceMath.tiktokRetentionScore(durationSec: vidDurationSec, firstHitSec: vidFirstHitSec, hitCount: vidHitCount, hasMaxiHit: vidHasMaxiHit)
            VStack(alignment: .leading, spacing: 12) {
                PVProSectionHeader("7. Score de Rétention TikTok / Shorts", subtitle: "Note ta vidéo avant export selon ton rythme de hits")
                PVProKPITile(label: "Score Viral Estimé", value: "\(score) / 100", delta: score >= 75 ? "Prêt à poster !" : "Accélère le 1er hit", tint: score >= 75 ? PVTheme.positive : PVTheme.warning)
                numberRow("Durée vidéo (sec)", value: $vidDurationSec)
                numberRow("Temps avant 1er hit (sec)", value: $vidFirstHitSec)
                Stepper("Nombre de hits : \(vidHitCount)", value: $vidHitCount, in: 0...20)
                Toggle("Contient un Maxi Hit (>= 50 €)", isOn: $vidHasMaxiHit)
            }
            .pvCardSurface()

        case .brocanteCashOffer:
            let maxOffer = lotMarketTotalEUR * (buyoutPercent / 100.0)
            let estNetProfit = (lotMarketTotalEUR * 0.877) - maxOffer
            VStack(alignment: .leading, spacing: 12) {
                PVProSectionHeader("8. Simulateur Rachat Cash Brocante", subtitle: "Calcule ton offre cash max instantanée sur le terrain")
                HStack(spacing: 10) {
                    PVProKPITile(label: "Offre Cash Max", value: formatEUR(maxOffer), tint: PVTheme.accentGold)
                    PVProKPITile(label: "Profit Net Estimé", value: formatSignedEUR(estNetProfit), tint: estNetProfit >= 0 ? PVTheme.positive : PVTheme.negative)
                }
                numberRow("Cote totale du lot (€)", value: $lotMarketTotalEUR)
                VStack(alignment: .leading) {
                    Text("Taux de rachat : \(Int(buyoutPercent)) %").font(.caption.bold())
                    Slider(value: $buyoutPercent, in: 45...75, step: 1)
                }
            }
            .pvCardSurface()

        case .roiByLanguage:
            let langs: [CardLanguage] = [.fr, .kr, .jp, .en]
            VStack(alignment: .leading, spacing: 10) {
                PVProSectionHeader("9. ROI Réel par Langue (FR vs KR vs JP)", subtitle: "Performance nette de ton stock par marché")
                ForEach(langs) { lang in
                    let sub = items.filter { $0.quantity > 0 && $0.language == lang }
                    let cost = sub.reduce(0.0) { $0 + $1.totalPurchaseCost }
                    let val = sub.reduce(0.0) { $0 + $1.totalMarketValue }
                    let roi = cost > 0 ? ((val - cost) / cost) * 100.0 : 0.0
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(lang.label) (\(sub.count) cartes)").font(.subheadline.bold())
                            Text("Investi \(formatEUR(cost)) → Valeur \(formatEUR(val))").font(.caption2.monospacedDigit()).foregroundStyle(PVTheme.textSecondary)
                        }
                        Spacer()
                        PVProPill(text: String(format: "%+.0f%%", roi), tint: roi >= 0 ? PVTheme.positive : PVTheme.negative, showDot: false)
                    }
                }
            }
            .pvCardSurface()

        case .resellWindow:
            let latest = snapshots.last?.totalPortfolioValue ?? 0
            let prev = snapshots.dropLast().last?.totalPortfolioValue ?? latest
            let deltaPct = prev > 0 ? ((latest - prev) / prev) * 100.0 : 0
            VStack(alignment: .leading, spacing: 12) {
                PVProSectionHeader("10. Alerte Fenêtre de Revente", subtitle: "Compare tes snapshots de cotes (Pic de Hype vs Creux)")
                PVProKPITile(
                    label: "Tendance Portefeuille",
                    value: String(format: "%+.1f%%", deltaPct),
                    delta: deltaPct >= 5 ? "Pic de hype : vendre !" : (deltaPct <= -5 ? "Creux : acheter / garder" : "Marché stable"),
                    tint: deltaPct >= 5 ? PVTheme.positive : (deltaPct <= -5 ? PVTheme.accentGold : PVTheme.accentPrimary)
                )
                Text("Historique analysé : \(snapshots.count) snapshots de cotes enregistrés.")
                    .font(.caption).foregroundStyle(PVTheme.textSecondary)
            }
            .pvCardSurface()
        }
    }

    private func numberRow(_ label: String, value: Binding<Double>) -> some View {
        HStack {
            Text(label).font(.caption)
            Spacer()
            TextField("0", value: value, format: .number)
                .keyboardType(.decimalPad)
                .textFieldStyle(.roundedBorder)
                .frame(width: 96)
                .multilineTextAlignment(.trailing)
        }
    }

    private func formatEUR(_ v: Double) -> String {
        String(format: "%.2f €", v).replacingOccurrences(of: ".", with: ",")
    }

    private func formatSignedEUR(_ v: Double) -> String {
        String(format: "%+.2f €", v).replacingOccurrences(of: ".", with: ",")
    }
}
