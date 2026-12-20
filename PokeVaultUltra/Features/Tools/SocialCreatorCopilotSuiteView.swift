import SwiftUI
import PhotosUI
import UIKit

// MARK: - 10 Outils Créateur Réseaux Sociaux (TikTok & YouTube Shorts · Mode ASMR / Sans Voix · PokéPoka)

struct RecurringSocialSeries: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var name: String
    var rule: String
    var currentEpisode: Int
    var targetEpisodes: Int
}

struct LiveClipMarker: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var timestampText: String
    var title: String
    var hookOverlay: String
    var isClipped: Bool = false
}

struct WeeklySocialReportEntry: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var date: Date = Date()
    var tiktokPosts: Int
    var tiktokViews: Int
    var shortsPosts: Int
    var shortsViews: Int
    var newFollowers: Int
    var shopVisits: Int
}

@MainActor
final class SocialCopilotSuiteStore: ObservableObject {
    static let shared = SocialCopilotSuiteStore()

    @Published var series: [RecurringSocialSeries] = []
    @Published var liveClips: [LiveClipMarker] = []
    @Published var weeklyReports: [WeeklySocialReportEntry] = []

    private let seriesKey = "pv.social.series.v1"
    private let clipsKey = "pv.social.liveClips.v1"
    private let reportsKey = "pv.social.weeklyReports.v1"

    private init() {
        load()
    }

    func load() {
        if let d = UserDefaults.standard.data(forKey: seriesKey),
           let v = try? JSONDecoder().decode([RecurringSocialSeries].self, from: d), !v.isEmpty {
            series = v
        } else {
            series = [
                RecurringSocialSeries(name: "1 Booster / Jour jusqu'à +100 €", rule: "1 booster ouvert en ASMR sans voix, cotes à droite + jauge rentabilité", currentEpisode: 1, targetEpisodes: 30),
                RecurringSocialSeries(name: "FR vs Coréen au même prix", rule: "Duel de rentabilité entre 1 booster FR et des boosters KR pokepoka.com", currentEpisode: 1, targetEpisodes: 15),
                RecurringSocialSeries(name: "Trouvaille Brocante → Cote réelle", rule: "Estimation instantanée en vidéo courte de mes achats terrain", currentEpisode: 1, targetEpisodes: 20)
            ]
        }
        if let d = UserDefaults.standard.data(forKey: clipsKey),
           let v = try? JSONDecoder().decode([LiveClipMarker].self, from: d) {
            liveClips = v
        }
        if let d = UserDefaults.standard.data(forKey: reportsKey),
           let v = try? JSONDecoder().decode([WeeklySocialReportEntry].self, from: d) {
            weeklyReports = v
        }
    }

    func save() {
        if let d = try? JSONEncoder().encode(series) { UserDefaults.standard.set(d, forKey: seriesKey) }
        if let d = try? JSONEncoder().encode(liveClips) { UserDefaults.standard.set(d, forKey: clipsKey) }
        if let d = try? JSONEncoder().encode(weeklyReports) { UserDefaults.standard.set(d, forKey: reportsKey) }
    }

    func incrementEpisode(_ item: RecurringSocialSeries) {
        guard let idx = series.firstIndex(where: { $0.id == item.id }) else { return }
        series[idx].currentEpisode += 1
        save()
    }

    func addSeries(name: String, rule: String, target: Int) {
        series.insert(RecurringSocialSeries(name: name, rule: rule, currentEpisode: 1, targetEpisodes: max(5, target)), at: 0)
        save()
    }

    func addLiveClip(timestamp: String, title: String, hook: String) {
        liveClips.insert(LiveClipMarker(timestampText: timestamp, title: title, hookOverlay: hook), at: 0)
        save()
    }

    func toggleClipDone(_ clip: LiveClipMarker) {
        guard let idx = liveClips.firstIndex(where: { $0.id == clip.id }) else { return }
        liveClips[idx].isClipped.toggle()
        save()
    }

    func addWeeklyReport(_ entry: WeeklySocialReportEntry) {
        weeklyReports.insert(entry, at: 0)
        save()
    }
}

// MARK: - Complete 10-Tool Creator Copilot Suite Sheet (TikTok + YouTube Shorts · ASMR Sans Voix)

enum SocialCopilotTool: String, CaseIterable, Identifiable {
    case hooks3s = "1. Hooks Visuels 3s"
    case script45s = "2. Conducteur 45s ASMR"
    case seoDual = "3. Double SEO TikTok & Shorts"
    case plan30Days = "4. Planning 30 Jours"
    case live2h = "5. Conducteur Live 2h"
    case flopAudit = "6. Audit Vidéo Floppée"
    case liveClips = "7. Live → 12 Clips"
    case ctaReplies = "8. CTA & Réponses PokéPoka"
    case seriesTracker = "9. Séries Numérotées"
    case weeklyReview = "10. Bilan Hebdo Croissance"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .hooks3s: return "bolt.fill"
        case .script45s: return "timer"
        case .seoDual: return "magnifyingglass.circle.fill"
        case .plan30Days: return "calendar"
        case .live2h: return "dot.radiowaves.left.and.right"
        case .flopAudit: return "waveform.path.ecg"
        case .liveClips: return "scissors"
        case .ctaReplies: return "bubble.left.and.bubble.right.fill"
        case .seriesTracker: return "list.number"
        case .weeklyReview: return "chart.bar.fill"
        }
    }

    var subtitle: String {
        switch self {
        case .hooks3s: return "Textes choc frame 1 (sans voix)"
        case .script45s: return "Timing 1 booster ASMR + loop"
        case .seoDual: return "Titres, tags & descriptions séparés"
        case .plan30Days: return "Auto-remplir le programmateur"
        case .live2h: return "Blocs 20 min & conversions boutique"
        case .flopAudit: return "Diagnostiquer < 1 000 vues"
        case .liveClips: return "Marqueurs de hits pendant le live"
        case .ctaReplies: return "Réponses commentaires 1-tap"
        case .seriesTracker: return "Jour 1, Jour 2… abonnés ×3"
        case .weeklyReview: return "Vues, abonnés & plan d'action"
        }
    }
}

struct SocialCopilotToolDetailView: View {
    let tool: SocialCopilotTool
    @StateObject private var suiteStore = SocialCopilotSuiteStore.shared
    @StateObject private var cloudStore = SocialVideoCloudStore.shared
    @Environment(\.dismiss) private var dismiss

    // Shared inputs
    @State private var productTitle = "Booster 30e Anniversaire"
    @State private var paidPriceText = "5.50"
    @State private var hitResultText = "Dracaufeu 65 €"
    @State private var toastMsg: String? = nil

    // Flop Audit inputs
    @State private var auditViewsText = "420"
    @State private var auditDurationSec = "45"
    @State private var auditAvgWatchSec = "12"
    @State private var auditRet3sPct = "52"

    // Live clip marker inputs
    @State private var clipTime = "00:14:20"
    @State private var clipTitle = "Gros Hit +50 €"
    @State private var clipHook = "Ce booster à 5,50 € vient de tout rembourser !"
    @State private var pickedReplayItem: PhotosPickerItem? = nil
    @State private var replayVideoURL: URL? = nil
    @State private var isExportingClip = false

    // New series inputs
    @State private var newSeriesName = ""
    @State private var newSeriesRule = ""

    // Weekly report inputs
    @State private var wkTikTokPosts = "7"
    @State private var wkTikTokViews = "12500"
    @State private var wkShortsPosts = "7"
    @State private var wkShortsViews = "18400"
    @State private var wkNewSubs = "85"
    @State private var wkShopVisits = "42"

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    switch tool {
                    case .hooks3s: hooks3sContent
                    case .script45s: script45sContent
                    case .seoDual: seoDualContent
                    case .plan30Days: plan30DaysContent
                    case .live2h: live2hContent
                    case .flopAudit: flopAuditContent
                    case .liveClips: liveClipsContent
                    case .ctaReplies: ctaRepliesContent
                    case .seriesTracker: seriesTrackerContent
                    case .weeklyReview: weeklyReviewContent
                    }
                }
                .padding(16)
            }
            .background(KardsTokens.canvas.ignoresSafeArea())
            .onChange(of: pickedReplayItem) { _, newItem in
                guard let newItem else { return }
                Task {
                    if let data = try? await newItem.loadTransferable(type: Data.self) {
                        let dir = SocialVideoCloudStore.videosDirectory.appendingPathComponent("replays", isDirectory: true)
                        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                        let dest = dir.appendingPathComponent("replay_\(UUID().uuidString.prefix(8)).mp4")
                        if (try? data.write(to: dest, options: .atomic)) != nil {
                            await MainActor.run {
                                replayVideoURL = dest
                                showToast("Replay Live chargé — prêt à découper !")
                            }
                        }
                    }
                }
            }
            .navigationTitle(tool.rawValue)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fermer") { dismiss() }
                }
            }
            .overlay(alignment: .bottom) {
                if let toastMsg {
                    Text(toastMsg)
                        .font(.caption.bold())
                        .foregroundStyle(KardsTokens.onAccent)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .background(KardsTokens.accent(), in: Capsule())
                        .padding(.bottom, 16)
                }
            }
        }
    }

    // 1. Hooks Visuels 3s (ASMR / Sans Voix)
    private var hooks3sContent: some View {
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
    private var script45sContent: some View {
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
                        Text(tc).font(.caption.monospacedDigit().bold()).foregroundStyle(KardsTokens.accent())
                        Text(title).font(.caption.weight(.black))
                    }
                    Text(desc).font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }

    // 3. Double SEO TikTok + YouTube Shorts
    private var seoDualContent: some View {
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
            let ytDesc = "Ouverture ASMR sans voix d'un \(productTitle) (\(paidPriceText) €) avec cotes et jauge de rentabilité en direct !\nCartes FR/KR & scellés : https://pokepoka.com (livraison Shop2Shop, relais offert dès 100 €).\n#Shorts #Pokemon #OuvertureBooster #PokePoka"

            copyableRow(badge: "TIKTOK LÉGENDE (5 TAGS MAX)", text: tiktokCaption)
            copyableRow(badge: "YOUTUBE SHORTS TITRE", text: ytTitle)
            copyableRow(badge: "YOUTUBE SHORTS DESCRIPTION", text: ytDesc)
        }
    }

    // 4. Planning 30 Jours (Auto-remplir le programmateur !)
    private var plan30DaysContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            cardBox {
                Text("Génère automatiquement 7 publications programmées (1 TikTok + 1 YouTube Short / jour à 17h45 ou 20h30) dans ton onglet Planning avec rappels iOS !")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Button {
                    let concepts = [
                        ("Jour 1 · Ouverture 1 Booster ASMR (Rentable ?)", 17, 45),
                        ("Jour 2 · Booster FR vs Coréen au même prix", 20, 30),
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
                        .background(KardsTokens.accent(), in: RoundedRectangle(cornerRadius: 12))
                }
            }
        }
    }

    // 5. Conducteur Live 2h OBS
    private var live2hContent: some View {
        VStack(alignment: .leading, spacing: 10) {
            let blocks = [
                ("00:00 – 00:05 · F1 Démarrage", "Compte à rebours 5 min + QR pokepoka.com. Prépare les boosters sur le tapis et teste le son « gling »."),
                ("00:05 – 00:35 · F2 Bloc 1", "Ouvertures rapides 10 boosters · Objectif likes pour débloquer un booster bonus."),
                ("00:35 – 00:45 · F3 Zoom Gros Hit", "Mise en sleeve + toploader en gros plan sur les hits > 20 € · Rappel relais offert dès 100 € sur pokepoka.com."),
                ("00:45 – 00:50 · F4 Pause / BRB", "Pause 5 min avec QR Code boutique actif à l'écran."),
                ("00:50 – 01:50 · F2 Bloc 2 + Défis", "Ouvertures FR / KR, défis abonnés et suivi en direct de la jauge de rentabilité."),
                ("01:50 – 02:00 · F5 Fin du Live", "Récap total des hits (Top 3) + annonce du prochain live + lien pokepoka.com.")
            ]
            ForEach(blocks, id: \.0) { title, body in
                cardBox {
                    Text(title).font(.caption.weight(.black)).foregroundStyle(KardsTokens.accent())
                    Text(body).font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }

    // 6. Audit Vidéo Floppée (< 1 000 vues)
    private var flopAuditContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            cardBox {
                HStack {
                    VStack(alignment: .leading) {
                        Text("Vues").font(.caption2).foregroundStyle(.secondary)
                        TextField("420", text: $auditViewsText).textFieldStyle(.roundedBorder).keyboardType(.numberPad)
                    }
                    VStack(alignment: .leading) {
                        Text("Durée (s)").font(.caption2).foregroundStyle(.secondary)
                        TextField("45", text: $auditDurationSec).textFieldStyle(.roundedBorder).keyboardType(.numberPad)
                    }
                }
                HStack {
                    VStack(alignment: .leading) {
                        Text("Visionnage moy (s)").font(.caption2).foregroundStyle(.secondary)
                        TextField("12", text: $auditAvgWatchSec).textFieldStyle(.roundedBorder).keyboardType(.numberPad)
                    }
                    VStack(alignment: .leading) {
                        Text("Rétention à 3s (%)").font(.caption2).foregroundStyle(.secondary)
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
                Text(diag).font(.caption)
            }
        }
    }

    // 7. Live → 12 Clips (Marqueurs de Timecodes + Export MP4 Réel)
    private var liveClipsContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            cardBox {
                Text("Importe ton replay de live OBS/TikTok puis découpe chaque marqueur en vrai fichier MP4 (-15 s / +25 s) envoyé dans ta bibliothèque :")
                    .font(.caption).foregroundStyle(.secondary)
                PhotosPicker(selection: $pickedReplayItem, matching: .videos) {
                    Label(replayVideoURL == nil ? "Choisir le Replay Live (MP4)" : "Replay Live chargé ✓ (Changer)", systemImage: "film.fill")
                        .font(.caption.bold())
                        .foregroundStyle(KardsTokens.onAccent)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                        .background(replayVideoURL == nil ? KardsTokens.info : KardsTokens.gain, in: RoundedRectangle(cornerRadius: 10))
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
                .font(.caption.bold())
                .frame(maxWidth: .infinity)
                .padding(.vertical, 9)
                .background(KardsTokens.accent(), in: RoundedRectangle(cornerRadius: 10))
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
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(clip.timestampText) · \(clip.title)")
                                .font(.caption.bold())
                                .strikethrough(clip.isClipped)
                            Text("Hook : \(clip.hookOverlay)").font(.caption2).foregroundStyle(.secondary)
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
                                    .font(.caption2.bold())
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
    private var ctaRepliesContent: some View {
        VStack(alignment: .leading, spacing: 10) {
            let replies: [(String, String)] = [
                ("Où tu achètes tes boosters ?", "Directement sur ma boutique pokepoka.com (FR, KR et scellés, livraison Shop2Shop et relais offert dès 100 €) ! Tu ouvres quelle série en ce moment ?"),
                ("Tu vends cette carte ?", "Oui, tous les hits tirés arrivent en stock sur pokepoka.com le soir même — tu la cherches en FR ou en KR ?"),
                ("C'est quoi ton appli de cotes ?", "C'est mon appli perso KARDS : elle scanne les cartes et calcule la rentabilité du booster en direct !"),
                ("Pas rentable ce booster…", "C'est le jeu de l'ouverture ! On affiche toujours le vrai bilan sans triche — tu veux voir quelle série au prochain épisode ?"),
                ("Bio TikTok / Shorts optimisée", "Ouvertures Boosters Pokémon ASMR · Cotes & Rentabilité en direct · Boutique FR/KR : pokepoka.com")
            ]
            ForEach(replies, id: \.0) { q, a in
                copyableRow(badge: q, text: a)
            }
        }
    }

    // 9. Séries Numérotées (Jour 1, Jour 2…)
    private var seriesTrackerContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(suiteStore.series) { item in
                cardBox {
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(item.name).font(.subheadline.bold())
                            Text(item.rule).font(.caption2).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("+1 Ép.") {
                            suiteStore.incrementEpisode(item)
                            Haptics.notification(.success)
                            showToast("Épisode \(item.currentEpisode + 1) prêt !")
                        }
                        .font(.caption.bold())
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(KardsTokens.accent(), in: Capsule())
                        .foregroundStyle(KardsTokens.onAccent)
                    }
                    ProgressView(value: min(1.0, Double(item.currentEpisode) / Double(max(1, item.targetEpisodes))))
                        .tint(KardsTokens.gain)
                    Text("Épisode \(item.currentEpisode) / \(item.targetEpisodes)")
                        .font(.caption2.bold())
                        .foregroundStyle(KardsTokens.gain)
                }
            }
            cardBox {
                Text("Créer une nouvelle série").font(.caption.bold())
                TextField("Nom (ex: 1 Display KR en 30 Shorts)", text: $newSeriesName).textFieldStyle(.roundedBorder)
                TextField("Règle du jeu en 1 phrase", text: $newSeriesRule).textFieldStyle(.roundedBorder)
                Button("Ajouter la série") {
                    guard !newSeriesName.trimmingCharacters(in: .whitespaces).isEmpty else { return }
                    suiteStore.addSeries(name: newSeriesName, rule: newSeriesRule, target: 30)
                    newSeriesName = ""
                    newSeriesRule = ""
                    Haptics.notification(.success)
                }
                .font(.caption.bold())
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .background(Color.secondary.opacity(0.18), in: RoundedRectangle(cornerRadius: 10))
            }
        }
    }

    // 10. Bilan Hebdo Croissance
    private var weeklyReviewContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            cardBox {
                Text("Saisis tes chiffres du dimanche soir (10 s) :").font(.caption).foregroundStyle(.secondary)
                HStack {
                    TextField("Posts TikTok", text: $wkTikTokPosts).textFieldStyle(.roundedBorder).keyboardType(.numberPad)
                    TextField("Vues TikTok", text: $wkTikTokViews).textFieldStyle(.roundedBorder).keyboardType(.numberPad)
                }
                HStack {
                    TextField("Posts Shorts", text: $wkShortsPosts).textFieldStyle(.roundedBorder).keyboardType(.numberPad)
                    TextField("Vues Shorts", text: $wkShortsViews).textFieldStyle(.roundedBorder).keyboardType(.numberPad)
                }
                HStack {
                    TextField("+Abonnés", text: $wkNewSubs).textFieldStyle(.roundedBorder).keyboardType(.numberPad)
                    TextField("Visites pokepoka", text: $wkShopVisits).textFieldStyle(.roundedBorder).keyboardType(.numberPad)
                }
                Button("Enregistrer le bilan de la semaine") {
                    suiteStore.addWeeklyReport(WeeklySocialReportEntry(
                        tiktokPosts: Int(wkTikTokPosts) ?? 0,
                        tiktokViews: Int(wkTikTokViews) ?? 0,
                        shortsPosts: Int(wkShortsPosts) ?? 0,
                        shortsViews: Int(wkShortsViews) ?? 0,
                        newFollowers: Int(wkNewSubs) ?? 0,
                        shopVisits: Int(wkShopVisits) ?? 0
                    ))
                    Haptics.notification(.success)
                    showToast("Bilan hebdo enregistré !")
                }
                .font(.caption.bold())
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(KardsTokens.accent(), in: RoundedRectangle(cornerRadius: 10))
                .foregroundStyle(KardsTokens.onAccent)
            }
            ForEach(suiteStore.weeklyReports) { rep in
                cardBox {
                    Text(rep.date.formatted(date: .abbreviated, time: .omitted))
                        .font(.caption.bold()).foregroundStyle(KardsTokens.accent())
                    Text("TikTok : \(rep.tiktokPosts) posts · \(rep.tiktokViews) vues  |  Shorts : \(rep.shortsPosts) posts · \(rep.shortsViews) vues")
                        .font(.caption)
                    Text("+\(rep.newFollowers) abonnés · \(rep.shopVisits) visites pokepoka.com")
                        .font(.caption.bold()).foregroundStyle(KardsTokens.gain)
                }
            }
        }
    }

    // Helpers
    private func cardBox<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(KardsTokens.surface, in: RoundedRectangle(cornerRadius: 16))
    }

    private func copyableRow(badge: String, text: String) -> some View {
        Button {
            UIPasteboard.general.string = text
            Haptics.notification(.success)
            showToast("Copié dans le presse-papiers !")
        } label: {
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text(badge)
                        .kardsFont(10, weight: .black)
                        .foregroundStyle(KardsTokens.accent())
                    Spacer()
                    Image(systemName: "doc.on.doc")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Text(text)
                    .font(.caption)
                    .foregroundStyle(.primary)
                    .multilineTextAlignment(.leading)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(KardsTokens.surface, in: RoundedRectangle(cornerRadius: 14))
        }
        .buttonStyle(.plain)
    }

    private func showToast(_ msg: String) {
        KardsMotion.animate { toastMsg = msg }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) {
            KardsMotion.animate { if toastMsg == msg { toastMsg = nil } }
        }
    }
}
