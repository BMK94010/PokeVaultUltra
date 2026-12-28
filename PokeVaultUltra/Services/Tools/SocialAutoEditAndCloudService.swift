import Foundation
import AVFoundation
import Speech
import UIKit
import Photos
import UserNotifications
import CoreTransferable
import UniformTypeIdentifiers

// MARK: - Social Platforms (Focused on TikTok & YouTube Shorts)

enum SocialPlatform: String, CaseIterable, Identifiable, Codable {
    case tiktok = "TikTok"
    case youtubeShorts = "YouTube Shorts"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .tiktok: return "music.note.tv.fill"
        case .youtubeShorts: return "play.rectangle.fill"
        }
    }

    var accentHex: String {
        switch self {
        case .tiktok: return "FF2D55"
        case .youtubeShorts: return "FF0000"
        }
    }
}

// MARK: - Saved Video Model & Persistent Cloud Video Library (0€ SideStore compatible)

struct SavedSocialVideo: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var fileName: String
    var title: String
    var boosterTitle: String
    var totalCostEUR: Double
    var totalQuotesEUR: Double
    var netProfitEUR: Double
    var hitsCount: Int
    var durationSeconds: Double
    var createdAt: Date = Date()
    var isEditedWithAI: Bool = false
    var cloudShareURL: String? = nil
    var viralCaption: String = ""
    var viralHashtags: String = ""
    var publishedPlatforms: [SocialPlatform] = []

    var localURL: URL {
        SocialVideoCloudStore.videosDirectory.appendingPathComponent(fileName)
    }

    var isProfitable: Bool { netProfitEUR >= 0 }
}

// MARK: - Scheduled Post Model (TikTok & YouTube Shorts Planner + Local iOS Notification)

struct ScheduledSocialPost: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var videoId: UUID?
    var title: String
    var caption: String
    var hashtags: String
    var platforms: [SocialPlatform]
    var scheduledAt: Date
    var isPublished: Bool = false
    var notes: String = ""
}

struct StudioVideoFile: Transferable, Sendable {
    let name: String
    let duration: Double

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .movie) { try await copy(from: $0.file) }
    }

    nonisolated static func copy(from source: URL) async throws -> Self {
        let asset = AVURLAsset(url: source)
        let duration = try await asset.load(.duration).seconds
        guard duration.isFinite, duration > 0 else { throw CocoaError(.fileReadCorruptFile) }
        try Task.checkCancellation()
        let ext = source.pathExtension.lowercased()
        let name = "pv_\(UUID().uuidString).\(ext == "mov" ? "mov" : "mp4")"
        let destination = SocialVideoCloudStore.videosDirectory.appendingPathComponent(name)
        try FileManager.default.copyItem(at: source, to: destination)
        return Self(name: name, duration: duration)
    }
}

// MARK: - Persistent Store for Cloud Videos, Scheduler & Creator Streak

@MainActor
final class SocialVideoCloudStore: ObservableObject {
    static let shared = SocialVideoCloudStore()

    @Published var videos: [SavedSocialVideo] = []
    @Published var scheduledPosts: [ScheduledSocialPost] = []
    @Published var customCloudUploadEndpoint: String = UserDefaults.standard.string(forKey: "pv.social.customCloudURL") ?? ""
    @Published var weeklyGoalPosts: Int = max(1, UserDefaults.standard.integer(forKey: "pv.social.weeklyGoal") == 0 ? 7 : UserDefaults.standard.integer(forKey: "pv.social.weeklyGoal"))
    @Published var isUploadingVideoId: UUID? = nil
    @Published var uploadStatusMessage: String? = nil

    nonisolated static var videosDirectory: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let dir = docs.appendingPathComponent("PokeVaultVideos", isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    private var libraryIndexURL: URL { Self.videosDirectory.appendingPathComponent("library.json") }
    private var scheduleIndexURL: URL { Self.videosDirectory.appendingPathComponent("schedule.json") }

    private init() {
        loadAll()
    }

    func loadAll() {
        if let data = try? Data(contentsOf: libraryIndexURL),
           let decoded = try? JSONDecoder().decode([SavedSocialVideo].self, from: data) {
            videos = decoded.filter { FileManager.default.fileExists(atPath: $0.localURL.path) }
                .sorted { $0.createdAt > $1.createdAt }
        }
        if let data = try? Data(contentsOf: scheduleIndexURL),
           let decoded = try? JSONDecoder().decode([ScheduledSocialPost].self, from: data) {
            scheduledPosts = decoded.sorted { $0.scheduledAt < $1.scheduledAt }
        }
    }

    func saveAll() {
        UserDefaults.standard.set(customCloudUploadEndpoint, forKey: "pv.social.customCloudURL")
        UserDefaults.standard.set(weeklyGoalPosts, forKey: "pv.social.weeklyGoal")
        do {
            try JSONEncoder().encode(videos).write(to: libraryIndexURL, options: .atomic)
            try JSONEncoder().encode(scheduledPosts).write(to: scheduleIndexURL, options: .atomic)
        } catch {
            uploadStatusMessage = "Échec de la sauvegarde du Studio. Vérifie l’espace disponible."
        }
    }

    static func saveMessage(studio: Bool, photos: Bool) -> String {
        switch (studio, photos) {
        case (true, true): return "Vidéo enregistrée dans Photos et dans le Studio."
        case (true, false): return "Vidéo enregistrée uniquement dans le Studio."
        case (false, true): return "Vidéo enregistrée uniquement dans Photos."
        case (false, false): return "Enregistrement impossible. Vérifie l’espace disponible."
        }
    }

    @discardableResult
    func importVideo(from sourceURL: URL, state: OBSLiveOverlayState?, isEditedWithAI: Bool) async -> SavedSocialVideo? {
        do {
            let file = try await StudioVideoFile.copy(from: sourceURL)
            return try register(file, state: state, isEditedWithAI: isEditedWithAI)
        } catch {
            uploadStatusMessage = "Impossible d’ajouter la vidéo à la vidéothèque."
            return nil
        }
    }

    func register(_ file: StudioVideoFile, state: OBSLiveOverlayState?, isEditedWithAI: Bool) throws -> SavedSocialVideo {
        let booster = state?.boosterTitle ?? "Ouverture Booster Pokémon"
        let cost = state?.totalCostEUR ?? 5.50
        let quotes = state?.totalQuotesEUR ?? 0
        let net = state?.netProfitEUR ?? -cost
        let hitsCount = state?.hits.count ?? 0
        let copy = ViralSocialCopyGenerator.generate(
            boosterTitle: booster,
            totalCostEUR: cost,
            totalQuotesEUR: quotes,
            netProfitEUR: net,
            topHitName: state?.hits.first?.cardName ?? ""
        )

        let item = SavedSocialVideo(
            fileName: file.name,
            title: copy.title,
            boosterTitle: booster,
            totalCostEUR: cost,
            totalQuotesEUR: quotes,
            netProfitEUR: net,
            hitsCount: hitsCount,
            durationSeconds: file.duration,
            createdAt: Date(),
            isEditedWithAI: isEditedWithAI,
            cloudShareURL: nil,
            viralCaption: copy.caption,
            viralHashtags: copy.hashtags,
            publishedPlatforms: []
        )
        let updated = [item] + videos
        do {
            try Task.checkCancellation()
            try JSONEncoder().encode(updated).write(to: libraryIndexURL, options: .atomic)
        } catch {
            let failure = error
            do {
                try FileManager.default.removeItem(at: item.localURL)
            } catch {
                NSLog("Studio : impossible de retirer la copie incomplète : %@", error.localizedDescription)
            }
            throw failure
        }
        videos = updated
        return item
    }

    func deleteVideo(_ video: SavedSocialVideo) {
        try? FileManager.default.removeItem(at: video.localURL)
        videos.removeAll { $0.id == video.id }
        saveAll()
    }

    func markPublished(videoId: UUID, platform: SocialPlatform) {
        guard let idx = videos.firstIndex(where: { $0.id == videoId }) else { return }
        if !videos[idx].publishedPlatforms.contains(platform) {
            videos[idx].publishedPlatforms.append(platform)
            saveAll()
        }
    }

    // MARK: - Scheduling & Local iOS Notifications

    func schedulePost(_ post: ScheduledSocialPost) {
        scheduledPosts.append(post)
        scheduledPosts.sort { $0.scheduledAt < $1.scheduledAt }
        saveAll()
        scheduleLocalNotification(for: post)
    }

    func togglePostPublished(_ post: ScheduledSocialPost) {
        guard let idx = scheduledPosts.firstIndex(where: { $0.id == post.id }) else { return }
        scheduledPosts[idx].isPublished.toggle()
        if scheduledPosts[idx].isPublished, let vid = scheduledPosts[idx].videoId {
            for p in scheduledPosts[idx].platforms {
                markPublished(videoId: vid, platform: p)
            }
        }
        saveAll()
    }

    func deleteScheduledPost(_ post: ScheduledSocialPost) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [post.id.uuidString])
        scheduledPosts.removeAll { $0.id == post.id }
        saveAll()
    }

    private func scheduleLocalNotification(for post: ScheduledSocialPost) {
        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert, .sound, .badge]) { granted, _ in
            guard granted else { return }
            let content = UNMutableNotificationContent()
            let platStr = post.platforms.map(\.rawValue).joined(separator: " + ")
            content.title = "Heure de publier (\(platStr)) !"
            content.body = "\(post.title) — Ouvre KARDS → Réseaux pour poster en 1 tap."
            content.sound = .default

            let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: post.scheduledAt)
            let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
            let req = UNNotificationRequest(identifier: post.id.uuidString, content: content, trigger: trigger)
            center.add(req, withCompletionHandler: nil)
        }
    }

    // MARK: - Creator Consistency & Streak Metrics

    var publishedThisWeekCount: Int {
        let weekAgo = Calendar.current.date(byAdding: .day, value: -7, to: Date()) ?? Date()
        let fromSchedule = scheduledPosts.filter { $0.isPublished && $0.scheduledAt >= weekAgo }.count
        let fromVideos = videos.filter { !$0.publishedPlatforms.isEmpty && $0.createdAt >= weekAgo }.count
        return max(fromSchedule, fromVideos)
    }

    var currentStreakDays: Int {
        let cal = Calendar.current
        let pubDates: Set<Date> = Set(
            scheduledPosts.filter(\.isPublished).map { cal.startOfDay(for: $0.scheduledAt) }
            + videos.filter { !$0.publishedPlatforms.isEmpty }.map { cal.startOfDay(for: $0.createdAt) }
        )
        var streak = 0
        var cursor = cal.startOfDay(for: Date())
        while pubDates.contains(cursor) {
            streak += 1
            guard let prev = cal.date(byAdding: .day, value: -1, to: cursor) else { break }
            cursor = prev
        }
        return streak
    }

    // MARK: - 1-Tap Free Cloud Video Upload (0€ GoFile Public Cloud OR Custom Endpoint)

    func uploadToCloud(video: SavedSocialVideo) async {
        guard FileManager.default.fileExists(atPath: video.localURL.path) else {
            uploadStatusMessage = "Fichier vidéo introuvable localement."
            return
        }
        isUploadingVideoId = video.id
        uploadStatusMessage = "Envoi Cloud en cours…"
        defer { isUploadingVideoId = nil }

        do {
            let uploadURL: URL
            let trimmedCustom = customCloudUploadEndpoint.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmedCustom.isEmpty, let custom = URL(string: trimmedCustom) {
                uploadURL = custom
            } else {
                // Discover active free GoFile server (0€, no account required)
                let serverAPI = URL(string: "https://api.gofile.io/servers")!
                let (sData, _) = try await URLSession.shared.data(from: serverAPI)
                var serverName = "store1"
                if let obj = try? JSONSerialization.jsonObject(with: sData) as? [String: Any],
                   let dataObj = obj["data"] as? [String: Any],
                   let servers = dataObj["servers"] as? [[String: Any]],
                   let first = servers.first?["name"] as? String {
                    serverName = first
                }
                uploadURL = URL(string: "https://\(serverName).gofile.io/contents/uploadfile")!
            }

            let boundary = "Boundary-\(UUID().uuidString)"
            var req = URLRequest(url: uploadURL)
            req.httpMethod = "POST"
            req.timeoutInterval = 180
            req.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")

            let bodyURL = try await SocialCloudMultipartBodyWriter.writeBody(
                sourceFile: video.localURL,
                fieldName: "file",
                fileName: video.fileName,
                mimeType: "video/mp4",
                boundary: boundary
            )
            defer { try? FileManager.default.removeItem(at: bodyURL) }

            let (respData, resp) = try await URLSession.shared.upload(for: req, fromFile: bodyURL)
            guard let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                uploadStatusMessage = "Serveur Cloud temporairement indisponible — utilise « Fichiers / iCloud Drive »."
                return
            }

            var shareLink: String? = nil
            if let obj = try? JSONSerialization.jsonObject(with: respData) as? [String: Any] {
                if let dataObj = obj["data"] as? [String: Any],
                   let page = dataObj["downloadPage"] as? String {
                    shareLink = page
                } else if let direct = obj["url"] as? String {
                    shareLink = direct
                }
            }

            if let idx = videos.firstIndex(where: { $0.id == video.id }) {
                videos[idx].cloudShareURL = shareLink ?? uploadURL.absoluteString
                saveAll()
            }
            uploadStatusMessage = shareLink != nil ? "Vidéo synchronisée sur le Cloud !" : "Upload Cloud terminé !"
        } catch {
            uploadStatusMessage = "Échec Cloud : \(error.localizedDescription)"
        }
    }
}

// MARK: - Viral Social Copy, Hooks & Best Posting Slots Generator (TikTok & YouTube Shorts)

struct ViralSocialCopy {
    var title: String
    var caption: String
    var hashtags: String
}

enum ViralSocialCopyGenerator {
    static let viralHooks: [(category: String, hook: String)] = [
        ("Rentabilité", "Ce booster à 5,50 € est-il vraiment rentable ?"),
        ("Suspense", "Attends de voir la dernière carte de ce booster…"),
        ("Gros Hit", "On vient de tirer une carte à +50 € en 1 seul booster !"),
        ("Défi", "1 booster par jour jusqu'à tirer la Secrète du set !"),
        ("Boutique", "Toutes les cartes tirées arrivent en stock sur pokepoka.com !")
    ]

    static let bestPostingSlotsFR: [(slot: String, reason: String, hour: Int, minute: Int)] = [
        ("12h15", "Pause déjeuner — pic TikTok & Shorts FR", 12, 15),
        ("17h45", "Sortie cours / travail — audience Pokémon max", 17, 45),
        ("20h30", "Prime-time soirée — meilleur taux de complétion", 20, 30)
    ]

    static let hashtagPacks: [(name: String, tags: String)] = [
        ("Ouverture Booster (TikTok + Shorts)", "#pokemon #ouverturebooster #pokemoncards #pokepoka #tcg #packopening #shorts"),
        ("Gros Hit / Rentabilité", "#pokemon #groshit #boosterpokemon #collectionpokemon #pokepoka #pokemonfr #shorts"),
        ("Cartes FR / JP / KR", "#pokemonfr #pokemonjp #pokemonkr #cartespokemon #pokepoka #tcgpokemon #shorts")
    ]

    static func generate(
        boosterTitle: String,
        totalCostEUR: Double,
        totalQuotesEUR: Double,
        netProfitEUR: Double,
        topHitName: String
    ) -> ViralSocialCopy {
        let costStr = totalCostEUR.formattedEUR()
        let quotesStr = totalQuotesEUR.formattedEUR()
        let netStr = netProfitEUR.formattedSignedEUR()
        let verdict = netProfitEUR >= 0 ? "RENTABLE" : "PAS RENTABLE"

        let title: String
        if !topHitName.isEmpty && totalQuotesEUR >= 20 {
            title = "Gros Hit \(topHitName) dans \(boosterTitle) ? (\(netStr)) #Shorts"
        } else {
            title = "\(boosterTitle) à \(costStr) : \(verdict) ? (\(quotesStr)) #Shorts"
        }

        let caption = """
        Ouverture \(boosterTitle) !
        Coût : \(costStr) · Cotes tirées : \(quotesStr) · Bilan : \(netStr) (\(verdict))
        Dis en commentaire si tu ouvres ou tu gardes scellé !
        Cartes FR/KR & scellés sur pokepoka.com
        """

        let hashtags = "#pokemon #ouverturebooster #pokepoka #pokemonfr #tcg #packopening #shorts"
        return ViralSocialCopy(title: title, caption: caption, hashtags: hashtags)
    }
}

// MARK: - On-Device AI Auto Video Editor (0€ AVFoundation Auto-Cut Silences + Speech Subtitles + Hook/Outro)

struct AutoEditOptions {
    var autoCutSilences: Bool = false
    var autoSubtitlesFR: Bool = false
    var addHookAndOutro: Bool = true
    var hookText: String = "Ce booster à 5,50 € est-il rentable ?"
    var outroSummary: String = "pokepoka.com · Abonne-toi !"
}

enum SocialAutoVideoEditor {

    struct TimedSubtitle {
        let text: String
        let start: Double
        let duration: Double
    }

    /// Runs 100% on-device AI auto-edit (0€): Silence Auto-Cut + Optional French Speech Subtitles + Hook/Outro Burn-In!
    static func runAutoEdit(
        sourceURL: URL,
        options: AutoEditOptions,
        onProgress: @escaping @Sendable (String) -> Void
    ) async throws -> URL {
        let asset = AVURLAsset(url: sourceURL)
        let totalDuration = CMTimeGetSeconds(try await asset.load(.duration))
        guard totalDuration > 0.5 else { return sourceURL }

        onProgress("Analyse audio & détection des temps morts…")
        let keepRanges: [CMTimeRange]
        if options.autoCutSilences {
            keepRanges = await detectActiveSpeechRanges(asset: asset, totalDuration: totalDuration)
        } else {
            keepRanges = [CMTimeRange(start: .zero, duration: CMTime(seconds: totalDuration, preferredTimescale: 600))]
        }

        // Build jump-cut AVMutableComposition
        onProgress("Assemblage dynamique TikTok / Shorts…")
        let comp = AVMutableComposition()
        guard let srcVideo = try await asset.loadTracks(withMediaType: .video).first,
              let compVideo = comp.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) else {
            return sourceURL
        }
        let srcAudio = try? await asset.loadTracks(withMediaType: .audio).first
        let compAudio = srcAudio != nil
            ? comp.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)
            : nil

        let preferredTransform = try await srcVideo.load(.preferredTransform)
        var cursor = CMTime.zero
        for range in keepRanges {
            try compVideo.insertTimeRange(range, of: srcVideo, at: cursor)
            if let srcAudio, let compAudio {
                try? compAudio.insertTimeRange(range, of: srcAudio, at: cursor)
            }
            cursor = CMTimeAdd(cursor, range.duration)
        }
        compVideo.preferredTransform = preferredTransform

        // Optional on-device French Speech Subtitles
        var subtitles: [TimedSubtitle] = []
        if options.autoSubtitlesFR {
            onProgress("Génération des sous-titres FR automatiques…")
            subtitles = await transcribeFrenchSubtitles(sourceURL: sourceURL)
        }

        // Render Hook + Subtitles + Outro onto 1080x1920 vertical canvas
        onProgress("Rendu vidéo 9:16 + incrustations…")
        let naturalSize = try await srcVideo.load(.naturalSize)
        let transformed = naturalSize.applying(preferredTransform)
        let renderSize = CGSize(width: max(720, abs(transformed.width)), height: max(1280, abs(transformed.height)))
        let finalDuration = max(1.0, CMTimeGetSeconds(cursor))

        let videoComp = AVMutableVideoComposition()
        videoComp.renderSize = renderSize
        videoComp.frameDuration = CMTime(value: 1, timescale: 30)

        let instruction = AVMutableVideoCompositionInstruction()
        instruction.timeRange = CMTimeRange(start: .zero, duration: cursor)
        let layerInstruction = AVMutableVideoCompositionLayerInstruction(assetTrack: compVideo)
        layerInstruction.setTransform(preferredTransform, at: .zero)
        instruction.layerInstructions = [layerInstruction]
        videoComp.instructions = [instruction]

        let parentLayer = CALayer()
        parentLayer.frame = CGRect(origin: .zero, size: renderSize)
        let videoLayer = CALayer()
        videoLayer.frame = CGRect(origin: .zero, size: renderSize)
        parentLayer.addSublayer(videoLayer)

        if options.addHookAndOutro {
            addBannerLayer(
                to: parentLayer,
                renderSize: renderSize,
                text: options.hookText.uppercased(),
                bgHex: UIColor(red: 0.88, green: 0.11, blue: 0.28, alpha: 0.92).cgColor,
                yPosition: renderSize.height * 0.72,
                startTime: 0.05,
                duration: min(2.4, finalDuration * 0.45)
            )
            addBannerLayer(
                to: parentLayer,
                renderSize: renderSize,
                text: options.outroSummary,
                bgHex: UIColor(red: 0.06, green: 0.09, blue: 0.16, alpha: 0.90).cgColor,
                yPosition: renderSize.height * 0.25,
                startTime: max(0.2, finalDuration - 2.4),
                duration: min(2.3, finalDuration)
            )
        }

        for sub in subtitles where sub.start < finalDuration {
            addSubtitleLayer(
                to: parentLayer,
                renderSize: renderSize,
                text: sub.text.uppercased(),
                startTime: sub.start,
                duration: max(0.45, sub.duration)
            )
        }

        videoComp.animationTool = AVVideoCompositionCoreAnimationTool(
            postProcessingAsVideoLayer: videoLayer,
            in: parentLayer
        )

        let outURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("PokeVault_AI_Edit_\(Int(Date().timeIntervalSince1970)).mp4")
        try? FileManager.default.removeItem(at: outURL)

        guard let exporter = AVAssetExportSession(asset: comp, presetName: AVAssetExportPresetHighestQuality) else {
            return sourceURL
        }
        exporter.outputURL = outURL
        exporter.outputFileType = .mp4
        exporter.videoComposition = videoComp
        exporter.shouldOptimizeForNetworkUse = true

        await exporter.export()
        if exporter.status == .completed {
            return outURL
        }
        return sourceURL
    }

    /// Detects active non-silent audio ranges via AVAssetReader PCM RMS scan (-38 dB threshold).
    private static func detectActiveSpeechRanges(asset: AVURLAsset, totalDuration: Double) async -> [CMTimeRange] {
        let fullRange = [CMTimeRange(start: .zero, duration: CMTime(seconds: totalDuration, preferredTimescale: 600))]
        guard let audioTrack = try? await asset.loadTracks(withMediaType: .audio).first,
              let reader = try? AVAssetReader(asset: asset) else {
            return fullRange
        }
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false,
            AVSampleRateKey: 16000,
            AVNumberOfChannelsKey: 1
        ]
        let output = AVAssetReaderTrackOutput(track: audioTrack, outputSettings: settings)
        guard reader.canAdd(output) else { return fullRange }
        reader.add(output)
        guard reader.startReading() else { return fullRange }

        // Compute RMS in 0.1s bins (1600 samples per bin)
        var binEnergies: [Float] = []
        var sampleBufferAccum: [Int16] = []
        let samplesPerBin = 1600

        while let sb = output.copyNextSampleBuffer() {
            guard let block = CMSampleBufferGetDataBuffer(sb) else { continue }
            let len = CMBlockBufferGetDataLength(block)
            var bytes = [UInt8](repeating: 0, count: len)
            CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: len, destination: &bytes)
            bytes.withUnsafeBytes { raw in
                let i16 = raw.bindMemory(to: Int16.self)
                sampleBufferAccum.append(contentsOf: i16)
            }
            while sampleBufferAccum.count >= samplesPerBin {
                let slice = sampleBufferAccum.prefix(samplesPerBin)
                sampleBufferAccum.removeFirst(samplesPerBin)
                var sumSq: Float = 0
                for s in slice {
                    let norm = Float(s) / 32768.0
                    sumSq += norm * norm
                }
                let rms = sqrt(sumSq / Float(samplesPerBin))
                binEnergies.append(rms)
            }
        }

        guard binEnergies.count > 12 else { return fullRange }
        // Threshold ~ -38 dB (~0.0125 linear RMS)
        let threshold: Float = 0.0125
        var ranges: [CMTimeRange] = []
        var inSegment = false
        var segStartBin = 0
        var silentRun = 0

        for (i, rms) in binEnergies.enumerated() {
            if rms >= threshold {
                if !inSegment {
                    inSegment = true
                    segStartBin = max(0, i - 2) // 0.2s pre-roll
                }
                silentRun = 0
            } else if inSegment {
                silentRun += 1
                if silentRun >= 7 { // >0.7s silence -> cut!
                    let endBin = max(segStartBin + 3, i - 5)
                    let startSec = Double(segStartBin) * 0.1
                    let durSec = Double(endBin - segStartBin) * 0.1
                    ranges.append(CMTimeRange(
                        start: CMTime(seconds: startSec, preferredTimescale: 600),
                        duration: CMTime(seconds: durSec, preferredTimescale: 600)
                    ))
                    inSegment = false
                    silentRun = 0
                }
            }
        }
        if inSegment {
            let startSec = Double(segStartBin) * 0.1
            let endSec = min(totalDuration, Double(binEnergies.count) * 0.1)
            if endSec - startSec > 0.25 {
                ranges.append(CMTimeRange(
                    start: CMTime(seconds: startSec, preferredTimescale: 600),
                    duration: CMTime(seconds: endSec - startSec, preferredTimescale: 600)
                ))
            }
        }

        // Guard against cutting everything on quiet videos
        let keptSec = ranges.reduce(0.0) { $0 + CMTimeGetSeconds($1.duration) }
        if ranges.isEmpty || keptSec < 1.5 {
            return fullRange
        }
        return ranges
    }

    private static func transcribeFrenchSubtitles(sourceURL: URL) async -> [TimedSubtitle] {
        let status = await withCheckedContinuation { cont in
            SFSpeechRecognizer.requestAuthorization { auth in
                cont.resume(returning: auth)
            }
        }
        guard status == .authorized,
              let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "fr-FR")),
              recognizer.isAvailable else {
            return []
        }

        let req = SFSpeechURLRecognitionRequest(url: sourceURL)
        req.shouldReportPartialResults = false
        if recognizer.supportsOnDeviceRecognition {
            req.requiresOnDeviceRecognition = true
        }

        return await withCheckedContinuation { cont in
            var resumed = false
            recognizer.recognitionTask(with: req) { result, error in
                guard !resumed else { return }
                if let result, result.isFinal {
                    resumed = true
                    // Group words into punchy 3-word TikTok subtitle chunks
                    let segs = result.bestTranscription.segments
                    var chunks: [TimedSubtitle] = []
                    var idx = 0
                    while idx < segs.count {
                        let end = min(segs.count, idx + 3)
                        let slice = segs[idx..<end]
                        let text = slice.map(\.substring).joined(separator: " ")
                        let start = slice.first?.timestamp ?? 0
                        let lastEnd = (slice.last?.timestamp ?? start) + (slice.last?.duration ?? 0.5)
                        chunks.append(TimedSubtitle(text: text, start: start, duration: max(0.4, lastEnd - start)))
                        idx = end
                    }
                    cont.resume(returning: chunks)
                } else if error != nil {
                    resumed = true
                    cont.resume(returning: [])
                }
            }
        }
    }

    private static func addBannerLayer(
        to parent: CALayer,
        renderSize: CGSize,
        text: String,
        bgHex: CGColor,
        yPosition: CGFloat,
        startTime: Double,
        duration: Double
    ) {
        let w = renderSize.width * 0.84
        let h: CGFloat = 110
        let box = CALayer()
        box.frame = CGRect(x: (renderSize.width - w) / 2, y: yPosition, width: w, height: h)
        box.backgroundColor = bgHex
        box.cornerRadius = 24
        box.borderColor = UIColor(red: 0.98, green: 0.80, blue: 0.08, alpha: 0.95).cgColor
        box.borderWidth = 3
        box.opacity = 0

        let label = CATextLayer()
        label.frame = CGRect(x: 18, y: 24, width: w - 36, height: h - 36)
        label.string = text
        label.fontSize = 36
        label.font = UIFont.systemFont(ofSize: 36, weight: .heavy)
        label.foregroundColor = UIColor.white.cgColor
        label.alignmentMode = .center
        label.isWrapped = true
        label.contentsScale = 2
        box.addSublayer(label)

        let anim = CAKeyframeAnimation(keyPath: "opacity")
        anim.values = [0, 1, 1, 0]
        anim.keyTimes = [0, 0.1, 0.9, 1]
        anim.beginTime = AVCoreAnimationBeginTimeAtZero + startTime
        anim.duration = max(0.4, duration)
        anim.isRemovedOnCompletion = false
        box.add(anim, forKey: "bannerFade")
        parent.addSublayer(box)
    }

    private static func addSubtitleLayer(
        to parent: CALayer,
        renderSize: CGSize,
        text: String,
        startTime: Double,
        duration: Double
    ) {
        let w = renderSize.width * 0.86
        let h: CGFloat = 96
        let label = CATextLayer()
        label.frame = CGRect(x: (renderSize.width - w) / 2, y: renderSize.height * 0.24, width: w, height: h)
        label.string = text
        label.fontSize = 46
        label.font = UIFont.systemFont(ofSize: 46, weight: .black)
        label.foregroundColor = UIColor(red: 1.0, green: 0.85, blue: 0.12, alpha: 1.0).cgColor
        label.shadowColor = UIColor.black.cgColor
        label.shadowOpacity = 0.95
        label.shadowRadius = 6
        label.shadowOffset = CGSize(width: 0, height: 3)
        label.alignmentMode = .center
        label.isWrapped = true
        label.contentsScale = 2
        label.opacity = 0

        let anim = CAKeyframeAnimation(keyPath: "opacity")
        anim.values = [0, 1, 1, 0]
        anim.keyTimes = [0, 0.08, 0.92, 1]
        anim.beginTime = AVCoreAnimationBeginTimeAtZero + startTime
        anim.duration = duration
        anim.isRemovedOnCompletion = false
        label.add(anim, forKey: "subFade")
        parent.addSublayer(label)
    }
}

// MARK: - 1-Tap Social Publisher (TikTok & YouTube Shorts)

@MainActor
enum SocialPublisherService {
    /// Saves video as #1 in Photos, copies viral title/caption/hashtags to clipboard, and opens TikTok or YouTube Shorts!
    static func publish(
        video: SavedSocialVideo,
        platform: SocialPlatform,
        customCaption: String? = nil,
        customHashtags: String? = nil
    ) async -> String {
        let cap = customCaption ?? video.viralCaption
        let tags = customHashtags ?? video.viralHashtags
        let fullClipboard = "\(video.title)\n\n\(cap)\n\n\(tags)"
        UIPasteboard.general.string = fullClipboard

        if FileManager.default.fileExists(atPath: video.localURL.path) {
            _ = await VideoHUDBurnInExporter.saveVideoToPhotosLibrary(url: video.localURL)
        }
        SocialVideoCloudStore.shared.markPublished(videoId: video.id, platform: platform)

        let urlCandidates: [String]
        switch platform {
        case .tiktok:
            urlCandidates = ["tiktok://", "snssdk1233://", "https://www.tiktok.com/upload"]
        case .youtubeShorts:
            urlCandidates = ["youtube://upload", "youtube://", "https://studio.youtube.com"]
        }

        for str in urlCandidates {
            if let u = URL(string: str), UIApplication.shared.canOpenURL(u) {
                await UIApplication.shared.open(u)
                return "Vidéo en #1 dans Photos + texte copié → \(platform.rawValue) ouvert !"
            }
        }
        return "Vidéo en #1 dans Photos + texte copié — colle-le dans \(platform.rawValue) !"
    }
}
