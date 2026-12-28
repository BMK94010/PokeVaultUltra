import SwiftUI
import SwiftData
import WebKit

extension VintedBridgeView {
    func handle(_ action: String) {
        guard !busy else { return }
        switch action {
        case "series": panel = .series
        case "orders": browser.open("https://www.vinted.fr/my_orders")
        case "inbox": browser.open("https://www.vinted.fr/inbox")
        case "searchItem": if let selection { search(selection) }
        case "copyLink":
            guard let url = VintedWebPage.canonicalListing(browser.url) else { return }
            UIPasteboard.general.url = url
            message = "Lien de l’annonce copié."
        case "offer":
            guard let selection, scope.holds(selection) else { handle("pick"); return }
            run { revision in
                offerText = try await browser.perform("offer", revision: revision) as? String ?? ""
                offerRound = 1
                replyRevision = revision
                panel = .offer
                return nil
            }
        case "pick":
            query = ""
            unlistedWithPhotos = true
            panel = .stock
        case "new": browser.open(KardsResalePlatform.vinted.newListingURL)
        case "resume": next()
        case "skip":
            guard inSeries, let current = selection, pending.first == current.id, pending.count > 1 else { return }
            let revision = browser.revision
            confirmation = Confirmation(
                title: "Passer à la suivante ?",
                details: "\(current.name) reviendra en fin de série. Les modifications non enregistrées sur Vinted seront perdues.",
                button: "Passer"
            ) {
                guard browser.valid(revision), selection?.id == current.id else { return }
                queue.postpone(current.id, scope: scope)
                next()
            }
        case "options": panel = .settings
        case "reply":
            replyRevision = browser.revision
            reply = ""
            panel = .replies
        case "link":
            guard let selection else { handle("pick"); return }
            guard let link = VintedWebPage.canonicalListing(browser.url) else { return }
            askToFinish(selection, link: link)
        case "metrics", "sales", "compare":
            run { revision in
                guard let text = try await browser.perform(action, revision: revision) as? String else {
                    return "Contenu non reconnu. Réessaie après le chargement."
                }
                if action == "metrics" { return try captureStats(Data(text.utf8)) }
                rows = try JSONDecoder().decode([VintedWebRow].self, from: Data(text.utf8))
                comparisonRevision = revision
                compared = []
                panel = action == "sales" ? .sales : .compare
                return nil
            }
        default:
            guard let selection, scope.holds(selection) else { handle("pick"); return }
            guard page == .create || page == .edit else { return }
            run { revision in try await fill(action, item: selection, revision: revision) }
        }
    }

    func run(_ work: @escaping @MainActor (String) async throws -> String?) {
        let revision = browser.revision
        guard !busy, browser.valid(revision) else { return }
        busy = true
        message = nil
        Task { @MainActor in
            defer { busy = false }
            do {
                let result = try await work(revision)
                if browser.valid(revision) { message = result }
            } catch is CancellationError {
                return
            } catch {
                if browser.valid(revision) { message = "Action interrompue. Vérifie la page et réessaie." }
            }
        }
    }

    func draft(for current: StockItem) -> VintedWebDraft {
        if let correction = corrections[current.id] { return correction }
        if current.id == item?.id, let editedDraft { return editedDraft }
        let base = current.effectiveVintedPriceEUR
        let price = markup ? VintedScriptProvider.psychologicalPrice(from: base, addNegotiationBuffer: true) : base
        let templates = KardsSuiteStore.shared.state.customTemplates
        if useShortText && current.itemType == .singleCard {
            return VintedWebDraft(title: VintedScriptProvider.listingTitle(for: current),
                                  description: VintedScriptProvider.listingDescription(for: current, style: .concise), price: price)
        }
        if let template = templates.first(where: { $0.platform == .vinted && CrosslistEngine.matchesRule($0.matchRule, item: current) }) {
            let text = CrosslistEngine.renderTemplate(template, item: current, priceEUR: price)
            return VintedWebDraft(title: text.title, description: text.body, price: price)
        }
        let text = VintedListingTemplates.render(item: current, priceEUR: price)
        return VintedWebDraft(title: text.title, description: text.description, price: price)
    }

    func fill(_ action: String, item: StockItem, revision: String, step: VintedDraftStep? = nil) async throws -> String {
        guard selection?.id == item.id, scope.holds(item) else { return "Fiche indisponible." }
        if action == "all", page == .create, queue.unconfirmed.contains(item.id) {
            return "Brouillon en attente. Vérifie sur Vinted, puis ouvre « Ma série »."
        }
        let draft = draft(for: item)
        var status = ""
        if action != "photos" {
            let data = formDefaults.merging([
                "title": draft.title, "description": draft.description,
                "price": draft.price > 0 ? String(format: "%.2f", draft.price).replacingOccurrences(of: ".", with: ",") : "",
                "series": step == nil ? "0" : "1"
            ]) { _, value in value }
            guard let result = try await browser.perform(action, data: data, revision: revision) as? String else {
                return "Formulaire non reconnu. Ouvre une annonce ou utilise la copie manuelle."
            }
            status = result
            guard action == "all", page == .create else { return status }
            guard try await browser.perform("photoCheck", data: data, revision: revision) as? Bool == true else {
                return status + " Vérifie le titre et les photos avant de les ajouter."
            }
        }
        let names = Array(photos.prefix(10))
        guard !names.isEmpty else { return status + " Aucune photo liée." }
        let json = try await ImageCacheManager.shared.vintedFiles(names)
        guard let json else { return status + " Photo manquante ou illisible. Vérifie la fiche." }
        guard selection?.id == item.id, names == Array(photos.prefix(10)), step == nil || step == draftStep(item) else {
            return "Fiche ou photos modifiées. Vérifie avant de reprendre."
        }
        let result = try await browser.sendPhotos(json, revision: revision)
        switch VintedPhotoInjection.outcome(from: result, expected: names.count) {
        case .ready(let count):
            status += " Photos transmises : \(count)/\(photos.count)."
            if action == "all", canSaveDraft, count == photos.count {
                return try await saveDraft(item, draft: draft, revision: revision, status: status, step: step)
            }
            return status + " Vérifie l’aperçu."
        case .partial(let count): return status + " Photos détectées : \(count)/\(photos.count). Vérifie l’aperçu."
        case .noInput: return status + " Vérifie les photos : champ indisponible ou déjà utilisé."
        case .failed: return status + " Ajoute les photos manuellement."
        }
    }

    private func saveDraft(_ current: StockItem, draft: VintedWebDraft, revision: String, status: String,
                           step: VintedDraftStep? = nil) async throws -> String {
        guard browser.valid(revision), page == .create, selection?.id == current.id,
              canSaveDraft, draft.price.isFinite, draft.price > 0, step == nil || step == draftStep(current) else { return status }
        draftPending = current.id
        queue.flagUnconfirmed(current.id, true)
        message = "Enregistrement du brouillon sur Vinted…"
        let payload = formDefaults.merging([
            "title": draft.title, "description": draft.description, "price": String(format: "%.2f", draft.price),
            "photos": String(photos.count), "series": step == nil ? "0" : "1"
        ]) { _, value in value }
        let result = try await browser.perform("draft", data: payload, revision: revision) as? String
        guard result == "saved" else {
            if ["incomplete", "unavailable", "notReady"].contains(result ?? "") {
                queue.flagUnconfirmed(current.id, false)
                draftPending = nil
            }
            switch result {
            case "unavailable": return status + " Action brouillon indisponible. Vérifie sur Vinted."
            case "incomplete": return status + " Vérifie les champs et le profil avant d’enregistrer le brouillon."
            case "notReady": return "Photos ou formulaire en attente. Vérifie le brouillon sur Vinted."
            default: return "Brouillon non confirmé par Vinted. Vérifie avant de continuer."
            }
        }
        guard !Task.isCancelled, canSaveDraft, selection?.id == current.id, finish(current, link: nil) else {
            queue.flagUnconfirmed(current.id, true)
            return "Brouillon enregistré sur Vinted, mais fiche non mise à jour dans KARDS."
        }
        return "Brouillon privé sur Vinted · En ligne dans KARDS."
    }

    func trackManualDraft(_ attempt: VintedDraftMonitor.Attempt, title: String) {
        guard !busy, let card = selection, card.id == attempt.itemID,
              VintedPublicationQueue.canRecover(card, in: scope) else { return }
        let expected = draft(for: card).title.trimmingCharacters(in: .whitespacesAndNewlines)
        let workspace = scope
        draftPending = card.id
        queue.flagUnconfirmed(card.id, true)
        guard !expected.isEmpty, title == expected, (card.vintedListingURL ?? "").isEmpty else {
            message = "Titre ou lien différent. Vérifie le brouillon avant de confirmer cette fiche."
            return
        }
        busy = true
        message = "Vérification du brouillon sur Vinted…"
        Task { @MainActor in
            defer { busy = false }
            let saved = await browser.drafts.confirmed(attempt, browser: browser)
            guard selection?.id == attempt.itemID, scope == workspace,
                  let current = allItems.first(where: { $0.id == attempt.itemID }),
                  queue.unconfirmed.contains(attempt.itemID), VintedPublicationQueue.canRecover(current, in: scope),
                  (current.vintedListingURL ?? "").isEmpty else { return }
            guard saved else {
                message = "Brouillon non confirmé. Vérifie sur Vinted, puis touche « Vérifier »."
                return
            }
            if !finish(current, link: nil) { message = "Brouillon enregistré. Vérifie la fiche dans KARDS." }
        }
    }

    func insertReply() {
        let text = reply
        panel = nil
        guard browser.valid(replyRevision), page == .messages else {
            message = "Conversation modifiée. Rouvre les réponses."
            return
        }
        run { revision in
            if try await browser.perform("reply", data: ["text": text], revision: revision) as? Bool == true {
                return "Réponse insérée. Relis-la avant de l’envoyer."
            }
            UIPasteboard.general.string = text
            return "Réponse copiée. Colle-la dans ton message."
        }
    }

    func askToFinish(_ current: StockItem, link: URL?, draft: Bool = false) {
        let revision = browser.revision
        let nextLabel = inSeries && pending.count > 1 ? " et continuer" : ""
        confirmation = Confirmation(
            title: draft ? "Brouillon enregistré sur Vinted ?" : (link == nil ? "Déjà publiée sur Vinted ?" : "C’est bien ton annonce ?"),
            details: "\(current.name) · \(current.resolvedSKU)\n\(link?.absoluteString ?? "La fiche passera en ligne dans KARDS uniquement.")",
            button: "Confirmer\(nextLabel)"
        ) {
            guard browser.valid(revision), selection?.id == current.id, scope.holds(current),
                  current.vintedStatus != .sold else { message = "Fiche ou page modifiée. Vérifie à nouveau."; return }
            if let link, VintedWebPage.alreadyLinked(link, excluding: current.id, items: allItems) {
                message = "Annonce déjà liée à une autre fiche."
                return
            }
            if !finish(current, link: link) { message = "Impossible de mettre la fiche à jour." }
        }
    }

    private func finish(_ current: StockItem, link: URL?) -> Bool {
        let wasOnline = current.isListedOnVinted
        guard queue.markOnline(current, link: link, scope: scope, context: modelContext) else { return false }
        draftPending = nil
        if !wasOnline { KardsSuiteStore.shared.recordDailyAction() }
        if batchTask != nil { return true }
        if inSeries { next() }
        else { message = "\(current.name) en ligne dans KARDS." }
        return true
    }

    private func captureStats(_ data: Data) throws -> String {
        struct Stats: Decodable { let views: Int?; let favorites: Int? }
        guard let selection, let link = selection.vintedListingURL, let url = VintedWebPage.canonicalListing(browser.url),
              VintedWebPage.canonicalListing(URL(string: link)) == url else { return "Lie d’abord cette annonce à ta fiche." }
        let stats = try JSONDecoder().decode(Stats.self, from: data)
        guard stats.views != nil || stats.favorites != nil else { return "Aucun compteur visible." }
        if let views = stats.views { selection.vintedViewsCount = views }
        if let favorites = stats.favorites { selection.vintedFavoritesCount = favorites }
        selection.updatedAt = Date()
        return KardsPersistence.save(modelContext) ? "Compteurs visibles enregistrés." : "Sauvegarde impossible."
    }

    func synchronize() {
        _ = KardsBridgeProtocol.syncOutgoing(items: allItems, workspace: scope, urssafRatePercent: container.effectiveTaxRatePercent)
        browser.updateMarket(KardsBridgeProtocol.outgoingJSONString())
    }

    func fillMarket(_ current: StockItem) {
        let text = CrosslistEngine.buildDraft(for: current, platform: .cardmarket, templates: KardsSuiteStore.shared.state.customTemplates)
        run { _ in
            let draft = VintedWebDraft(title: text.title, description: text.body, price: text.suggestedPriceEUR)
            if try await browser.fillMarket(draft) { return "Commentaire et prix transmis." }
            UIPasteboard.general.string = text.body
            return "Commentaire copié. Vérifie le prix."
        }
    }

    func marketEvent(_ event: [String: Any]) {
        guard let id = event["stockItemId"] as? String, let current = allItems.first(where: { $0.id.uuidString == id }),
              event["kind"] as? String == "capturedListingURL" else { return }
        askToLinkMarket(current)
    }

    func askToLinkMarket(_ current: StockItem) {
        guard let url = browser.url, platform == .cardmarket else { return }
        confirmation = Confirmation(title: "Lier \(current.name) à Cardmarket ?", details: url.path, button: "Lier") {
            guard browser.webView.url == url else { return }
            let event = KardsBridgeIncomingEvent(kind: .capturedListingURL, platform: "cardmarket",
                                                 stockItemId: current.id, url: url.absoluteString)
            message = KardsBridgeProtocol.applyIncomingEvent(event, items: allItems, context: modelContext)
        }
    }
}

private extension ImageCacheManager {
    func vintedFiles(_ names: [String]) async throws -> String? {
        let files = shareablePhotos(names)
        guard files.count == names.count else { return nil }
        var encoded = [[String: String]]()
        for (i, file) in files.enumerated() {
            try Task.checkCancellation()
            guard let image = await loadLocalImage(filename: file.lastPathComponent),
                  let data = image.kardsUpright(maxDimension: Self.photoMaxDimension).jpegData(compressionQuality: Self.photoJPEGQuality)
            else { return nil }
            encoded.append(["name": "kards_\(i + 1).jpg", "b64": data.base64EncodedString()])
        }
        return String(decoding: try JSONEncoder().encode(encoded), as: UTF8.self)
    }
}
