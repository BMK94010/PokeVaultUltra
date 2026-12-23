import SwiftUI
import PhotosUI
import UIKit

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
                RecurringSocialSeries(name: "FR vs Japonais au même prix", rule: "Duel de rentabilité entre 1 booster FR et des boosters JP pokepoka.com", currentEpisode: 1, targetEpisodes: 15),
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
    @StateObject var suiteStore = SocialCopilotSuiteStore.shared
    @StateObject var cloudStore = SocialVideoCloudStore.shared
    @Environment(\.dismiss) var dismiss
    // Shared inputs
    @State var productTitle = "Booster 30e Anniversaire"

    @State var paidPriceText = "5.50"
    @State var hitResultText = "Dracaufeu 65 €"
    @State var toastMsg: String? = nil
    // Flop Audit inputs
    @State var auditViewsText = "420"

    @State var auditDurationSec = "45"
    @State var auditAvgWatchSec = "12"
    @State var auditRet3sPct = "52"
    // Live clip marker inputs
    @State var clipTime = "00:14:20"

    @State var clipTitle = "Gros Hit +50 €"
    @State var clipHook = "Ce booster à 5,50 € vient de tout rembourser !"
    @State var pickedReplayItem: PhotosPickerItem? = nil
    @State var replayVideoURL: URL? = nil
    @State var isExportingClip = false
    // New series inputs
    @State var newSeriesName = ""

    @State var newSeriesRule = ""
    // Weekly report inputs
    @State var wkTikTokPosts = "7"

    @State var wkTikTokViews = "12500"
    @State var wkShortsPosts = "7"
    @State var wkShortsViews = "18400"
    @State var wkNewSubs = "85"
    @State var wkShopVisits = "42"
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
                        .font(.footnote.bold())
                        .foregroundStyle(KardsTokens.onAccent)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .background(KardsTokens.accent(), in: Capsule())
                        .padding(.bottom, 16)
                }
            }
        }
    }
}
