import SwiftUI
import WebKit

extension VintedBridgeView {
    func draftStep(_ card: StockItem) -> VintedDraftStep {
        VintedDraftStep(id: card.id, name: card.name, draft: draft(for: card),
                        files: gallery.photoFilenames(for: card), needsCheck: queue.unconfirmed.contains(card.id),
                        hasLink: !(card.vintedListingURL ?? "").isEmpty)
    }

    var batchControls: some View {
        HStack {
            VStack(alignment: .leading) {
                Text(batchProgress).kardsText(.callout)
                Text(selection?.name ?? "").kardsText(.caption)
            }
            Spacer()
            KardsButton(pauseRequested ? "Pause prévue" : "Pause", icon: "pause", compact: true) {
                pauseRequested = true
            }
            .disabled(pauseRequested)
            .accessibilityHint("S’arrêter après le brouillon en cours")
        }.padding(KardsMetrics.s3)
    }

    @ViewBuilder var seriesPanel: some View {
        let items = Dictionary(uniqueKeysWithValues: allItems.map { ($0.id, $0) })
        let steps = pending.compactMap { items[$0] }.map(draftStep)
        let ready = steps.filter { $0.issue == nil }
        let blocked = steps.filter { $0.issue != nil }
        Section {
            if !steps.isEmpty {
                Text("\(ready.count) sur \(steps.count) prêtes · \(scope.shortLabel)").kardsText(.title)
                ProgressView(value: Double(ready.count), total: Double(steps.count))
                    .accessibilityLabel("Fiches prêtes")
                KardsButton("Lancer les brouillons (\(ready.count))", icon: "play.fill") {
                    panel = nil
                    let workspace = scope
                    confirmation = Confirmation(
                        title: "Enchaîner \(ready.count) brouillons privés ?",
                        details: "Le formulaire actuel sera remplacé. Garde KARDS ouvert. Seules les fiches confirmées passeront « En ligne » dans KARDS. Rien ne sera publié publiquement.",
                        button: "Lancer"
                    ) { startBatch(ready, workspace: workspace) }
                }.disabled(ready.isEmpty || !autoDraft)
                if !autoDraft { Toggle("Brouillon automatique", isOn: $autoDraft) }
            } else {
                Text("Ajoute une fiche ici ou sélectionne plusieurs cartes dans Stock → Annonces.")
            }
            if let selection, VintedPublicationQueue.eligible(selection, in: scope), !pending.contains(selection.id) {
                Button("Ajouter \(selection.name) à la série") { queue.start([selection], scope: scope) }
                    .frame(minHeight: KardsMetrics.touch)
            }
            Button("Choisir dans le stock") { query = ""; panel = .stock }
                .frame(minHeight: KardsMetrics.touch)
            Button("Réglages et profils") { panel = .settings }.frame(minHeight: KardsMetrics.touch)
        } footer: {
            Text("Touche une fiche pour revoir le texte et le prix. Les corrections restent dans cette fenêtre. Les fiches à compléter restent dans la file.")
        }
        if let selection, queue.unconfirmed.contains(selection.id), !pending.contains(selection.id) {
            Section("Vérification") { verifyDraft(selection) }
        }
        if !blocked.isEmpty {
            Section("À vérifier · \(blocked.count)") {
                ForEach(blocked) { step in
                    if let card = items[step.id] {
                        seriesRow(step, card: card)
                        if step.needsCheck { verifyDraft(card) }
                    }
                }
            }
        }
        if !ready.isEmpty {
            Section("Prêtes · ordre de passage") {
                ForEach(ready) { step in
                    if let card = items[step.id] { seriesRow(step, card: card) }
                }
            }
        }
    }

    private func seriesRow(_ step: VintedDraftStep, card: StockItem) -> some View {
        NavigationLink {
            VintedDraftEditor(step: step) { corrections[step.id] = $0 }
        } label: {
            HStack(spacing: KardsMetrics.s3) {
                KardsCardImage(urlString: nil, localFilename: step.files.first, name: step.name, size: .thumb)
                    .frame(width: KardsMetrics.touch)
                VStack(alignment: .leading, spacing: KardsMetrics.s1) {
                    Text(step.name).kardsText(.bodyStrong)
                    Text("\(card.resolvedSKU) · \(step.files.count) photo(s)").kardsText(.caption)
                    if let issue = step.issue { Label(issue, systemImage: "exclamationmark.circle").kardsText(.callout) }
                    else if !container.privacyManager.isBlurred { Text(step.draft.price.formattedEUR()).kardsText(.callout) }
                }
            }.frame(minHeight: KardsMetrics.touch)
        }
        .swipeActions(edge: .leading, allowsFullSwipe: false) {
            Button("En premier") { queue.start([card], scope: scope) }
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button("À la fin") { queue.postpone(step.id, scope: scope) }
        }
    }

    @ViewBuilder private func verifyDraft(_ card: StockItem) -> some View {
        Button("Vérifier le brouillon de \(card.name)") {
            panel = nil
            confirmation = Confirmation(title: "Brouillon absent de Vinted ?",
                details: "Vérifie \(card.name) sur Vinted. Si le brouillon existe, annule puis utilise « Brouillon ? » sur la fiche. Sinon, autorise un nouvel essai.",
                button: "Absent, autoriser un nouvel essai") {
                queue.flagUnconfirmed(card.id, false)
                if draftPending == card.id { draftPending = nil }
                panel = .series
            }
        }.frame(minHeight: KardsMetrics.touch)
        Button("Brouillon existant : confirmer \(card.name)") {
            panel = nil
            confirmation = Confirmation(title: "Brouillon vérifié sur Vinted ?", details: "\(card.name) · \(card.resolvedSKU)",
                                        button: "Marquer en ligne dans KARDS") {
                guard queue.unconfirmed.contains(card.id), VintedPublicationQueue.eligible(card, in: scope),
                      queue.markOnline(card, link: nil, scope: scope, context: modelContext) else {
                    message = "Vérifie le stock avant de réessayer."
                    return
                }
                if draftPending == card.id { draftPending = nil }
                if inSeries && selection?.id == card.id { next() }
                else { panel = .series }
            }
        }.frame(minHeight: KardsMetrics.touch)
    }

    func startBatch(_ steps: [VintedDraftStep], workspace: WorkspaceScope) {
        guard batchTask == nil, !busy, !steps.isEmpty, autoDraft, scope == workspace else { return }
        busy = true
        pauseRequested = false
        browser.webView.allowsBackForwardNavigationGestures = false
        batchTask = Task { @MainActor in
            defer {
                browser.webView.allowsBackForwardNavigationGestures = true
                busy = false
                batchTask = nil
                if Task.isCancelled { browser.restoreControls() }
            }
            var count = 0
            for step in steps {
                guard !Task.isCancelled, !pauseRequested else { break }
                guard autoDraft, scope == workspace, pending.contains(step.id),
                      let current = allItems.first(where: { $0.id == step.id }),
                      step.issue == nil, draftStep(current) == step else {
                    message = "Série en pause : fiche modifiée. Vérifie la file."
                    return
                }
                queue.start([current], scope: scope)
                selection = current
                inSeries = true
                draftPending = nil
                message = nil
                batchProgress = "Brouillon \(count + 1) sur \(steps.count)"
                browser.update(context)
                do {
                    guard let revision = try await browser.newDraftForm(), scope == workspace,
                          selection?.id == step.id, draftStep(current) == step, canSaveDraft else {
                        message = "Série en pause. Vérifie la connexion, la fiche et le formulaire vierge."
                        return
                    }
                    let result = try await fill("all", item: current, revision: revision, step: step)
                    guard current.isListedOnVinted, !queue.unconfirmed.contains(step.id),
                          !pending.contains(step.id) else {
                        message = "Série en pause. \(result)"
                        return
                    }
                    count += 1
                } catch {
                    message = "Série interrompue après \(count) brouillon(s). Vérifie Vinted avant de reprendre."
                    return
                }
            }
            inSeries = false
            message = "\(count) brouillon(s) privé(s) confirmé(s). \(pending.count) fiche(s) restante(s) dans « Série »."
        }
    }
}

struct VintedDraftEditor: View {
    @Environment(\.dismiss) private var dismiss
    let step: VintedDraftStep
    let apply: (VintedWebDraft?) -> Void
    @State private var title: String
    @State private var details: String
    @State private var price: String

    init(step: VintedDraftStep, apply: @escaping (VintedWebDraft?) -> Void) {
        self.step = step
        self.apply = apply
        _title = State(initialValue: step.draft.title)
        _details = State(initialValue: step.draft.description)
        _price = State(initialValue: step.draft.price > 0 ? String(format: "%.2f", step.draft.price).replacingOccurrences(of: ".", with: ",") : "")
    }

    var body: some View {
        Form {
            Section("Titre") { TextField("Titre Vinted", text: $title, axis: .vertical) }
            Section("Prix en euros") { TextField("Prix", text: $price).keyboardType(.decimalPad) }
            Section("Description") { TextField("Description", text: $details, axis: .vertical).lineLimit(4...12) }
            Section {
                KardsButton("Appliquer à ce brouillon") {
                    guard let amount = VintedDraftStep.amount(price) else { return }
                    apply(VintedWebDraft(title: title, description: details, price: amount))
                    dismiss()
                }.disabled(VintedDraftStep.amount(price) == nil || title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                           details.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                Button("Revenir à la fiche d’origine") { apply(nil); dismiss() }.frame(minHeight: KardsMetrics.touch)
            } footer: { Text("Modifie uniquement cette annonce, pas le prix du stock.") }
        }
        .navigationTitle(step.name)
        .navigationBarTitleDisplayMode(.inline)
    }
}
