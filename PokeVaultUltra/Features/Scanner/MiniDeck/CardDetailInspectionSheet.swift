import SwiftUI

// MARK: - Full Card Inspection Sheet (Swipe Up from Mini-Deck)

struct CardDetailInspectionSheet: View {
    let card: ScannedCardResult
    let onAccept: () -> Void
    let onReject: (_ requeue: Bool) -> Void

    @Environment(\.kards) private var k
    @State private var centeringReport: CenteringReport? = nil
    @State private var localImage: UIImage?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    // Card image + holographic sheen for high-value pulls
                    ZStack {
                        if let url = card.imageUrl {
                            AsyncImage(url: url) { phase in
                                switch phase {
                                case .success(let image):
                                    image.resizable().scaledToFit()
                                default:
                                    RoundedRectangle(cornerRadius: 14).fill(k.surface).frame(height: 220)
                                }
                            }
                        } else if let localImage {
                            Image(uiImage: localImage).resizable().scaledToFit()
                        }
                    }
                    .frame(maxHeight: 248)
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .strokeBorder(
                                LinearGradient(
                                    colors: card.isHighValue
                                        ? [KardsTokens.accent(.perso), KardsTokens.accent(.perso).opacity(0.35)]
                                        : [Color.white.opacity(0.22), Color.white.opacity(0.06)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ),
                                lineWidth: card.isHighValue ? 2 : 1
                            )
                    )
                    .shadow(color: (card.isHighValue ? KardsTokens.accent(.perso) : Color.black).opacity(0.32), radius: 18, y: 8)

                    VStack(spacing: 6) {
                        Text(card.name)
                            .kardsFont(21, weight: .bold)
                            .foregroundStyle(k.text)
                            .multilineTextAlignment(.center)
                        HStack(spacing: 6) {
                            Text("\(card.setName) · \(card.number)")
                                .kardsFont(13, weight: .medium)
                                .foregroundStyle(k.textMuted)
                            let isJP = card.language.uppercased() == "JP"
                            Text(card.language.uppercased())
                                .kardsFont(10, weight: .bold, design: .rounded)
                                .foregroundStyle(isJP ? KardsTokens.info : k.text)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background((isJP ? KardsTokens.info : k.textMuted).opacity(0.16), in: Capsule())
                        }
                    }

                    // Price & Confidence Grid
                    HStack(spacing: 10) {
                        statBox(title: "Cote Raw", value: card.priceEur.formattedEUR(), tint: k.gain)
                        statBox(title: "PSA 9 est.", value: (card.priceEur * 1.45).formattedEUR(fractionDigits: 0), tint: k.info)
                        statBox(title: "PSA 10 est.", value: (card.priceEur * 2.80).formattedEUR(fractionDigits: 0), tint: KardsTokens.accent(.perso))
                    }

                    HStack(spacing: 10) {
                        statBox(title: "Confiance", value: "\(Int(card.confidence * 100)) %", tint: k.info)
                        statBox(title: "État / Grade", value: card.gradingEstimate ?? (card.conditionEstimate ?? "NM"), tint: k.text)
                        if let trend = card.priceTrend7d {
                            statBox(title: "Tendance 7j", value: trend, tint: trend.hasPrefix("-") ? k.loss : k.gain)
                        }
                    }

                    if let localImage {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Label("Check Centrage PSA / PCA", systemImage: "viewfinder")
                                    .kardsFont(14, weight: .bold)
                                    .foregroundStyle(k.text)
                                Spacer()
                                Button {
                                    centeringReport = CenteringAnalyzer.analyze(image: localImage)
                                    Haptics.selection()
                                } label: {
                                    Text("Analyser")
                                        .kardsFont(12, weight: .bold)
                                        .foregroundStyle(KardsTokens.onAccentColor(for: .pro))
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 6)
                                        .background(KardsTokens.accent(), in: Capsule())
                                }
                            }
                            if let report = centeringReport {
                                HStack {
                                    Text("G/D : \(report.leftRightLabel)")
                                    Spacer()
                                    Text("H/B : \(report.topBottomLabel)")
                                    Spacer()
                                    Text(report.estimatedGrade)
                                        .bold()
                                        .foregroundStyle(k.gain)
                                }
                                .kardsFont(12, weight: .semibold, design: .rounded)
                                .padding(10)
                                .background(k.surfaceRaised, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            }
                        }
                        .kardsCard(padding: 14, radius: 18)
                    }

                    // Actions
                    VStack(spacing: 10) {
                        Button(action: onAccept) {
                            Label("Valider & Ajouter au coffre", systemImage: "checkmark.circle.fill")
                                .kardsFont(15, weight: .bold)
                                .foregroundStyle(KardsTokens.onAccentColor(for: .pro))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 14)
                                .background(
                                    LinearGradient(colors: [KardsTokens.gain, KardsTokens.vinted], startPoint: .topLeading, endPoint: .bottomTrailing),
                                    in: RoundedRectangle(cornerRadius: 16, style: .continuous)
                                )
                        }
                        .buttonStyle(KardsPressStyle())

                        HStack(spacing: 10) {
                            Button {
                                onReject(true)
                            } label: {
                                Label("Re-scanner", systemImage: "arrow.clockwise")
                                    .kardsFont(13, weight: .bold)
                                    .foregroundStyle(k.warn)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 12)
                                    .background(k.warn.opacity(0.14), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            }
                            .buttonStyle(KardsPressStyle())

                            Button(role: .destructive) {
                                onReject(false)
                            } label: {
                                Label("Ignorer", systemImage: "xmark")
                                    .kardsFont(13, weight: .bold)
                                    .foregroundStyle(k.loss)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 12)
                                    .background(k.loss.opacity(0.14), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            }
                            .buttonStyle(KardsPressStyle())
                        }
                    }
                }
                .padding()
            }
            .navigationTitle("Inspection Carte")
            .navigationBarTitleDisplayMode(.inline)
        }
        .task(id: card.localThumbnailPath) {
            localImage = nil
            guard let path = card.localThumbnailPath else { return }
            localImage = await ImageCacheManager.shared.thumbnail(atPath: path, maxPixelSize: 1200)
        }
    }

    private func statBox(title: String, value: String, tint: Color) -> some View {
        VStack(spacing: 3) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(k.textMuted)
            Text(value)
                .font(.subheadline.bold())
                .foregroundStyle(tint)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(k.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}
