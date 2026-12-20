import SwiftUI
import SwiftData
import WebKit
import UIKit

struct VintedBridgeView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    let item: StockItem?

    @State private var webView = WKWebView(frame: .zero, configuration: WKWebViewConfiguration())
    @State private var templateStyle: VintedTemplateStyle = .proCollector
    @State private var usePsychoPrice: Bool = true
    @State private var addNegotiationBuffer: Bool = true
    @State private var toastMessage: String?

    private func computedPrice(for item: StockItem) -> Double {
        let base = item.effectiveSalePriceUnit > 0 ? item.effectiveSalePriceUnit : item.effectiveValuationUnit
        return usePsychoPrice
            ? VintedScriptProvider.psychologicalPrice(from: base, addNegotiationBuffer: addNegotiationBuffer)
            : base
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if let item {
                    HStack(spacing: 8) {
                        Picker("Template", selection: $templateStyle) {
                            ForEach(VintedTemplateStyle.allCases) { s in
                                Text(s.rawValue).tag(s)
                            }
                        }
                        .pickerStyle(.segmented)

                        Toggle("+10% négo", isOn: $addNegotiationBuffer)
                            .toggleStyle(.button)
                            .font(.caption.bold())
                            .tint(KardsTokens.accent())
                    }
                    .padding(.horizontal, 12)
                    .padding(.top, 8)
                    .padding(.bottom, 4)

                    HStack {
                        Text("Prix auto : \(computedPrice(for: item).formattedEUR())")
                            .font(.footnote.bold())
                            .foregroundStyle(KardsTokens.gain)
                        Spacer()
                        Text("État Vinted : \(item.condition.code)")
                            .font(KardsFont.micro)
                            .foregroundStyle(KardsTokens.textSecondary)
                    }
                    .padding(.horizontal, 14)
                    .padding(.bottom, 4)
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        if let item {
                            Button {
                                runAutoFill(for: item)
                            } label: {
                                Label("Auto-Remplir tout", systemImage: "bolt.fill")
                            }
                            .buttonStyle(KardsProminentStyle())
                            .tint(KardsTokens.info)

                            Button {
                                UIPasteboard.general.string = VintedScriptProvider.listingTitle(for: item)
                                toastMessage = "Titre SEO copié !"
                                Haptics.selection()
                            } label: {
                                Label("Copier Titre", systemImage: "doc.on.doc")
                            }
                            .buttonStyle(KardsQuietStyle())

                            Button {
                                UIPasteboard.general.string = VintedScriptProvider.listingDescription(for: item, style: templateStyle)
                                toastMessage = "Description copiée !"
                                Haptics.selection()
                            } label: {
                                Label("Copier Desc.", systemImage: "text.alignleft")
                            }
                            .buttonStyle(KardsQuietStyle())

                            Button {
                                linkCurrentURL(for: item)
                            } label: {
                                Label("Lier annonce", systemImage: "link")
                            }
                            .buttonStyle(KardsQuietStyle())
                        }

                        Button {
                            importVisibleSales()
                        } label: {
                            Label("Importer ventes", systemImage: "square.and.arrow.down")
                        }
                        .buttonStyle(KardsQuietStyle())
                    }
                    .font(.footnote.weight(.semibold))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                }

                if let toastMessage {
                    Text(toastMessage)
                        .font(KardsFont.caption)
                        .foregroundStyle(KardsTokens.gain)
                        .padding(.bottom, 6)
                }

                VintedWebViewRepresentable(webView: webView)
            }
            .background(KardsTokens.canvas)
            .navigationTitle("Assistant Vinted")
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
        let title = VintedScriptProvider.listingTitle(for: item)
        let desc = VintedScriptProvider.listingDescription(for: item, style: templateStyle)
        let price = computedPrice(for: item)
        let script = VintedScriptProvider.autoFillScript(title: title, description: desc, priceEUR: price)

        webView.evaluateJavaScript(script) { result, _ in
            if let str = result as? String, str.hasPrefix("OK") {
                toastMessage = "Annonce pré-remplie (\(price.formattedEUR())) ! Vérifiez avant publication."
                Haptics.notification(.success)
            } else {
                UIPasteboard.general.string = desc
                toastMessage = "Ouvrez 'Vendre un article' sur Vinted (description copiée en secours)."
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
