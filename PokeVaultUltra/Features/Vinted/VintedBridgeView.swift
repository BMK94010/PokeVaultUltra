import SwiftUI
import SwiftData
import WebKit
import UIKit

/// Unified in-app browser copilot for Vinted & Cardmarket (runs the exact same `kards_overlay.js` as the Safari iOS & Chrome extensions).
struct VintedBridgeView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) var modelContext
    @Environment(AppContainer.self) var container
    @Query(sort: \StockItem.updatedAt, order: .reverse) var allItems: [StockItem]

    let item: StockItem?
    var initialPlatform: KardsResalePlatform = .vinted

    @State var platform: KardsResalePlatform = .vinted
    @State var coordinator = BridgeWebCoordinator()
    @State private var templateStyle: VintedTemplateStyle = .proCollector
    @State private var usePsychoPrice: Bool = true
    @State private var addNegotiationBuffer: Bool = true
    @State var toastMessage: String?

    private func computedPrice(for item: StockItem) -> Double {
        let base = item.effectiveSalePriceUnit > 0 ? item.effectiveSalePriceUnit : item.effectiveValuationUnit
        let vintedP = usePsychoPrice
            ? VintedScriptProvider.psychologicalPrice(from: base, addNegotiationBuffer: addNegotiationBuffer)
            : base
        return platform == .cardmarket ? CrosslistEngine.cardmarketPriceMatchingVintedNet(vintedP) : vintedP
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("Plateforme", selection: $platform) {
                    ForEach(KardsResalePlatform.allCases) { p in
                        Text(p.label).tag(p)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 12)
                .padding(.top, 8)
                .onChange(of: platform) { _, newP in
                    loadStartPage(for: newP)
                }

                if let item {
                    HStack(spacing: 8) {
                        Picker("Template", selection: $templateStyle) {
                            ForEach(VintedTemplateStyle.allCases) { s in
                                Text(s.rawValue).tag(s)
                            }
                        }
                        .pickerStyle(.segmented)

                        Toggle("+10 %", isOn: $addNegotiationBuffer)
                            .toggleStyle(.button)
                            .font(.caption.bold())
                            .tint(KardsTokens.accent())
                    }
                    .padding(.horizontal, 12)
                    .padding(.top, 6)

                    HStack {
                        Text("\(platform.label) : \(computedPrice(for: item).formattedEUR())")
                            .font(.footnote.bold())
                            .foregroundStyle(KardsTokens.gain)
                        Spacer()
                        Text("SKU \(item.resolvedSKU)")
                            .font(KardsFont.micro)
                            .foregroundStyle(KardsTokens.textSecondary)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 4)
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        if let item {
                            let photoCount = VaultPhotoGalleryStore.shared.photoFilenames(for: item).count
                            Button {
                                runAutoFill(for: item)
                            } label: {
                                Label(photoCount > 0 ? "Auto-Remplir + \(photoCount) photo\(photoCount > 1 ? "s" : "")" : "Auto-Remplir", systemImage: "bolt.fill")
                            }
                            .buttonStyle(KardsProminentStyle())

                            if photoCount > 0 && platform == .vinted {
                                Button {
                                    injectPhotosIntoVinted(for: item)
                                } label: {
                                    Label("Photos (\(photoCount))", systemImage: "photo.stack.fill")
                                }
                                .buttonStyle(KardsQuietStyle())
                            }

                            Button {
                                linkCurrentURL(for: item)
                            } label: {
                                Label("Lier annonce", systemImage: "link")
                            }
                            .buttonStyle(KardsQuietStyle())
                        }

                        Button {
                            injectOverlayAndSync()
                            toastMessage = "Copilote K synchronisé (\(allItems.count) cartes)"
                            Haptics.selection()
                        } label: {
                            Label("Sync Copilote K", systemImage: "arrow.triangle.2.circlepath")
                        }
                        .buttonStyle(KardsQuietStyle())

                        if platform == .vinted {
                            Button {
                                importVisibleSales()
                            } label: {
                                Label("Importer ventes", systemImage: "square.and.arrow.down")
                            }
                            .buttonStyle(KardsQuietStyle())
                        }
                    }
                    .font(.footnote.weight(.semibold))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                }

                if let toastMessage {
                    Text(toastMessage)
                        .font(KardsFont.caption)
                        .foregroundStyle(KardsTokens.gain)
                        .padding(.horizontal, 12)
                        .padding(.bottom, 6)
                }

                VintedWebViewRepresentable(webView: coordinator.webView)
            }
            .background(KardsTokens.canvas)
            .navigationTitle("Extension \(platform.label)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Fermer") { dismiss() } }
            }
            .onAppear {
                platform = initialPlatform
                coordinator.onBridgeEvent = { payload in
                    handleBridgeMessage(payload)
                }
                injectOverlayAndSync()
                loadStartPage(for: platform)
            }
        }
    }

    private func loadStartPage(for p: KardsResalePlatform) {
        let existing: String? = (p == .vinted) ? item?.vintedListingURL : item?.cardmarketURL
        let url = existing.flatMap(URL.init(string:)) ?? URL(string: p.newListingURL)
        if let url {
            coordinator.webView.load(URLRequest(url: url))
        }
    }

    private func injectOverlayAndSync() {
        _ = KardsBridgeProtocol.syncOutgoing(
            items: allItems,
            workspace: container.activeWorkspace,
            urssafRatePercent: container.urssafRatePercent
        )
        let json = KardsBridgeProtocol.outgoingJSONString()
        coordinator.installOverlay(outgoingJSON: json)
    }

    private func handleBridgeMessage(_ dict: [String: Any]) {
        guard let kindStr = dict["kind"] as? String,
              let kind = KardsBridgeIncomingEvent.Kind(rawValue: kindStr) else { return }
        let idStr = dict["stockItemId"] as? String
        let event = KardsBridgeIncomingEvent(
            kind: kind,
            platform: dict["platform"] as? String ?? platform.rawValue,
            stockItemId: idStr.flatMap(UUID.init(uuidString:)) ?? item?.id,
            url: dict["url"] as? String,
            title: dict["title"] as? String,
            amountEUR: dict["amountEUR"] as? Double,
            buyerName: dict["buyerName"] as? String,
            orderRef: dict["orderRef"] as? String,
            viewsCount: dict["viewsCount"] as? Int,
            favoritesCount: dict["favoritesCount"] as? Int
        )
        if let msg = KardsBridgeProtocol.applyIncomingEvent(event, items: allItems, context: modelContext) {
            toastMessage = msg
            Haptics.success()
        }
    }

    private func runAutoFill(for item: StockItem) {
        let draft = CrosslistEngine.buildDraft(
            for: item,
            platform: platform,
            templates: KardsSuiteStore.shared.state.customTemplates
        )
        let price = computedPrice(for: item)
        let script = VintedScriptProvider.autoFillScript(title: draft.title, description: draft.body, priceEUR: price)
        coordinator.webView.evaluateJavaScript(script) { result, _ in
            if let str = result as? String, str.hasPrefix("OK") {
                toastMessage = "Pré-rempli (\(price.formattedEUR())) ! Injection des photos…"
                Haptics.success()
                if platform == .vinted {
                    injectPhotosIntoVinted(for: item)
                }
            } else {
                UIPasteboard.general.string = "\(draft.title)\n\n\(draft.body)"
                toastMessage = "Texte copié en secours (ouvre le formulaire \(platform.label))."
                Haptics.notification(.warning)
            }
        }
    }
}
