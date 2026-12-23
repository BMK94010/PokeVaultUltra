import SwiftUI

/// Full-screen swipe-through of the collection to show it to someone (no prices unless asked).
struct CollectionPresentationView: View {
    let items: [StockItem]
    @Environment(\.dismiss) private var dismiss
    @State private var showPrices = false

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Color.black.ignoresSafeArea()
            TabView {
                ForEach(items) { item in
                    VStack(spacing: 14) {
                        KardsCardImage(urlString: item.imageURLString, localFilename: item.localImageFilename,
                                       name: item.name, size: .hero)
                            .frame(maxHeight: 520)
                        Text(item.name)
                            .font(.title2.bold())
                            .foregroundStyle(.white)
                            .multilineTextAlignment(.center)
                        Text("\(item.setName) · \(item.cardNumber ?? "") · \(item.language.shortCode)")
                            .font(.subheadline)
                            .foregroundStyle(.white.opacity(0.7))
                        if showPrices {
                            Text(item.effectiveValuationUnit.formatted(.currency(code: "EUR")))
                                .font(.headline.monospacedDigit())
                                .foregroundStyle(KardsTokens.gain)
                        }
                    }
                    .padding(24)
                    .accessibilityElement(children: .combine)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))

            HStack(spacing: 8) {
                Button {
                    showPrices.toggle()
                } label: {
                    Image(systemName: showPrices ? "eurosign.circle.fill" : "eurosign.circle")
                        .font(.title2)
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel(showPrices ? "Masquer les prix" : "Afficher les prix")
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title2)
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel("Fermer le mode présentation")
            }
            .foregroundStyle(.white)
            .padding()
        }
        .statusBarHidden()
    }
}
