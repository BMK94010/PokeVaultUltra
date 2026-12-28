import SwiftUI
import SwiftData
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
    @State var pendingPostDeletion: ScheduledSocialPost?
    @State var pendingVideoDeletion: SavedSocialVideo?
    @State var selectedSection: StudioSection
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
    init(section: StudioSection = .studio) {
        _selectedSection = State(initialValue: section)
    }

    private var photosSpace: some View {
        VStack(spacing: KardsMetrics.s3) {
            VStack(alignment: .leading, spacing: KardsMetrics.s3) {
                Label("Recto et verso", systemImage: "rectangle.portrait.on.rectangle.portrait")
                    .kardsText(.title2).foregroundStyle(KardsTokens.text)
                Text("Prends les deux photos à la suite, puis choisis la fiche.")
                    .kardsText(.callout).foregroundStyle(KardsTokens.textSecondary)
                KardsButton("Photographier une carte", icon: "camera.fill") {
                    showVintedPhotoStudio = true
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .kardsCard(.hero, padding: KardsMetrics.s4, tint: KardsTokens.vinted)

            photoRow("Photos à associer", subtitle: "Importer des photos et les relier à une carte", icon: "photo.on.rectangle.angled") {
                showPhotoGallery = true
            }
            photoRow("Recadrer une photo", subtitle: "Formats 1:1 et 4:5 pour l'annonce", icon: "crop") {
                showPhotoRetouch = true
            }
            StudioMissingPhotos(workspace: container.activeWorkspace)
        }
    }

    private func photoRow(_ title: String, subtitle: String, icon: String, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.selection()
            action()
        } label: {
            KardsRow(title, subtitle: subtitle, showsChevron: true, leading: {
                KardsIconBadge(icon: icon, tint: KardsTokens.info)
            })
            .kardsCard(padding: KardsMetrics.s3)
        }
        .buttonStyle(.plain)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: KardsMetrics.s4) {
                    HStack {
                        Text("Studio").kardsText(.display).foregroundStyle(KardsTokens.text)
                        Spacer(minLength: 0)
                        KardsSearchButton()
                        Menu {
                            Button { showSocialAPIHub = true } label: { Label("Comptes et statistiques", systemImage: "chart.bar.xaxis") }
                            Button { showProCameraSheet = true } label: { Label("Réglages vidéo", systemImage: "slider.horizontal.3") }
                        } label: {
                            Image(systemName: "ellipsis").frame(width: 44, height: 44)
                                .background(KardsTokens.surfaceRaised, in: Circle())
                        }.accessibilityLabel("Comptes et réglages vidéo")
                    }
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
                        photosSpace.kardsFlat()
                    case .videos:

                        KardsSegmented(
                            items: StudioSection.allCases,
                            selection: $selectedSection,
                            title: { $0.rawValue }
                        )

                        if pickedPhotoItem != nil { ProgressView("Import de la vidéo…") }
                        switch selectedSection {
                        case .studio:
                            heroCreatorCard.kardsFlat()
                            KardsDisclosure("Montage automatique", isOpen: false) { studioAndAISection.kardsFlat() }
                            KardsDisclosure("Idées et objectifs", isOpen: false) { growthToolboxSection.kardsFlat() }
                        case .planner:
                            plannerSection.kardsFlat()
                            KardsDisclosure("Mes vidéos", isOpen: true) { cloudLibrarySection.kardsFlat() }
                        }
                    }
                }
                .padding(.horizontal, KardsMetrics.s5)
                .padding(.top, KardsMetrics.s2)
                .padding(.bottom, KardsMetrics.dockClearance)
            }
            .scrollIndicators(.hidden)
            .background(KardsAmbientBackground(tint: KardsTokens.studio))
            .toolbar(.hidden, for: .navigationBar)
            .kardsFlat()
            .confirmationDialog("Supprimer la publication programmée ?", isPresented: Binding(get: { pendingPostDeletion != nil }, set: { if !$0 { pendingPostDeletion = nil } }), titleVisibility: .visible, presenting: pendingPostDeletion) { post in
                Button("Supprimer", role: .destructive) { store.deleteScheduledPost(post) }
                Button("Annuler", role: .cancel) {}
            }
            .confirmationDialog("Supprimer la vidéo ?", isPresented: Binding(get: { pendingVideoDeletion != nil }, set: { if !$0 { pendingVideoDeletion = nil } }), titleVisibility: .visible, presenting: pendingVideoDeletion) { video in
                Button("Supprimer", role: .destructive) { store.deleteVideo(video) }
                Button("Annuler", role: .cancel) {}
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
            .kardsFlat()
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
            .kardsFlat()
            .sheet(isPresented: $showScheduleSheet) {
                schedulePostSheet.kardsFlat()
            }
            .sheet(item: $shareURL) { item in
                ShareSheet(activityItems: [item.url])
            }
            .kardsFlat()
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
}

private struct StudioMissingPhotos: View {
    @ObservedObject private var gallery = VaultPhotoGalleryStore.shared
    @Query private var cards: [StockItem]
    @State private var selected: StockItem?

    init(workspace: WorkspaceScope) {
        let all = workspace == .all
        let personal = workspace == .perso
        let card = ItemType.singleCard.rawValue
        let descriptor = FetchDescriptor<StockItem>(predicate: #Predicate {
            $0.quantity > 0 && $0.itemTypeRaw == card && (all || $0.isPersonal == personal) &&
            ($0.localImageFilename == nil || $0.localImageFilename == "")
        }, sortBy: [SortDescriptor(\.updatedAt, order: .reverse)])
        _cards = Query(descriptor)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: KardsMetrics.s2) {
            let missing = cards.lazy.filter { gallery.primaryPhoto(for: $0) == nil }.prefix(6)
            KardsSection("À photographier", subtitle: "Choisis une carte pour démarrer la prise de vue.")
            KardsWorkspaceSwitch()
            if missing.isEmpty {
                Text("Aucune carte sans photo dans cet espace.").kardsText(.callout)
                    .foregroundStyle(KardsTokens.textSecondary)
            }
            ForEach(Array(missing)) { item in
                Button { selected = item } label: {
                    KardsRow(item.name, subtitle: item.setName, leading: {
                        NexusHoloCard(item: item, cornerScale: 0.4, intensity: 0).frame(width: 40)
                    }, trailing: { Image(systemName: "camera.fill").foregroundStyle(KardsTokens.accent()) })
                        .kardsCard(padding: KardsMetrics.s3)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Photographier \(item.name), \(item.setName)")
            }
        }
        .fullScreenCover(item: $selected) { VintedPhotoStudioView(preselectedItem: $0) }
    }
}
