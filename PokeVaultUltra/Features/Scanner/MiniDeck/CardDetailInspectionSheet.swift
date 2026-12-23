import SwiftUI

// MARK: - Full Card Inspection Sheet (Swipe Up from Mini-Deck)

struct CardDetailInspectionSheet: View {
    let card: ScannedCardResult
    let onAccept: () -> Void
    let onReject: (_ requeue: Bool) -> Void

    @Environment(\.kards) private var k
    @State private var centeringReport: CenteringReport? = nil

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
                        } else if let path = card.localThumbnailPath, let uiImg = UIImage(contentsOfFile: path) {
                            Image(uiImage: uiImg).resizable().scaledToFit()
                        }
                    }
                    .frame(maxHeight: 248)
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .strokeBorder(
                                LinearGradient(
                                    colors: card.isHighValue
                                        ? [Color(kardsHex: 0xE5C16E), Color(kardsHex: 0xE5C16E).opacity(0.35)]
                                        : [Color.white.opacity(0.22), Color.white.opacity(0.06)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ),
                                lineWidth: card.isHighValue ? 2 : 1
                            )
                    )
                    .shadow(color: (card.isHighValue ? Color(kardsHex: 0xE5C16E) : Color.black).opacity(0.32), radius: 18, y: 8)

                    VStack(spacing: 6) {
                        Text(card.name)
                            .font(.system(size: 21, weight: .bold))
                            .foregroundStyle(k.text)
                            .multilineTextAlignment(.center)
                        HStack(spacing: 6) {
                            Text("\(card.setName) · \(card.number)")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(k.textMuted)
                            let isJP = card.language.uppercased() == "JP"
                            Text(card.language.uppercased())
                                .font(.system(size: 10, weight: .bold, design: .rounded))
                                .foregroundStyle(isJP ? Color(kardsHex: 0x5BA8FF) : k.text)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background((isJP ? Color(kardsHex: 0x5BA8FF) : k.textMuted).opacity(0.16), in: Capsule())
                        }
                    }

                    // Price & Confidence Grid
                    HStack(spacing: 10) {
                        statBox(title: "Cote Raw", value: String(format: "%.2f €", card.priceEur), tint: k.gain)
                        statBox(title: "PSA 9 est.", value: String(format: "%.0f €", card.priceEur * 1.45), tint: k.info)
                        statBox(title: "PSA 10 est.", value: String(format: "%.0f €", card.priceEur * 2.80), tint: Color(kardsHex: 0xE5C16E))
                    }

                    HStack(spacing: 10) {
                        statBox(title: "Confiance", value: "\(Int(card.confidence * 100)) %", tint: k.info)
                        statBox(title: "État / Grade", value: card.gradingEstimate ?? (card.conditionEstimate ?? "NM"), tint: k.text)
                        if let trend = card.priceTrend7d {
                            statBox(title: "Tendance 7j", value: trend, tint: trend.hasPrefix("-") ? k.loss : k.gain)
                        }
                    }

                    if let path = card.localThumbnailPath, let uiImg = UIImage(contentsOfFile: path) {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Label("Check Centrage PSA / PCA", systemImage: "viewfinder")
                                    .font(.system(size: 14, weight: .bold))
                                    .foregroundStyle(k.text)
                                Spacer()
                                Button {
                                    centeringReport = CenteringAnalyzer.analyze(image: uiImg)
                                    Haptics.selection()
                                } label: {
                                    Text("Analyser")
                                        .font(.system(size: 12, weight: .bold))
                                        .foregroundStyle(Color(kardsHex: 0x06080D))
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
                                .font(.system(size: 12, weight: .semibold, design: .rounded))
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
                                .font(.system(size: 15, weight: .bold))
                                .foregroundStyle(Color(kardsHex: 0x06080D))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 14)
                                .background(
                                    LinearGradient(colors: [Color(kardsHex: 0x2CE080), Color(kardsHex: 0x09B1BA)], startPoint: .topLeading, endPoint: .bottomTrailing),
                                    in: RoundedRectangle(cornerRadius: 16, style: .continuous)
                                )
                        }
                        .buttonStyle(KardsPressStyle())

                        HStack(spacing: 10) {
                            Button {
                                onReject(true)
                            } label: {
                                Label("Re-scanner", systemImage: "arrow.clockwise")
                                    .font(.system(size: 13, weight: .bold))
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
                                    .font(.system(size: 13, weight: .bold))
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
