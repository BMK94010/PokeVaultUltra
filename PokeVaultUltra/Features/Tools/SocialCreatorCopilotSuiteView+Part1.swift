import SwiftUI
import PhotosUI
import UIKit

extension SocialCopilotToolDetailView {
    // 1. Hooks Visuels 3s (ASMR / Sans Voix)
    var hooks3sContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            cardBox {
                TextField("Produit ouvert", text: $productTitle).textFieldStyle(.roundedBorder)
                HStack {
                    TextField("Prix (€)", text: $paidPriceText).textFieldStyle(.roundedBorder)
                    TextField("Résultat / Hit", text: $hitResultText).textFieldStyle(.roundedBorder)
                }
            }
            let hooks = [
                ("Rentabilité", "\(productTitle) à \(paidPriceText) € : RENTABLE ?"),
                ("Suspense", "ATTENDS LA DERNIÈRE CARTE… 👀"),
                ("Gros Hit", "\(hitResultText) DANS 1 SEUL BOOSTER ?!"),
                ("ASMR", "OUVERTURE ASMR · \(productTitle.uppercased())"),
                ("Défi", "1 BOOSTER / JOUR JUSQU'À +100 €"),
                ("Débat", "TU OUVRES OU TU GARDES SCELLÉ ?")
            ]
            ForEach(hooks, id: \.1) { cat, text in
                copyableRow(badge: cat, text: text)
            }
        }
    }

    // 2. Conducteur 45s ASMR (Sans Voix)
    var script45sContent: some View {
        VStack(alignment: .leading, spacing: 10) {
            let steps: [(String, String, String)] = [
                ("0:00 – 0:02", "HOOK VISUEL", "Déchirure nette du booster face caméra + texte « \(productTitle) à \(paidPriceText) € : RENTABLE ? » (aucun blanc)."),
                ("0:02 – 0:18", "COMMUNES RAPIDES", "1,2 s par carte, geste fluide ASMR, jauge à droite qui monte doucement avec le son « gling »."),
                ("0:18 – 0:30", "REVERSE / HOLO", "Ralentir légèrement le mouvement, laisser la brillance holo capter la lumière LED 5500K."),
                ("0:30 – 0:40", "DERNIÈRE CARTE", "Pause 1 s bord de carte caché → révélation progressive → son Maxi Hit + flash si > 50 €."),
                ("0:40 – 0:45", "BILAN + LOOP", "Zoom 2 s sur le bilan final en haut à droite + texte « Dis en com : Rentable ? · pokepoka.com ».")
            ]
            ForEach(steps, id: \.0) { tc, title, desc in
                cardBox {
                    HStack {
                        Text(tc).font(.footnote.monospacedDigit().bold()).foregroundStyle(KardsTokens.accent())
                        Text(title).font(.footnote.weight(.black))
                    }
                    Text(desc).font(.footnote).foregroundStyle(.secondary)
                }
            }
        }
    }

    // 3. Double SEO TikTok + YouTube Shorts
    var seoDualContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            cardBox {
                TextField("Set / Booster", text: $productTitle).textFieldStyle(.roundedBorder)
                HStack {
                    TextField("Prix €", text: $paidPriceText).textFieldStyle(.roundedBorder)
                    TextField("Carte phare", text: $hitResultText).textFieldStyle(.roundedBorder)
                }
            }
            let tiktokCaption = "Ouverture ASMR \(productTitle) à \(paidPriceText) € — \(hitResultText) ! Rentable ou pas ?\n#pokemon #ouverturebooster #pokepoka #pokemonfr #asmrpokemon"
            let ytTitle = "\(productTitle) à \(paidPriceText) € : \(hitResultText) ? #Shorts"
            let ytDesc = "Ouverture ASMR sans voix d'un \(productTitle) (\(paidPriceText) €) avec cotes et jauge de rentabilité en direct !\nCartes FR/JP & scellés : https://pokepoka.com (livraison Shop2Shop, relais offert dès 100 €).\n#Shorts #Pokemon #OuvertureBooster #PokePoka"

            copyableRow(badge: "TIKTOK LÉGENDE (5 TAGS MAX)", text: tiktokCaption)
            copyableRow(badge: "YOUTUBE SHORTS TITRE", text: ytTitle)
            copyableRow(badge: "YOUTUBE SHORTS DESCRIPTION", text: ytDesc)
        }
    }

    // 4. Planning 30 Jours (Auto-remplir le programmateur !)
    var plan30DaysContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            cardBox {
                Text("Génère automatiquement 7 publications programmées (1 TikTok + 1 YouTube Short / jour à 17h45 ou 20h30) dans ton onglet Planning avec rappels iOS !")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Button {
                    let concepts = [
                        ("Jour 1 · Ouverture 1 Booster ASMR (Rentable ?)", 17, 45),
                        ("Jour 2 · Booster FR vs Japonais au même prix", 20, 30),
                        ("Jour 3 · Préparation commande client pokepoka.com", 17, 45),
                        ("Jour 4 · Ouverture 1 Booster ASMR (Défi +50 €)", 20, 30),
                        ("Jour 5 · 3 signes pour repérer une fausse carte", 12, 15),
                        ("Jour 6 · Ouverture 1 Booster ASMR (Dernière carte)", 17, 45),
                        ("Jour 7 · Bilan semaine & Top 3 Hits sur pokepoka.com", 20, 30)
                    ]
                    let cal = Calendar.current
                    for (idx, item) in concepts.enumerated() {
                        let baseDay = cal.date(byAdding: .day, value: idx + 1, to: Date()) ?? Date()
                        var comps = cal.dateComponents([.year, .month, .day], from: baseDay)
                        comps.hour = item.1
                        comps.minute = item.2
                        let dt = cal.date(from: comps) ?? baseDay
                        cloudStore.schedulePost(ScheduledSocialPost(
                            videoId: nil,
                            title: item.0,
                            caption: "Ouverture ASMR sans voix · Cotes & jauge en direct · pokepoka.com",
                            hashtags: "#pokemon #ouverturebooster #pokepoka #shorts",
                            platforms: [.tiktok, .youtubeShorts],
                            scheduledAt: dt
                        ))
                    }
                    Haptics.notification(.success)
                    showToast("7 jours TikTok + Shorts ajoutés au Planning !")
                } label: {
                    Label("Programmer les 7 prochains jours en 1 tap", systemImage: "calendar.badge.plus")
                        .font(.subheadline.bold())
                        .foregroundStyle(KardsTokens.onAccent)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(KardsTokens.accent(), in: RoundedRectangle(cornerRadius: KardsMetrics.rS))
                }
            }
        }
    }

    // 5. Conducteur Live 2h OBS
    var live2hContent: some View {
        VStack(alignment: .leading, spacing: 10) {
            let blocks = [
                ("00:00 – 00:05 · F1 Démarrage", "Compte à rebours 5 min + QR pokepoka.com. Prépare les boosters sur le tapis et teste le son « gling »."),
                ("00:05 – 00:35 · F2 Bloc 1", "Ouvertures rapides 10 boosters · Objectif likes pour débloquer un booster bonus."),
                ("00:35 – 00:45 · F3 Zoom Gros Hit", "Mise en sleeve + toploader en gros plan sur les hits > 20 € · Rappel relais offert dès 100 € sur pokepoka.com."),
                ("00:45 – 00:50 · F4 Pause / BRB", "Pause 5 min avec QR Code boutique actif à l'écran."),
                ("00:50 – 01:50 · F2 Bloc 2 + Défis", "Ouvertures FR / JP, défis abonnés et suivi en direct de la jauge de rentabilité."),
                ("01:50 – 02:00 · F5 Fin du Live", "Récap total des hits (Top 3) + annonce du prochain live + lien pokepoka.com.")
            ]
            ForEach(blocks, id: \.0) { title, body in
                cardBox {
                    Text(title).font(.footnote.weight(.black)).foregroundStyle(KardsTokens.accent())
                    Text(body).font(.footnote).foregroundStyle(.secondary)
                }
            }
        }
    }

    // 6. Audit Vidéo Floppée (< 1 000 vues)
    var flopAuditContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            cardBox {
                HStack {
                    VStack(alignment: .leading) {
                        Text("Vues").font(.caption).foregroundStyle(.secondary)
                        TextField("420", text: $auditViewsText).textFieldStyle(.roundedBorder).keyboardType(.numberPad)
                    }
                    VStack(alignment: .leading) {
                        Text("Durée (s)").font(.caption).foregroundStyle(.secondary)
                        TextField("45", text: $auditDurationSec).textFieldStyle(.roundedBorder).keyboardType(.numberPad)
                    }
                }
                HStack {
                    VStack(alignment: .leading) {
                        Text("Visionnage moy (s)").font(.caption).foregroundStyle(.secondary)
                        TextField("12", text: $auditAvgWatchSec).textFieldStyle(.roundedBorder).keyboardType(.numberPad)
                    }
                    VStack(alignment: .leading) {
                        Text("Rétention à 3s (%)").font(.caption).foregroundStyle(.secondary)
                        TextField("52", text: $auditRet3sPct).textFieldStyle(.roundedBorder).keyboardType(.numberPad)
                    }
                }
            }
            let dur = max(1.0, Double(auditDurationSec) ?? 45)
            let avg = Double(auditAvgWatchSec) ?? 12
            let ret3 = Double(auditRet3sPct) ?? 52
            let pctComp = (avg / dur) * 100.0
            let diag: String = {
                if ret3 < 65 {
                    return "Goulot n°1 : HOOK 3 SECONDES TROP LENT (\(Int(ret3)) % < 65 %).\n→ Coupe tout silence au début, démarre sur le bruit net de déchirure du booster + gros texte jaune frame 1."
                } else if pctComp < 60 {
                    return "Goulot n°1 : RYTHME DU MILIEU TROP LENT (\(Int(pctComp)) % de complétion).\n→ Passe les communes à 1 s max, garde la jauge de rentabilité visible et ajoute une coupe sèche avant la dernière carte."
                } else {
                    return "Bonne rétention (\(Int(ret3)) % à 3s · \(Int(pctComp)) % complétion) !\n→ Ajoute une question clivante en texte final (« Tu ouvres ou tu gardes scellé ? ») pour déclencher les commentaires et passer le palier 10k."
                }
            }()
            cardBox {
                Label("Diagnostic Automatique", systemImage: "stethoscope")
                    .font(.subheadline.bold())
                    .foregroundStyle(KardsTokens.accent())
                Text(diag).font(.footnote)
            }
        }
    }

    // 7. Live → 12 Clips (Marqueurs de Timecodes + Export MP4 Réel)
    var liveClipsContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            cardBox {
                Text("Importe ton replay de live OBS/TikTok puis découpe chaque marqueur en vrai fichier MP4 (-15 s / +25 s) envoyé dans ta bibliothèque :")
                    .font(.footnote).foregroundStyle(.secondary)
                PhotosPicker(selection: $pickedReplayItem, matching: .videos) {
                    Label(replayVideoURL == nil ? "Choisir le Replay Live (MP4)" : "Replay Live chargé ✓ (Changer)", systemImage: "film.fill")
                        .font(.footnote.bold())
                        .foregroundStyle(KardsTokens.onAccent)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                        .background(replayVideoURL == nil ? KardsTokens.info : KardsTokens.gain, in: RoundedRectangle(cornerRadius: KardsMetrics.rS))
                }
                HStack {
                    TextField("00:14:20", text: $clipTime).textFieldStyle(.roundedBorder).frame(width: 96)
                    TextField("Moment fort", text: $clipTitle).textFieldStyle(.roundedBorder)
                }
                TextField("Hook texte frame 1", text: $clipHook).textFieldStyle(.roundedBorder)
                Button("Ajouter le marqueur de clip") {
                    suiteStore.addLiveClip(timestamp: clipTime, title: clipTitle, hook: clipHook)
                    Haptics.notification(.success)
                    showToast("Marqueur clip ajouté !")
                }
                .font(.footnote.bold())
                .frame(maxWidth: .infinity)
                .padding(.vertical, 9)
                .background(KardsTokens.accent(), in: RoundedRectangle(cornerRadius: KardsMetrics.rS))
                .foregroundStyle(KardsTokens.onAccent)
            }
            ForEach(suiteStore.liveClips) { clip in
                cardBox {
                    HStack {
                        Button {
                            suiteStore.toggleClipDone(clip)
                            Haptics.selection()
                        } label: {
                            Image(systemName: clip.isClipped ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(clip.isClipped ? KardsTokens.gain : .secondary)
                        }
                        .accessibilityLabel(clip.isClipped ? "Marquer non découpé" : "Marquer découpé")
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(clip.timestampText) · \(clip.title)")
                                .font(.footnote.bold())
                                .strikethrough(clip.isClipped)
                            Text("Hook : \(clip.hookOverlay)").font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        if let replayURL = replayVideoURL {
                            Button {
                                guard !isExportingClip, let sec = LiveClipMP4Exporter.parseTimecodeSeconds(clip.timestampText) else { return }
                                isExportingClip = true
                                Task {
                                    do {
                                        _ = try await LiveClipMP4Exporter.exportClip(from: replayURL, timecodeSeconds: sec, title: clip.title)
                                        await MainActor.run {
                                            if !clip.isClipped { suiteStore.toggleClipDone(clip) }
                                            isExportingClip = false
                                            Haptics.success()
                                            showToast("Clip MP4 exporté dans Cloud Vidéos !")
                                        }
                                    } catch {
                                        await MainActor.run {
                                            isExportingClip = false
                                            showToast("Erreur clip : \(error.localizedDescription)")
                                        }
                                    }
                                }
                            } label: {
                                Text(isExportingClip ? "…" : "Clip MP4")
                                    .font(.caption.bold())
                                    .foregroundStyle(KardsTokens.onAccent)
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 6)
                                    .background(KardsTokens.accent(), in: Capsule())
                            }
                            .disabled(isExportingClip)
                        }
                        Spacer()
                    }
                }
            }
        }
    }

    // 8. CTA & Réponses Commentaires PokéPoka
    var ctaRepliesContent: some View {
        VStack(alignment: .leading, spacing: 10) {
            let replies: [(String, String)] = [
                ("Où tu achètes tes boosters ?", "Directement sur ma boutique pokepoka.com (FR, JP et scellés, livraison Shop2Shop et relais offert dès 100 €) ! Tu ouvres quelle série en ce moment ?"),
                ("Tu vends cette carte ?", "Oui, tous les hits tirés arrivent en stock sur pokepoka.com le soir même — tu la cherches en FR ou en JP ?"),
                ("C'est quoi ton appli de cotes ?", "C'est mon appli perso KARDS : elle scanne les cartes et calcule la rentabilité du booster en direct !"),
                ("Pas rentable ce booster…", "C'est le jeu de l'ouverture ! On affiche toujours le vrai bilan sans triche — tu veux voir quelle série au prochain épisode ?"),
                ("Bio TikTok / Shorts optimisée", "Ouvertures Boosters Pokémon ASMR · Cotes & Rentabilité en direct · Boutique FR/JP : pokepoka.com")
            ]
            ForEach(replies, id: \.0) { q, a in
                copyableRow(badge: q, text: a)
            }
        }
    }

    // 9. Séries Numérotées (Jour 1, Jour 2…)
    var seriesTrackerContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(suiteStore.series) { item in
                cardBox {
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(item.name).font(.subheadline.bold())
                            Text(item.rule).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("+1 Ép.") {
                            suiteStore.incrementEpisode(item)
                            Haptics.notification(.success)
                            showToast("Épisode \(item.currentEpisode + 1) prêt !")
                        }
                        .font(.footnote.bold())
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(KardsTokens.accent(), in: Capsule())
                        .foregroundStyle(KardsTokens.onAccent)
                    }
                    ProgressView(value: min(1.0, Double(item.currentEpisode) / Double(max(1, item.targetEpisodes))))
                        .tint(KardsTokens.gain)
                    Text("Épisode \(item.currentEpisode) / \(item.targetEpisodes)")
                        .font(.caption.bold())
                        .foregroundStyle(KardsTokens.gain)
                }
            }
            cardBox {
                Text("Créer une nouvelle série").font(.footnote.bold())
                TextField("Nom (ex: 1 Display JP en 30 Shorts)", text: $newSeriesName).textFieldStyle(.roundedBorder)
                TextField("Règle du jeu en 1 phrase", text: $newSeriesRule).textFieldStyle(.roundedBorder)
                Button("Ajouter la série") {
                    guard !newSeriesName.trimmingCharacters(in: .whitespaces).isEmpty else { return }
                    suiteStore.addSeries(name: newSeriesName, rule: newSeriesRule, target: 30)
                    newSeriesName = ""
                    newSeriesRule = ""
                    Haptics.notification(.success)
                }
                .font(.footnote.bold())
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .background(Color.secondary.opacity(0.18), in: RoundedRectangle(cornerRadius: KardsMetrics.rS))
            }
        }
    }
}
