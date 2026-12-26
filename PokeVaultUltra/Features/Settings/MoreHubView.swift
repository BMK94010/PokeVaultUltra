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

                Section("Photo et vidéo") {
                    Button { showLivePhotoGallery = true; Haptics.selection() } label: {
                        toolRow(title: "Studio photo", subtitle: "Prendre des photos et les associer aux cartes", icon: "camera.on.rectangle.fill", tint: KardsTokens.accent())
                    }
                    Button { showLabelScannerSheet = true; Haptics.selection() } label: {
                        toolRow(title: "Scanner une étiquette", subtitle: "Retrouver la carte et ses photos par QR ou code-barres", icon: "qrcode.viewfinder", tint: KardsTokens.info)
                    }
                    Button { showLiveVideoOBSRecorder = true; Haptics.selection() } label: {
                        toolRow(title: "Vidéo d'ouverture", subtitle: "Vidéo verticale avec cotes en direct et lien OBS", icon: "video.badge.waveform.fill", tint: KardsTokens.loss)
                    }
                }

                Section("Collection") {
                    Button { showMasterSet3x3 = true; Haptics.selection() } label: {
                        toolRow(title: "Master sets", subtitle: "30ᵉ anniversaire et 5 blocs, progression réelle", icon: "square.grid.3x3.topleft.filled", tint: KardsTokens.gain)
                    }
                    NavigationLink { BinderListView() } label: {
                        toolRow(title: "Classeurs", subtitle: "Suivi visuel de complétion", icon: "books.vertical.fill", tint: KardsTokens.accent())
                    }
                    NavigationLink { WishlistView() } label: {
                        toolRow(title: "Liste d'envies", subtitle: "Seuils d'achat surveillés", icon: "star.fill", tint: KardsTokens.warning)
                    }
                    NavigationLink { OpeningTrackerView() } label: {
                        toolRow(title: "Journal d'ouvertures", subtitle: "Rentabilité des boosters et coffrets", icon: "sparkles", tint: KardsTokens.info)
                    }
                }

                Section("Vente et terrain") {
                    Button { showOffer = true; Haptics.selection() } label: {
                        toolRow(title: "Simulateur d'offres", subtitle: "Lots de cartes et marge nette", icon: "function", tint: KardsTokens.gain)
                    }
                    Button { showTrade = true; Haptics.selection() } label: {
                        toolRow(title: "Calculateur d'échange", subtitle: "Équilibrer un échange en direct", icon: "arrow.left.arrow.right", tint: KardsTokens.info)
                    }
                    Button { showLotSplit = true; Haptics.selection() } label: {
                        toolRow(title: "Dégroupage de lot", subtitle: "Prix de revient au prorata", icon: "square.split.2x2", tint: KardsTokens.info)
                    }
                    Button { showBrocante = true; Haptics.selection() } label: {
                        toolRow(title: "Mode brocante", subtitle: "Estimation rapide sans réseau", icon: "tag.fill", tint: KardsTokens.warning)
                    }
                    Button { showLotBuyout = true; Haptics.selection() } label: {
                        toolRow(title: "Rachat de lot", subtitle: "Cote totale et offre max à 60, 65 ou 70 %", icon: "shippingbox.and.arrow.backward.fill", tint: KardsTokens.gain)
                    }
                    Button { showLiveSelling = true; Haptics.selection() } label: {
                        toolRow(title: "Vente en live", subtitle: "Whatnot et TikTok, acheteurs et colis regroupés", icon: "video.fill", tint: KardsTokens.info)
                    }
                    Button { showURSSAF = true; Haptics.selection() } label: {
                        toolRow(title: "Comptabilité", subtitle: "URSSAF, facture PDF et contrôle d'authenticité", icon: "building.columns.fill", tint: KardsTokens.warning)
                    }
                    Button { showAuthenticity = true; Haptics.selection() } label: {
                        toolRow(title: "Détection de faux", subtitle: "Analyse photo des cartes et des scellés", icon: "checkmark.shield.fill", tint: KardsTokens.loss)
                    }
                    Button { showEVSimulator = true; Haptics.selection() } label: {
                        toolRow(title: "Ouvrir ou garder scellé", subtitle: "Gain espéré à l'ouverture contre valeur du scellé", icon: "chart.line.uptrend.xyaxis", tint: KardsTokens.info)
                    }
                    Button { showRepricing = true; Haptics.selection() } label: {
                        toolRow(title: "Révision des prix", subtitle: "Stock dormant depuis 21 jours, réalignement sur la cote", icon: "arrow.triangle.2.circlepath.circle.fill", tint: KardsTokens.warning)
                    }
                    Button { showParcelProof = true; Haptics.selection() } label: {
                        toolRow(title: "Preuve de colis", subtitle: "Photo ou vidéo horodatée en cas de litige", icon: "lock.doc.fill", tint: KardsTokens.info)
                    }
                    Button { showMisprints = true; Haptics.selection() } label: {
                        toolRow(title: "Erreurs d'impression", subtitle: "Repérer les cartes mal coupées ou mal imprimées", icon: "wand.and.stars", tint: KardsTokens.info)
                    }
                    Button { showGradingManager = true; Haptics.selection() } label: {
                        toolRow(title: "Envois en gradation", subtitle: "Rentabilité note 9 ou 10 et bordereau d'envoi", icon: "rosette", tint: KardsTokens.gain)
                    }
                    Button { showArbitrageCycles = true; Haptics.selection() } label: {
                        toolRow(title: "Risque de réimpression", subtitle: "Réimpressions et plus-values par bloc", icon: "waveform.path.ecg", tint: KardsTokens.accent())
                    }
                    Button { showLiveOverlayP2P = true; Haptics.selection() } label: {
                        toolRow(title: "Habillage de live", subtitle: "Compteur de hits et synchro iPhone ↔ iPad", icon: "dot.radiowaves.left.and.right", tint: KardsTokens.info)
                    }
                    Button { showDigitalTwin = true; Haptics.selection() } label: {
                        toolRow(title: "QR, CSV et coffre chiffré", subtitle: "Carte QR, export Cardmarket et sauvegarde chiffrée", icon: "qrcode.viewfinder", tint: KardsTokens.info)
                    }
                    Button { showPhotoStudio = true; Haptics.selection() } label: {
                        toolRow(title: "Photos Vinted", subtitle: "Recadrage 1:1 et 4:5", icon: "photo.artframe", tint: KardsTokens.info)
                    }
                }

                Section("Impression et suivi") {
                    Button { showThermalCropper = true; Haptics.selection() } label: {
                        toolRow(title: "Bordereaux 100×150", subtitle: "Découpe automatique des PDF Vinted", icon: "printer.dotmatrix.filled.and.paper", tint: KardsTokens.gain)
                    }
                    Button { showBluetoothPrinter = true; Haptics.selection() } label: {
                        toolRow(title: "Imprimante Bluetooth", subtitle: "Connecter ton imprimante d'étiquettes", icon: "printer.fill", tint: KardsTokens.gain)
                    }
                    .accessibilityLabel("Imprimante Bluetooth")
                    Button { showLabels = true; Haptics.selection() } label: {
                        toolRow(title: "Étiquettes QR", subtitle: "Impression rapide pour les classeurs", icon: "qrcode", tint: KardsTokens.info)
                    }
                    Button {
                        Haptics.selection()
                        let data = InsuranceReportGenerator.generatePDF(items: items)
                        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Dossier_Assurance_PokeVault.pdf")
                        try? data.write(to: url, options: .atomic)
                        insurancePDFURL = url
                    } label: {
                        toolRow(title: "Dossier d'assurance", subtitle: "Inventaire valorisé en PDF", icon: "doc.richtext.fill", tint: KardsTokens.info)
                    }
                    NavigationLink { AnalyticsPilotageView() } label: {
                        toolRow(title: "Statistiques", subtitle: "Marges, canaux et performances", icon: "chart.bar.xaxis", tint: KardsTokens.accent())
                    }
                }

                Section("Application") {
                    NavigationLink { SettingsView() } label: {
                        toolRow(title: "Réglages", subtitle: "Face ID, sauvegardes et URSSAF", icon: "gearshape.fill", tint: KardsTokens.textSecondary)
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
                Text("Ouvertures · Révision des prix · Master sets · Photo IA · Fiscalité")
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
