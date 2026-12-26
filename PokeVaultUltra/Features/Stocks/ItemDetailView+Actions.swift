import SwiftUI
import SwiftData
import Charts
import PhotosUI
import UIKit

extension ItemDetailView {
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
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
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
