import SwiftUI

enum StudioBoosterDefaults {
    static let titleKey = "pv.studio.boosterTitle.v1"
    static let priceKey = "pv.studio.boosterPrice.v1"
    static let title = "Booster 30e Anniversaire"
    static let price = "5.50"
}

/// Studio vidéo: name and price of the booster shown on the 9:16 camera overlay.
struct StudioBoosterConfigCard: View {
    @AppStorage(StudioBoosterDefaults.titleKey) private var title = StudioBoosterDefaults.title
    @AppStorage(StudioBoosterDefaults.priceKey) private var priceText = StudioBoosterDefaults.price

    var body: some View {
        VStack(alignment: .leading, spacing: KardsMetrics.s3) {
            Label("Booster de la vidéo", systemImage: "rectangle.stack.fill")
                .font(.headline)
                .foregroundStyle(KardsTokens.text)
            HStack(spacing: KardsMetrics.s2) {
                TextField("Nom du booster", text: $title, axis: .vertical)
                    .lineLimit(1...3)
                    .textInputAutocapitalization(.sentences)
                    .submitLabel(.done)
                    .padding(.horizontal, 12)
                    .frame(minHeight: 44)
                    .background(KardsTokens.surfaceRaised, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .accessibilityLabel("Nom du booster")
                HStack(spacing: 4) {
                    TextField("5,50", text: Binding(get: { priceText.replacingOccurrences(of: ".", with: ",") }, set: { priceText = $0 }))
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.trailing)
                        .monospacedDigit()
                    Text("€").foregroundStyle(KardsTokens.textSecondary)
                }
                .padding(.horizontal, 12)
                .frame(width: 104, height: 44)
                .background(KardsTokens.surfaceRaised, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Prix du booster en euros")
            }
            Text("Tu peux modifier le prix pendant la vidéo.")
                .font(.footnote)
                .foregroundStyle(KardsTokens.textSecondary)
        }
        .kardsCard(padding: KardsMetrics.s4)
    }
}
