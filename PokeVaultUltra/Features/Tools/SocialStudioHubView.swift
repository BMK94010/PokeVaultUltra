import SwiftUI
import PhotosUI
import UniformTypeIdentifiers
import UIKit

struct SocialStudioHubView: View {
    @Environment(AppContainer.self) var container
    @StateObject var store = SocialVideoCloudStore.shared
    @StateObject var obsServer = OBSLocalHTTPServer.shared
    enum StudioSection: String, CaseIterable, Identifiable {
        case studio = "Studio & IA"
        case planner = "Planning"
        case cloud = "Cloud"
        case toolbox = "Croissance"

        var id: String { rawValue }
    }

    @State var selectedSection: StudioSection = .studio
    @State var showLiveCamera = false
    @State var showInteractiveEditor = false
    @State var editorVideoURL: URL? = nil
    @State var showLiveBuyerCart = false
    @State var showSocialAPIHub = false
    @State var showProCameraSheet = false
    @State var proSettings = ProCameraSettings.load()
    // AI Auto-Edit State (Default: ASMR / Sans Voix — keeps booster sound + visual Hook/Outro!)
    @State var selectedVideoForEdit: SavedSocialVideo? = nil

    @State var autoCutSilences = false
    @State var autoSubtitlesFR = false
    @State var addHookAndOutro = true
    @State var hookText = "Ce booster à 5,50 € est-il rentable ?"
    @State var outroText = "pokepoka.com · Abonne-toi !"
    @State var isEditingAI = false
    @State var editProgressText = ""
    // Schedule Sheet State
    @State var showScheduleSheet = false

    @State var scheduleTitle = "Ouverture Booster 30e Anniversaire #Shorts"
    @State var scheduleCaption = "Coût vs Cotes en direct — Dis en commentaire si on est rentable ! pokepoka.com"
    @State var scheduleHashtags = "#pokemon #ouverturebooster #pokepoka #tcg #shorts"
    @State var scheduleDate = Date().addingTimeInterval(3600)
    @State var scheduleTikTok = true
    @State var scheduleYouTube = true
    @State var scheduleVideoId: UUID? = nil
    // Video Import / Share
    @State var pickedPhotoItem: PhotosPickerItem? = nil

    @State var shareURL: ShareableURL? = nil
    @State var activeCopilotTool: SocialCopilotTool? = nil
    @State var toastMessage: String? = nil
    @State private var showVintedPhotoStudio = false
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    // 1. Cinema-Grade Hero Creator Studio Card
                    heroCreatorCard

                    Button {
                        showVintedPhotoStudio = true
                        Haptics.selection()
                    } label: {
                        KardsRow("Studio photo Vinted", subtitle: "Devant, dos, puis association à la fiche", showsChevron: true, leading: {
                            KardsIconBadge(icon: "camera.aperture")
                        })
                        .kardsCard(padding: KardsMetrics.s3)
                    }
                    .buttonStyle(.plain)

                    // 2. Clean 120 Hz Pro Segmented Switcher
                    KardsSegmented(
                        items: StudioSection.allCases,
                        selection: $selectedSection,
                        title: { $0.rawValue }
                    )

                    // 3. Active Section Content
                    switch selectedSection {
                    case .studio:
                        studioAndAISection
                    case .planner:
                        plannerSection
                    case .cloud:
                        cloudLibrarySection
                    case .toolbox:
                        growthToolboxSection
                    }
                }
                .padding(.horizontal, KardsMetrics.s5)
                .padding(.top, KardsMetrics.s2)
                .padding(.bottom, KardsMetrics.dockClearance)
            }
            .scrollIndicators(.hidden)
            .background(KardsAmbientBackground(tint: KardsTokens.studio))
            .navigationTitle("Studio")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button {
                        container.showQuickCommand = true
                        Haptics.selection()
                    } label: {
                        Image(systemName: "magnifyingglass")
                            .font(.subheadline.bold())
                    }
                    .accessibilityLabel("Rechercher partout")
                    Button {
                        showSocialAPIHub = true
                        Haptics.selection()
                    } label: {
                        Image(systemName: "chart.bar.xaxis")
                            .font(.subheadline.bold())
                    }
                    .accessibilityLabel("Statistiques")
                    Button {
                        showLiveBuyerCart = true
                        Haptics.selection()
                    } label: {
                        Image(systemName: "cart.fill")
                            .font(.subheadline.bold())
                    }
                    .accessibilityLabel("Panier de live")
                    Button {
                        showProCameraSheet = true
                        Haptics.selection()
                    } label: {
                        Image(systemName: "slider.horizontal.3")
                            .font(.subheadline.bold())
                    }
                    .accessibilityLabel("Réglages")
                }
            }
            .overlay(alignment: .top) {
                if let toast = toastMessage {
                    Text(toast)
                        .font(.footnote.bold())
                        .foregroundStyle(KardsTokens.onAccent)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .background(KardsTokens.accent().opacity(0.95), in: Capsule())
                        .shadow(radius: 8)
                        .padding(.top, 6)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            .fullScreenCover(isPresented: $showVintedPhotoStudio) { VintedPhotoStudioView() }
            .fullScreenCover(isPresented: $showLiveCamera) {
                LiveVideoRecorderAndOBSView()
            }
            .fullScreenCover(isPresented: $showInteractiveEditor) {
                InteractiveVideoEditorView(initialVideoURL: editorVideoURL)
            }
            .sheet(isPresented: $showProCameraSheet) {
                ProCameraSettingsSheet(settings: Binding(
                    get: { proSettings },
                    set: {
                        proSettings = $0
                        $0.save()
                    }
                ))
            }
            .sheet(isPresented: $showScheduleSheet) {
                schedulePostSheet
            }
            .sheet(item: $shareURL) { item in
                ShareSheet(activityItems: [item.url])
            }
            .sheet(item: $activeCopilotTool) { tool in
                SocialCopilotToolDetailView(tool: tool)
            }
            .sheet(isPresented: $showLiveBuyerCart) {
                LiveBuyerCartView()
            }
            .sheet(isPresented: $showSocialAPIHub) {
                SocialAPIConnectionsAndAnalyticsView()
            }
            .onChange(of: pickedPhotoItem) { _, newItem in
                guard let newItem else { return }
                Task { await importPickedVideo(newItem) }
            }
        }
    }

    // MARK: - 1. v9.0 Obsidian Director's Deck (2-Giant-Bento Hero)
}
