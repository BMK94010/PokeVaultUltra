import SwiftUI
import SwiftData

struct MoreHubView: View {
    @Environment(AppContainer.self) private var container
    @Query private var items: [StockItem]

    @State private var showTrade = false
    @State private var showFiscal = false
    @State private var showLotSplit = false
    @State private var showOffer = false
    @State private var showPhotoStudio = false
    @State private var showLabels = false
    @State private var showThermalCropper = false
    @State private var showBluetoothPrinter = false
    @State private var showBrocante = false
    @State private var showLotBuyout = false
    @State private var showLiveSelling = false
    @State private var showURSSAF = false
    @State private var showAuthenticity = false
    @State private var showMasterSet3x3 = false
    @State private var showEVSimulator = false
    @State private var showParcelProof = false
    @State private var showRepricing = false
    @State private var showMisprints = false
    @State private var showGradingManager = false
    @State private var showArbitrageCycles = false
    @State private var showDigitalTwin = false
    @State private var showLiveOverlayP2P = false
    @State private var showLivePhotoGallery = false
    @State private var showLabelScannerSheet = false
    @State private var showLiveVideoOBSRecorder = false
    @State private var insurancePDFURL: URL?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    NavigationLink { KardsV21HubView() } label: { v21Banner }
                        .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 6, trailing: 12))
                        .listRowBackground(Color.clear)
                }

                Section {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                        Button {
                            Haptics.selection()
                            KardsMotion.animate(KardsMotion.snappy) { container.selectedTab = .social }
                        } label: {
                            quickHubCard(title: "Studio Réseaux", subtitle: "TikTok & Shorts 9:16", icon: "play.rectangle.fill", tint: KardsTokens.studio)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Studio Réseaux, TikTok et Shorts")

                        Button { showFiscal = true; Haptics.selection() } label: {
                            quickHubCard(title: "Fiscalité", subtitle: "DAC7 & micro-entreprise", icon: "building.columns.fill", tint: KardsTokens.info)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Fiscalité et trésorerie")

                        Button { showLiveVideoOBSRecorder = true; Haptics.impact(.medium) } label: {
                            quickHubCard(title: "Studio 9:16", subtitle: "Caméra Pro & OBS", icon: "video.badge.waveform.fill", tint: KardsTokens.loss)
                        }
                        .buttonStyle(.plain)

                        Button { showLivePhotoGallery = true; Haptics.selection() } label: {
                            quickHubCard(title: "Studio Photo", subtitle: "Galerie & Cartes", icon: "camera.on.rectangle.fill", tint: KardsTokens.accent())
                        }
                        .buttonStyle(.plain)

                        Button { showMasterSet3x3 = true; Haptics.selection() } label: {
                            quickHubCard(title: "Master Sets", subtitle: "Grille 3×3 réelle", icon: "square.grid.3x3.topleft.filled", tint: KardsTokens.gain)
                        }
                        .buttonStyle(.plain)

                        Button { showBrocante = true; Haptics.selection() } label: {
                            quickHubCard(title: "Brocante", subtitle: "Hors-ligne & Lots", icon: "tag.fill", tint: KardsTokens.warning)
                        }
                        .buttonStyle(.plain)
                    }
                    .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 6, trailing: 0))
                    .listRowBackground(Color.clear)
                }

                Group {

                Section("Studio Photo & Galerie Dédiée") {
                    Button { showLivePhotoGallery = true; Haptics.selection() } label: {
                        toolRow(title: "Studio Photo Live & Galerie", subtitle: "Prendre des photos en direct, galerie dédiée & association aux cartes", icon: "camera.on.rectangle.fill", tint: KardsTokens.accent())
                    }
                    Button { showLabelScannerSheet = true; Haptics.selection() } label: {
                        toolRow(title: "Scan Étiquette → Carte & Photos", subtitle: "Scanner un QR / code-barres / texte d'étiquette pour relier à la carte et ses photos", icon: "qrcode.viewfinder", tint: KardsTokens.info)
                    }
                    Button { showLiveVideoOBSRecorder = true; Haptics.selection() } label: {
                        toolRow(title: "Vidéo 9:16 Cotes Auto & Pont OBS PC", subtitle: "Enregistrement vertical avec HUD cotes/rentabilité haut-droit + serveur OBS Wi-Fi", icon: "video.badge.waveform.fill", tint: KardsTokens.loss)
                    }
                }

                Section("Collection & Master Sets") {
                    Button { showMasterSet3x3 = true; Haptics.selection() } label: {
                        toolRow(title: "Master Set Engine 3×3", subtitle: "30ᵉ Anniversaire & 5 blocs · Progression réelle", icon: "square.grid.3x3.topleft.filled", tint: KardsTokens.gain)
                    }
                    NavigationLink { BinderListView() } label: {
                        toolRow(title: "Classeurs & Master Sets", subtitle: "Suivi visuel de complétion", icon: "books.vertical.fill", tint: KardsTokens.accent())
                    }
                    NavigationLink { WishlistView() } label: {
                        toolRow(title: "Wishlist & Alertes Prix", subtitle: "Seuils d'achat surveillés", icon: "star.fill", tint: KardsTokens.warning)
                    }
                    NavigationLink { OpeningTrackerView() } label: {
                        toolRow(title: "Journal d'Ouvertures & ROI", subtitle: "Rentabilité boosters & coffrets", icon: "sparkles", tint: KardsTokens.info)
                    }
                }

                Section("Outils Vendeur & Terrain") {
                    Button { showOffer = true; Haptics.selection() } label: {
                        toolRow(title: "Simulateur d'offres", subtitle: "Lots multi-cartes & marge nette", icon: "function", tint: KardsTokens.gain)
                    }
                    Button { showTrade = true; Haptics.selection() } label: {
                        toolRow(title: "Trade Calculator", subtitle: "Équilibrage d'échanges en direct", icon: "arrow.left.arrow.right", tint: KardsTokens.info)
                    }
                    Button { showLotSplit = true; Haptics.selection() } label: {
                        toolRow(title: "Dégroupage de lot", subtitle: "Calcul PRU au prorata", icon: "square.split.2x2", tint: KardsTokens.info)
                    }
                    Button { showBrocante = true; Haptics.selection() } label: {
                        toolRow(title: "Mode Brocante Hors-Ligne", subtitle: "Deal Check & estimation rapide sans réseau", icon: "tag.fill", tint: KardsTokens.warning)
                    }
                    Button { showLotBuyout = true; Haptics.selection() } label: {
                        toolRow(title: "Rachat de Lot Express", subtitle: "Cote totale + offre max 60 / 65 / 70 %", icon: "shippingbox.and.arrow.backward.fill", tint: KardsTokens.gain)
                    }
                    Button { showLiveSelling = true; Haptics.selection() } label: {
                        toolRow(title: "Mode Live Selling", subtitle: "Whatnot / TikTok · Regroupement acheteurs & colis", icon: "video.fill", tint: KardsTokens.info)
                    }
                    Button { showURSSAF = true; Haptics.selection() } label: {
                        toolRow(title: "URSSAF Pro, Facture & Anti-Faux", subtitle: "Export compta Pro, facture PDF & checklist", icon: "building.columns.fill", tint: KardsTokens.warning)
                    }
                    Button { showAuthenticity = true; Haptics.selection() } label: {
                        toolRow(title: "Anti-Faux Raw & Anti-Reseal Scellé", subtitle: "Analyse optique photo CMJN + checklist pro", icon: "checkmark.shield.fill", tint: KardsTokens.loss)
                    }
                    Button { showEVSimulator = true; Haptics.selection() } label: {
                        toolRow(title: "Simulateur EV : Scellé vs Ouverture", subtitle: "Espérance de gain hits vs CAGR scellé", icon: "chart.line.uptrend.xyaxis", tint: KardsTokens.info)
                    }
                    Button { showRepricing = true; Haptics.selection() } label: {
                        toolRow(title: "Moteur de Repricing Pro", subtitle: "Stock dormant > 21j & réalignement cote 1-tap", icon: "arrow.triangle.2.circlepath.circle.fill", tint: KardsTokens.warning)
                    }
                    Button { showParcelProof = true; Haptics.selection() } label: {
                        toolRow(title: "Preuve Colis Anti-Litige SHA-256", subtitle: "Empreinte cryptographique photo/vidéo colis", icon: "lock.doc.fill", tint: KardsTokens.info)
                    }
                    Button { showMisprints = true; Haptics.selection() } label: {
                        toolRow(title: "Détecteur Misprints & Miscuts", subtitle: "Crimp, Ink Shift, Alignment Dot & prime CGC", icon: "wand.and.stars", tint: KardsTokens.info)
                    }
                    Button { showGradingManager = true; Haptics.selection() } label: {
                        toolRow(title: "Envois Gradation (CollectAura / PCA / PSA)", subtitle: "Calcul ROI Grade 9 vs 10 & bordereau d'envoi", icon: "rosette", tint: KardsTokens.gain)
                    }
                    Button { showArbitrageCycles = true; Haptics.selection() } label: {
                        toolRow(title: "Radar Arbitrage & Cycles Reprint", subtitle: "Risque Reprint 5 blocs + 30 ans & plus-values", icon: "waveform.path.ecg", tint: KardsTokens.accent())
                    }
                    Button { showLiveOverlayP2P = true; Haptics.selection() } label: {
                        toolRow(title: "Overlay Live OBS/TikTok & Sync P2P", subtitle: "Compteur hits ChromaKey + iPhone ↔ iPad 0 €", icon: "dot.radiowaves.left.and.right", tint: KardsTokens.info)
                    }
                    Button { showDigitalTwin = true; Haptics.selection() } label: {
                        toolRow(title: "Digital Twin QR, CSV & Backup AES-256", subtitle: "Carte QR, export Cardmarket/Collectr & coffre chiffré", icon: "qrcode.viewfinder", tint: KardsTokens.info)
                    }
                    Button { showPhotoStudio = true; Haptics.selection() } label: {
                        toolRow(title: "Studio Photo Vinted", subtitle: "Recadrage 1:1 et 4:5 propre", icon: "photo.artframe", tint: KardsTokens.info)
                    }
                }

                Section("PDF & Pilotage") {
                    Button { showThermalCropper = true; Haptics.selection() } label: {
                        toolRow(title: "Bordereaux Thermiques 100×150", subtitle: "Découpe auto PDF Vinted (Mondial Relay, Shop2Shop…)", icon: "printer.dotmatrix.filled.and.paper", tint: KardsTokens.gain)
                    }
                    Button { showBluetoothPrinter = true; Haptics.selection() } label: {
                        toolRow(title: "Imprimante Bluetooth", subtitle: "Connecter ton imprimante d'étiquettes (Y41BT…)", icon: "printer.fill", tint: KardsTokens.gain)
                    }
                    .accessibilityLabel("Imprimante Bluetooth")
                    Button { showLabels = true; Haptics.selection() } label: {
                        toolRow(title: "Étiquettes QR (AirPrint)", subtitle: "Impression rapide pour classeurs", icon: "qrcode", tint: KardsTokens.info)
                    }
                    Button {
                        Haptics.selection()
                        let data = InsuranceReportGenerator.generatePDF(items: items)
                        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Dossier_Assurance_PokeVault.pdf")
                        try? data.write(to: url, options: .atomic)
                        insurancePDFURL = url
                    } label: {
                        toolRow(title: "Dossier Assurance PDF", subtitle: "Inventaire valorisé exportable", icon: "doc.richtext.fill", tint: KardsTokens.info)
                    }
                    NavigationLink { AnalyticsPilotageView() } label: {
                        toolRow(title: "Analytics & Pilotage", subtitle: "Marges, canaux et performances", icon: "chart.bar.xaxis", tint: KardsTokens.accent())
                    }
                }

                Section("Application") {
                    NavigationLink { SettingsView() } label: {
                        toolRow(title: "Réglages & Sécurité", subtitle: "Face ID, sauvegarde JSON & URSSAF", icon: "gearshape.fill", tint: KardsTokens.textSecondary)
                    }
                }
            }
                .listRowBackground(KardsTokens.surface)
            }
            .kardsListStyle()
            .listStyle(.insetGrouped)
            .scrollIndicators(.hidden)
            .navigationTitle("Réglages")
            .sheet(isPresented: $showTrade) { TradeCalculatorView() }
            .sheet(isPresented: $showLotSplit) { LotSplitView() }
            .sheet(isPresented: $showOffer) { OfferSimulatorView() }
            .sheet(isPresented: $showPhotoStudio) { StudioPhotoView() }
            .sheet(isPresented: $showFiscal) { NavigationStack { FiscalDashboardView() } }
            .sheet(isPresented: $showLabels) { LabelPrinterView(items: items.filter { $0.quantity > 0 }) }
            .sheet(isPresented: $showThermalCropper) { ThermalLabelCropperView() }
            .sheet(isPresented: $showBluetoothPrinter) { BluetoothPrinterView() }
            .sheet(isPresented: $showBrocante) { BrocanteHunterView() }
            .sheet(isPresented: $showLotBuyout) { LotBuyoutEstimatorView() }
            .sheet(isPresented: $showLiveSelling) { LiveSellingSessionView() }
            .sheet(isPresented: $showURSSAF) { URSSAFAndInvoiceView() }
            .sheet(isPresented: $showAuthenticity) { AuthenticityInspectorView() }
            .sheet(isPresented: $showMasterSet3x3) { MasterSetTrackerView() }
            .sheet(isPresented: $showEVSimulator) { SealedEVSimulatorView() }
            .sheet(isPresented: $showParcelProof) { ParcelProofHashView() }
            .sheet(isPresented: $showRepricing) { RepricingEngineView() }
            .sheet(isPresented: $showMisprints) { MisprintDetectorView() }
            .sheet(isPresented: $showGradingManager) { GradingSubmissionManagerView() }
            .sheet(isPresented: $showArbitrageCycles) { MarketArbitrageAndCycleView() }
            .sheet(isPresented: $showDigitalTwin) { DigitalTwinAndMigrationView() }
            .sheet(isPresented: $showLiveOverlayP2P) { LiveOverlayAndP2PView() }
            .sheet(isPresented: $showLivePhotoGallery) { LiveCardPhotoStudioView() }
            .sheet(isPresented: $showLabelScannerSheet) {
                NavigationStack {
                    LabelScannerTabView()
                        .navigationTitle("Scan d'étiquette")
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) {
                                Button("Fermer") { showLabelScannerSheet = false }
                            }
                        }
                }
            }
            .fullScreenCover(isPresented: $showLiveVideoOBSRecorder) {
                LiveVideoRecorderAndOBSView()
            }
            .sheet(item: Binding(
                get: { insurancePDFURL.map { ShareableURL(url: $0) } },
                set: { if $0 == nil { insurancePDFURL = nil } }
            )) { ShareSheet(activityItems: [$0.url]) }
        }
    }

    private var v21Banner: some View {
        HStack(spacing: KardsMetrics.s3) {
            KardsIconBadge(icon: "sparkles", tint: KardsTokens.studio)
            VStack(alignment: .leading, spacing: 2) {
                Text("Nouveautés v21")
                    .font(.headline)
                    .foregroundStyle(KardsTokens.text)
                Text("Drop & Rip · Repricing · Master Sets · Photo IA · Fiscalité")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(KardsTokens.textSecondary)
                    .lineLimit(2)
            }
            Spacer(minLength: 0)
        }
        .padding(KardsMetrics.s4)
        .background(
            LinearGradient(colors: [KardsTokens.studio.opacity(0.22), KardsTokens.surface],
                           startPoint: .topLeading, endPoint: .bottomTrailing),
            in: RoundedRectangle(cornerRadius: KardsMetrics.rL, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: KardsMetrics.rL, style: .continuous)
                .strokeBorder(KardsTokens.studio.opacity(0.35), lineWidth: 1)
        )
        .accessibilityElement(children: .combine)
    }

    private func quickHubCard(title: String, subtitle: String, icon: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: icon)
                .font(.body.weight(.bold))
                .foregroundStyle(tint)
                .frame(width: 34, height: 34)
                .accessibilityHidden(true)
                .background(tint.opacity(0.15), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(KardsTokens.text)
                    .lineLimit(1)
                Text(subtitle)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(KardsTokens.textSecondary)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .kardsCard(padding: 12, radius: 18, tint: tint.opacity(0.35))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }

    private func toolRow(title: String, subtitle: String, icon: String, tint: Color) -> some View {
        KardsRow(title, subtitle: subtitle) {
            KardsIconBadge(icon: icon, tint: tint)
        }
    }
}
