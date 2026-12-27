import SwiftUI
import PhotosUI
import UniformTypeIdentifiers
import UIKit

struct SocialStudioHubView: View {
    @Environment(AppContainer.self) var container
    @StateObject var store = SocialVideoCloudStore.shared
    @StateObject var obsServer = OBSLocalHTTPServer.shared
    enum StudioSection: String, CaseIterable, Identifiable {
        case studio = "Créer"
        case planner = "Planifier"

        var id: String { rawValue }
    }

    /// The two halves of the Studio tab: photos for Vinted listings, videos for TikTok and Shorts.
    enum StudioSpace: String, CaseIterable, Identifiable {
        case photos = "Photos Vinted"
        case videos = "Vidéos TikTok"

        var id: String { rawValue }
    }

    @AppStorage("kards.studio.space") private var spaceRaw = StudioSpace.photos.rawValue
    @State var selectedSection: StudioSection = .studio
    @State private var showPhotoGallery = false
    @State private var showPhotoRetouch = false
    @State var showLiveCamera = false
    @State var showInteractiveEditor = false
    @State var editorVideoURL: URL? = nil
    @State var showLiveBuyerCart = false
    @State var showCarousel = false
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
    private var photosSpace: some View {
        VStack(spacing: KardsMetrics.s3) {
            VStack(alignment: .leading, spacing: KardsMetrics.s3) {
                Text("Photos Vinted")
                    .kardsText(.display)
                    .foregroundStyle(KardsTokens.text)
                Text("Photographie le devant puis le dos, puis choisis la carte : les deux photos sont rangées sur sa fiche.")
                    .font(KardsFont.caption)
                    .foregroundStyle(KardsTokens.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                KardsButton("Prendre devant puis dos", icon: "camera.fill") {
                    showVintedPhotoStudio = true
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .kardsCard(padding: KardsMetrics.s4)

            photoRow("Photos à associer", subtitle: "Importer des photos et les relier à une carte", icon: "photo.on.rectangle.angled") {
                showPhotoGallery = true
            }
            photoRow("Recadrer une photo", subtitle: "Formats 1:1 et 4:5 pour l'annonce", icon: "crop") {
                showPhotoRetouch = true
            }
        }
    }

    private func photoRow(_ title: String, subtitle: String, icon: String, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.selection()
            action()
        } label: {
            KardsRow(title, subtitle: subtitle, showsChevron: true, leading: {
                KardsIconBadge(icon: icon)
            })
            .kardsCard(padding: KardsMetrics.s3)
        }
        .buttonStyle(.plain)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    KardsSegmented(
                        items: StudioSpace.allCases,
                        selection: Binding(
                            get: { StudioSpace(rawValue: spaceRaw) ?? .photos },
                            set: { spaceRaw = $0.rawValue }
                        ),
                        title: { $0.rawValue }
                    )

                    switch StudioSpace(rawValue: spaceRaw) ?? .photos {
                    case .photos:
                        photosSpace
                    case .videos:
                        heroCreatorCard

                        KardsSegmented(
                            items: StudioSection.allCases,
                            selection: $selectedSection,
                            title: { $0.rawValue }
                        )

                        switch selectedSection {
                        case .studio:
                            studioAndAISection
                            growthToolboxSection
                        case .planner:
                            plannerSection
                            cloudLibrarySection
                        }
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
            .sheet(isPresented: $showPhotoGallery) { LiveCardPhotoStudioView() }
            .sheet(isPresented: $showPhotoRetouch) { StudioPhotoView() }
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
            .sheet(isPresented: $showCarousel) { KardsCarouselAndMysteryPackView() }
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
