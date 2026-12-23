import SwiftUI
import Charts
import UIKit

extension ItemDetailView {
    var figures: some View {
        VStack(alignment: .leading, spacing: KardsMetrics.s3) {
            KardsHeroNumber(label: "Prix de vente", value: item.effectiveSalePriceUnit.formattedEUR()) {
                if item.purchasePriceUnit > 0 {
                    KardsDelta(
                        text: "\(item.unrealizedProfitTotal.formattedSignedEUR()) · \(item.unrealizedProfitPercent.formattedSignedPercent())",
                        direction: item.unrealizedProfitTotal > 0 ? 1 : (item.unrealizedProfitTotal < 0 ? -1 : 0)
                    )
                }
            }
            KardsAdaptiveStack {
                KardsStatTile(label: "Prix d'achat", value: item.purchasePriceUnit.formattedEUR())
                KardsStatTile(label: "Cote", value: item.marketQuoteUnit > 0 ? item.marketQuoteUnit.formattedEUR() : "Pas de cote")
            }
        }
    }

    @ViewBuilder var priceHistory: some View {
        if let history = item.priceHistory, history.count >= 2 {
            VStack(alignment: .leading, spacing: KardsMetrics.s3) {
                KardsSection("Historique de cote")
                Chart(history.sorted { $0.date < $1.date }) { snapshot in
                    LineMark(x: .value("Date", snapshot.date), y: .value("Cote", snapshot.valueEUR))
                        .interpolationMethod(.monotone)
                        .foregroundStyle(KardsTokens.accent())
                    AreaMark(x: .value("Date", snapshot.date), y: .value("Cote", snapshot.valueEUR))
                        .interpolationMethod(.monotone)
                        .foregroundStyle(LinearGradient(colors: [KardsTokens.accent().opacity(0.25), .clear],
                                                        startPoint: .top, endPoint: .bottom))
                }
                .frame(height: 160)
                .accessibilityLabel("Courbe de l'historique de cote")
            }
        }
    }

    var gradingSimulator: some View {
        VStack(alignment: .leading, spacing: KardsMetrics.s3) {
            Picker("Société", selection: $gradingCompany) {
                ForEach(GradingCompany.allCases) { company in Text(company.label).tag(company) }
            }
            .pickerStyle(.segmented)

            HStack {
                Text("Valeur estimée une fois gradée")
                    .kardsText(.callout)
                    .foregroundStyle(k.textMuted)
                Spacer()
                TextField("0", value: $estimatedGradedPrice, format: .number)
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                    .kardsText(.amountS)
                    .padding(.horizontal, KardsMetrics.s3)
                    .frame(width: 110, height: KardsMetrics.touch)
                    .background(k.surfaceRaised, in: RoundedRectangle(cornerRadius: KardsMetrics.rS, style: .continuous))
                    .accessibilityLabel("Valeur estimée une fois gradée, en euros")
            }

            let roi = GradingROICalculator.evaluate(
                rawValueEUR: item.effectiveValuationUnit,
                estimatedGradedValueEUR: estimatedGradedPrice,
                company: gradingCompany
            )
            HStack {
                Text("Gain net estimé : \(roi.netGainEUR.formattedSignedEUR())")
                    .kardsText(.bodyStrong)
                    .foregroundStyle(roi.isWorthGrading ? k.gain : k.loss)
                    .currencyStyle()
                Spacer()
                KardsPill(text: roi.isWorthGrading ? "Rentable" : "À éviter", tint: roi.isWorthGrading ? k.gain : k.loss)
            }
        }
    }

    var vintedActions: some View {
        VStack(spacing: KardsMetrics.s2) {
            KardsButton("Ouvrir dans Vinted", icon: "arrow.up.forward.app", kind: .secondary) {
                QoLClipboardHelper.launchDirectInVintedApp(item: item)
            }
            KardsButton("Générer l'annonce", icon: "doc.text", kind: .secondary) { showVintedListing = true }
            KardsButton("Assistant Vinted", icon: "safari", kind: .secondary) { showVintedBridge = true }
        }
    }

    var mediaActions: some View {
        let linkedLabels = labelStore.links(for: item.id)
        return VStack(spacing: KardsMetrics.s2) {
            KardsButton("Prendre une photo", icon: "camera", kind: .secondary) { showPhotoStudio = true }
            KardsButton(linkedLabels.isEmpty ? "Créer une étiquette QR" : "Étiquette \(linkedLabels.first?.code ?? "")",
                        icon: "qrcode.viewfinder", kind: .secondary) {
                if linkedLabels.isEmpty {
                    labelStore.link(code: "PV-\(item.id.uuidString.prefix(6).uppercased())", to: item)
                }
                showLabelPhotosSheet = true
            }
            KardsButton("Exporter la fiche en image", icon: "square.and.arrow.up", kind: .secondary) { exportShowcaseImage() }
        }
    }

    @MainActor
    func exportShowcaseImage() {
        let cardView = VStack(spacing: 16) {
            Text("KARDS")
                .kardsFont(12, weight: .bold)
                .tracking(2)
                .foregroundStyle(.white.opacity(0.65))

            AsyncCachedImage(
                urlString: item.imageURLString,
                localFilename: item.localImageFilename,
                fallbackText: item.name
            )
            .frame(width: 240, height: 335)
            .clipShape(RoundedRectangle(cornerRadius: KardsMetrics.rM, style: .continuous))
            .shadow(color: KardsTokens.accent().opacity(0.4), radius: 20, y: 10)

            VStack(spacing: 6) {
                Text(item.name)
                    .font(.title2.bold())
                    .foregroundStyle(.white)
                Text("\(item.setName)\(item.cardNumber.map { " · #\($0)" } ?? "") · \(item.language.shortCode) · \(item.condition.code)")
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.75))
                if item.effectiveSalePriceUnit > 0 {
                    Text(item.effectiveSalePriceUnit.formattedEUR())
                        .kardsFont(28, weight: .black, design: .rounded)
                        .foregroundStyle(KardsTokens.gain)
                        .padding(.top, 4)
                }
            }
        }
        .padding(32)
        .frame(width: 420, height: 640)
        .background(
            LinearGradient(
                colors: [Color(red: 0.05, green: 0.05, blue: 0.09), Color(red: 0.11, green: 0.12, blue: 0.22)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )

        let renderer = ImageRenderer(content: cardView)
        renderer.scale = 3.0
        if let uiImage = renderer.uiImage, let data = uiImage.pngData() {
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("Vitrine_\(item.name.replacingOccurrences(of: " ", with: "_")).png")
            try? data.write(to: url, options: .atomic)
            showcaseShareURL = url
            Haptics.notification(.success)
        }
    }
}
