import SwiftUI
import SwiftData
import WebKit

struct VintedBridgeView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    let item: StockItem?

    @State private var webView = WKWebView(frame: .zero, configuration: WKWebViewConfiguration())
    @State private var toastMessage: String?

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        if let item {
                            Button {
                                runAutoFill(for: item)
                            } label: {
                                Label("Remplir l'annonce", systemImage: "wand.and.stars")
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(.teal)

                            Button {
                                linkCurrentURL(for: item)
                            } label: {
                                Label("Lier cette annonce", systemImage: "link")
                            }
                            .buttonStyle(.bordered)
                        }

                        Button {
                            importVisibleSales()
                        } label: {
                            Label("Importer ventes visibles", systemImage: "square.and.arrow.down")
                        }
                        .buttonStyle(.bordered)
                    }
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal)
                    .padding(.vertical, 8)
                }

                if let toastMessage {
                    Text(toastMessage)
                        .font(PVTypography.caption)
                        .foregroundStyle(PVTheme.positive)
                        .padding(.bottom, 6)
                }

                VintedWebViewRepresentable(webView: webView)
            }
            .background(PVTheme.bgPrimary)
            .navigationTitle("Pont Vinted (Local Anti-Ban)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Fermer") { dismiss() } }
            }
            .onAppear {
                let startURL = item?.vintedListingURL.flatMap(URL.init(string:))
                    ?? URL(string: "https://www.vinted.fr/items/new")
                if let startURL {
                    webView.load(URLRequest(url: startURL))
                }
            }
        }
    }

    private func runAutoFill(for item: StockItem) {
        let script = VintedScriptProvider.autoFillScript(
            title: VintedScriptProvider.listingTitle(for: item),
            description: VintedScriptProvider.listingDescription(for: item),
            priceEUR: item.effectiveSalePriceUnit
        )
        webView.evaluateJavaScript(script) { result, _ in
            if (result as? String) == "OK" {
                toastMessage = "Champs pré-remplis ! Vérifiez avant publication."
                Haptics.notification(.success)
            } else {
                toastMessage = "Ouvrez la page 'Vendre un article' sur Vinted puis réessayez."
                Haptics.notification(.warning)
            }
        }
    }

    private func linkCurrentURL(for item: StockItem) {
        guard let url = webView.url?.absoluteString else { return }
        item.vintedListingURL = url
        item.isListedOnVinted = true
        item.updatedAt = Date()
        try? modelContext.save()
        toastMessage = "Annonce liée au stock."
        Haptics.notification(.success)
    }

    private func importVisibleSales() {
        webView.evaluateJavaScript(VintedScriptProvider.importVisibleSalesScript) { result, _ in
            guard let json = result as? String,
                  let data = json.data(using: .utf8),
                  let parsed = try? JSONDecoder().decode([ImportedVintedSale].self, from: data),
                  !parsed.isEmpty else {
                toastMessage = "Ouvrez 'Mes commandes' sur Vinted pour importer."
                return
            }
            let year = Calendar.current.component(.year, from: Date())
            for (idx, row) in parsed.enumerated() {
                modelContext.insert(SaleRecord(
                    receiptNumber: "VNT-\(year)-\(Int.random(in: 1000...9999))-\(idx)",
                    date: Date(),
                    itemName: row.title,
                    grossAmountEUR: row.price,
                    channel: .vinted
                ))
            }
            try? modelContext.save()
            toastMessage = "\(parsed.count) vente(s) Vinted importée(s)."
            Haptics.notification(.success)
        }
    }

    private struct ImportedVintedSale: Codable {
        let title: String
        let price: Double
    }
}

private struct VintedWebViewRepresentable: UIViewRepresentable {
    let webView: WKWebView
    func makeUIView(context: Context) -> WKWebView { webView }
    func updateUIView(_ uiView: WKWebView, context: Context) {}
}
