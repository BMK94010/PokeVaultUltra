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
                    .frame(maxHeight: 240)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(card.isHighValue ? Color.yellow : k.line, lineWidth: card.isHighValue ? 2 : 1)
                    )

                    VStack(spacing: 6) {
                        Text(card.name)
                            .font(.title3.bold())
                            .foregroundStyle(k.text)
                        Text("\(card.setName) • \(card.number) • \(card.language.uppercased())")
                            .font(.subheadline)
                            .foregroundStyle(k.textMuted)
                    }

                    // Price & Confidence Grid
                    HStack(spacing: 10) {
                        statBox(title: "Cote Raw", value: String(format: "%.2f €", card.priceEur), tint: k.gain)
                        statBox(title: "PSA 9 est.", value: String(format: "%.0f €", card.priceEur * 1.45), tint: k.info)
                        statBox(title: "PSA 10 est.", value: String(format: "%.0f €", card.priceEur * 2.80), tint: KardsTokens.warning)
                    }

                    HStack(spacing: 10) {
                        statBox(title: "Confiance", value: "\(Int(card.confidence * 100))%", tint: k.info)
                        statBox(title: "État / Grade", value: card.gradingEstimate ?? (card.conditionEstimate ?? "NM"), tint: k.text)
                        if let trend = card.priceTrend7d {
                            statBox(title: "Tendance 7j", value: trend, tint: trend.hasPrefix("-") ? k.loss : k.gain)
                        }
                    }

                    if let path = card.localThumbnailPath, let uiImg = UIImage(contentsOfFile: path) {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text("Check Centrage PSA/PCA")
                                    .font(.subheadline.bold())
                                Spacer()
                                Button("Analyser") {
                                    centeringReport = CenteringAnalyzer.analyze(image: uiImg)
                                }
                                .buttonStyle(.bordered)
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
                                .font(.caption)
                                .padding(10)
                                .background(k.surface, in: RoundedRectangle(cornerRadius: 10))
                            }
                        }
                    }

                    // Actions
                    VStack(spacing: 10) {
                        Button(action: onAccept) {
                            Label("Valider & Ajouter au coffre", systemImage: "checkmark.circle.fill")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.green)
                        .controlSize(.large)

                        HStack(spacing: 10) {
                            Button {
                                onReject(true)
                            } label: {
                                Label("Re-scanner /queue", systemImage: "arrow.clockwise")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.bordered)
                            .tint(.orange)

                            Button(role: .destructive) {
                                onReject(false)
                            } label: {
                                Label("Ignorer", systemImage: "xmark")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.bordered)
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
