import SwiftUI
import SwiftData
import WebKit

struct VintedBridgeView: View {
    @Environment(\.dismiss) var dismiss
    @Environment(\.modelContext) var modelContext
    @Environment(\.scenePhase) var scenePhase
    @Environment(AppContainer.self) var container
    @Query(sort: \StockItem.updatedAt, order: .reverse) var allItems: [StockItem]
    @ObservedObject var gallery = VaultPhotoGalleryStore.shared
    @StateObject var browser = VintedWebCoordinator()
    let item: StockItem?
    var initialPlatform: KardsResalePlatform = .vinted
    var resumeQueue = false
    var editedDraft: VintedWebDraft?
    #if DEBUG
    var fixture: (html: String, url: URL)?
    var fixtureQueue: VintedPublicationQueue?
    var fixtureReady: ((VintedBridgeView) -> Void)?
    #endif

    @State var selection: StockItem?
    @State var started = false
    @State var inSeries = false
    @State var panel: Panel?
    @State var confirmation: Confirmation?
    @State var message: String?
    @State var busy = false
    @State var rows: [VintedWebRow] = []
    @State var replyRevision = ""
    @State var query = ""
    @State var reply = ""
    @State var offerText = ""
    @State var offerRound = 1
    @State var comparisonRevision = ""
    @State var compared = Set<String>()
    @State var useShortText = false
    @State var markup = false
    @AppStorage("pv.vinted.category.v1") var category = ""
    @AppStorage("pv.vinted.brand.v1") var brand = ""
    @AppStorage("pv.vinted.package.v1") var packageSize = ""
    @AppStorage("pv.vinted.condition.v1") var itemCondition = ""
    @AppStorage("pv.vinted.profiles.v1") var profilesData = Data()
    @State var profileName = ""
    @State var profileNotice = ""
    @AppStorage("pv.vinted.autoDraft.v1") var autoDraft = true
    @State var draftPending: UUID?
    @State var corrections: [UUID: VintedWebDraft] = [:]
    @State var batchTask: Task<Void, Never>?
    @State var batchProgress = ""
    @State var pauseRequested = false

    enum Panel: String, Identifiable {
        case stock = "Choisir une fiche", replies = "Réponses rapides", settings = "Réglages de la série"
        case sales = "Ventes à vérifier", compare = "Comparer au stock"
        case series = "Brouillons en série"
        case offer = "Étudier l’offre"
        var id: String { rawValue }
    }

    struct Confirmation: Identifiable {
        let id = UUID()
        let title: String
        let details: String
        let button: String
        let confirm: () -> Void
    }

    var scope: WorkspaceScope { container.activeWorkspace }
    var queue: VintedPublicationQueue {
        #if DEBUG
        if let fixtureQueue { return fixtureQueue }
        #endif
        return .shared
    }
    var pending: [UUID] { queue.remaining(scope, items: allItems) }
    var page: VintedWebPage { VintedWebPage.identify(browser.url) }
    var platform: KardsResalePlatform? { VintedWebPage.platform(browser.url) }
    var photos: [String] { selection.map { gallery.photoFilenames(for: $0) } ?? [] }
    var canSaveDraft: Bool {
        guard autoDraft, let selection, scope.holds(selection), (1...10).contains(photos.count),
              (selection.vintedListingURL ?? "").isEmpty else { return false }
        return !selection.isListedOnVinted && selection.vintedStatus != .sold &&
            (!queue.unconfirmed.contains(selection.id) || (busy && draftPending == selection.id))
    }
    var context: VintedWebContext {
        VintedWebContext(itemID: selection?.id, photos: min(photos.count, 10), remaining: pending.count,
                         inSeries: inSeries, autoDraft: canSaveDraft)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if browser.loading || busy { ProgressView().accessibilityLabel("Chargement") }
                VintedWebViewRepresentable(webView: browser.webView)
                    .allowsHitTesting(batchTask == nil)
                if let failure = browser.failure {
                    KardsButton("\(failure) Réessayer", icon: "arrow.clockwise", kind: .secondary) { browser.retry() }
                } else if let message {
                    Button { self.message = nil } label: {
                        HStack {
                            Text(message).font(.footnote).multilineTextAlignment(.leading)
                            Image(systemName: "xmark.circle")
                        }.frame(minHeight: KardsMetrics.touch)
                    }
                    .accessibilityHint("Masquer le message")
                    .padding(.horizontal, KardsMetrics.s3)
                }
                if batchTask != nil { batchControls.kardsFlat() }
                else { controls.kardsFlat() }
            }
            .background(KardsTokens.canvas)
            .navigationTitle(platform?.label ?? "Navigateur")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Fermer") { dismiss() } }
                ToolbarItem(placement: .primaryAction) { tools }
            }
            .kardsFlat()
            .onAppear(perform: start)
            .onDisappear { batchTask?.cancel(); browser.cancelPendingActions() }
            .onChange(of: scenePhase) { _, phase in
                if phase != .active && batchTask != nil {
                    batchTask?.cancel()
                    browser.cancelPendingActions()
                }
            }
            .onChange(of: context, initial: true) { _, value in browser.update(value) }
            .onChange(of: browser.url) { _, _ in
                if batchTask == nil {
                    message = draftPending != nil ? "Vérifie le brouillon sur Vinted avant de confirmer dans KARDS." : nil
                }
            }
            .onReceive(browser.actions, perform: handle)
            .onReceive(browser.marketEvents, perform: marketEvent)
            .sheet(item: $panel) { current in panelView(current).kardsFlat() }
            .alert(item: $confirmation) { prompt in
                Alert(title: Text(prompt.title), message: Text(prompt.details),
                      primaryButton: .default(Text(prompt.button), action: prompt.confirm),
                      secondaryButton: .cancel(Text("Annuler")))
            }
        }
    }

    private var controls: some View {
        HStack(spacing: KardsMetrics.s1) {
            KardsIconButton("chevron.left", label: "Page précédente") { browser.webView.goBack() }
                .disabled(!browser.canGoBack)
            Button { handle("pick") } label: {
                VStack(alignment: .leading, spacing: KardsMetrics.s1) {
                    Text(selection?.name ?? "Choisir une fiche").font(.subheadline.bold()).lineLimit(2)
                    if let selection {
                        Text(inSeries ? "\(pending.count) à publier" : selection.resolvedSKU)
                            .font(.caption).foregroundStyle(KardsTokens.textSecondary).lineLimit(1)
                    }
                }.frame(maxWidth: .infinity, minHeight: KardsMetrics.touch, alignment: .leading)
            }
            .accessibilityHint("Choisir une fiche du stock")
            if platform == .cardmarket, let selection {
                KardsButton("Remplir", compact: true) { fillMarket(selection) }
            } else if platform == .vinted, let selection {
                if draftPending == selection.id || queue.unconfirmed.contains(selection.id) {
                    KardsButton("Brouillon ?", compact: true) { askToFinish(selection, link: nil, draft: true) }
                        .accessibilityLabel("Confirmer que Vinted a enregistré le brouillon de \(selection.name)")
                } else if page == .create && (inSeries || canSaveDraft) {
                    KardsButton(inSeries ? "Série" : "Remplir", compact: true) { handle(inSeries ? "series" : "all") }
                        .accessibilityLabel(inSeries ? "Préparer la série" : "Remplir et enregistrer en brouillon privé")
                } else if page == .listing {
                    KardsButton(inSeries ? "Lier et suivre" : "Lier", compact: true) { handle("link") }
                } else if !selection.isListedOnVinted && (inSeries || page == .create) {
                    KardsButton("Publiée ?", compact: true) { askToFinish(selection, link: nil) }
                        .accessibilityLabel("Confirmer la publication de \(selection.name)")
                } else {
                    KardsIconButton("plus", label: "Nouvelle annonce") { handle("new") }
                }
            } else if platform == .vinted && page == .create {
                KardsButton("Série", compact: true) { handle("series") }
            } else {
                KardsIconButton("chevron.right", label: "Page suivante") { browser.webView.goForward() }
                    .disabled(!browser.canGoForward)
            }
        }
        .disabled(busy || browser.loading)
        .padding(.horizontal, KardsMetrics.s2)
        .padding(.vertical, KardsMetrics.s1)
    }

    private var tools: some View {
        Menu {
            if platform == .vinted {
                Button("Brouillons en série (\(pending.count))", systemImage: "square.stack") { handle("series") }
                if page == .create || page == .edit {
                    Button(canSaveDraft && page == .create ? "Remplir et enregistrer en brouillon" : "Remplir les champs vides",
                           systemImage: "wand.and.stars") { handle("all") }
                    if !photos.isEmpty { Button("Ajouter les photos", systemImage: "photo") { handle("photos") } }
                }
                if page == .messages {
                    Button("Réponses rapides") { handle("reply") }
                    Button("Étudier l’offre") { handle("offer") }
                }
                if page == .orders { Button("Ventes et colis") { handle("sales") } }
                if page == .search || page == .dressing { Button("Comparer au stock") { handle("compare") } }
                if page == .listing { Button("Lier cette annonce") { handle("link") } }
                Button("Réglages de la série", systemImage: "slider.horizontal.3") { handle("options") }
                if let selection, !selection.isListedOnVinted, selection.vintedStatus != .sold, scope.holds(selection) {
                    Button("Confirmer un brouillon enregistré") { askToFinish(selection, link: nil, draft: true) }
                    Button("Confirmer une publication publique") { askToFinish(selection, link: nil) }
                }
                if inSeries, let selection {
                    if pending.count > 1 {
                        Button("Passer à la suivante", systemImage: "forward.end") { handle("skip") }
                    }
                    Button("Retirer de la série", systemImage: "minus.circle") {
                        confirmation = Confirmation(title: "Retirer de cette série ?", details: selection.name, button: "Retirer") {
                            queue.save(pending.filter { $0 != selection.id }, scope)
                            next()
                        }
                    }
                }
            }
            if !inSeries && pending.count > 0 {
                Button("Reprendre la série (\(pending.count))", systemImage: "play") { handle("resume") }
            }
            Section("Vinted") {
                Button("Nouvelle annonce", systemImage: "plus") { handle("new") }
                Button("Accueil", systemImage: "house") { browser.open(KardsResalePlatform.vinted.baseURL) }
                Button("Messages", systemImage: "bubble.left") { browser.open("https://www.vinted.fr/inbox") }
                Button("Commandes", systemImage: "shippingbox") { browser.open("https://www.vinted.fr/my_orders") }
                if let selection {
                    Button("Comparer les prix", systemImage: "magnifyingglass") { search(selection) }
                    if let address = selection.vintedListingURL, let url = VintedWebPage.canonicalListing(URL(string: address)) {
                        Button("Mon annonce") { browser.open(url.absoluteString) }
                    }
                }
            }
            Section {
                Button("Page suivante", systemImage: "chevron.right") { browser.webView.goForward() }.disabled(!browser.canGoForward)
                Button("Actualiser", systemImage: "arrow.clockwise") { browser.webView.reload() }
                Button("Synchroniser les extensions") { synchronize(); message = "Extensions synchronisées." }
                if platform == .cardmarket, let selection {
                    Button("Lier à Cardmarket") { askToLinkMarket(selection) }
                } else {
                    Button("Cardmarket") { synchronize(); openItem(for: .cardmarket) }
                }
            }
        } label: {
            Image(systemName: "ellipsis.circle").frame(width: KardsMetrics.touch, height: KardsMetrics.touch)
        }.accessibilityLabel("Pages et actions KARDS").disabled(busy)
    }

    private func start() {
        guard !started else { return }
        started = true
        selection = item
        #if DEBUG
        if let fixture {
            browser.draftFixture = fixture.html
            browser.webView.loadHTMLString(fixture.html, baseURL: fixture.url)
            fixtureReady?(self)
            return
        }
        #endif
        if resumeQueue { next() }
        else {
            if initialPlatform == .cardmarket { synchronize() }
            openItem(for: initialPlatform)
        }
    }

    func openItem(for target: KardsResalePlatform) {
        if target == .vinted, selection?.isListedOnVinted == true, let value = selection?.vintedListingURL,
           let url = VintedWebPage.canonicalListing(URL(string: value)) {
            browser.open(url.absoluteString)
        } else if target == .cardmarket, let address = selection?.cardmarketURL,
                  VintedWebPage.platform(URL(string: address)) == .cardmarket {
            browser.open(address)
        } else { browser.open(target.newListingURL) }
    }

    func next() {
        let ids = pending
        queue.save(ids, scope)
        guard let id = ids.first, let first = allItems.first(where: { $0.id == id }) else {
            container.showKardsToast("Série terminée.")
            dismiss()
            return
        }
        inSeries = true
        draftPending = queue.unconfirmed.contains(id) ? id : nil
        selection = first
        message = draftPending == nil ? nil : "Vérifie d’abord si Vinted a enregistré ce brouillon."
        browser.update(context)
        browser.open(KardsResalePlatform.vinted.newListingURL)
    }

    func search(_ item: StockItem) {
        var url = URLComponents(string: "https://www.vinted.fr/catalog")
        url?.queryItems = [URLQueryItem(name: "search_text", value: [item.name, item.cardNumber].compactMap { $0 }.joined(separator: " "))]
        if let address = url?.string { browser.open(address) }
    }
}
