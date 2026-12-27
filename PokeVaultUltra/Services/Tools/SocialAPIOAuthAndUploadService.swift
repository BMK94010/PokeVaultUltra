import Foundation
import AuthenticationServices
import CryptoKit
import UIKit

// MARK: - Official YouTube Data API v3 & TikTok Content Posting / Display API v2 (OAuth2 PKCE + Direct Upload + Live Analytics)

struct SocialOAuthTokenSet: Codable, Equatable, Sendable {
    var accessToken: String
    var refreshToken: String?
    var expiresAt: Date
    var openId: String?

    var isExpired: Bool {
        Date().addingTimeInterval(60) >= expiresAt
    }
}

struct SocialChannelProfileStats: Codable, Equatable, Sendable {
    var platform: SocialPlatform
    var displayName: String
    var followersCount: Int
    var totalViewsCount: Int
    var totalLikesCount: Int
    var videoCount: Int
    var updatedAt: Date = Date()
}

struct SocialRemoteVideoMetric: Codable, Identifiable, Equatable, Sendable {
    var id: String
    var platform: SocialPlatform
    var title: String
    var publishedAt: Date
    var views: Int
    var likes: Int
    var comments: Int
    var shares: Int
    var thumbnailURL: String?
    var watchURL: String?

    var engagementRatePercent: Double {
        guard views > 0 else { return 0 }
        return (Double(likes + comments + shares) / Double(views)) * 100.0
    }
}

struct SocialAnalyticsCache: Codable, Equatable, Sendable {
    var youtubeProfile: SocialChannelProfileStats?
    var tiktokProfile: SocialChannelProfileStats?
    var youtubeVideos: [SocialRemoteVideoMetric] = []
    var tiktokVideos: [SocialRemoteVideoMetric] = []
}

enum YouTubePrivacyStatus: String, CaseIterable, Identifiable, Sendable {
    case `public` = "public"
    case unlisted = "unlisted"
    case `private` = "private"

    var id: String { rawValue }
    var label: String {
        switch self {
        case .public: return "Public"
        case .unlisted: return "Non répertorié"
        case .private: return "Privé"
        }
    }
}

enum TikTokUploadMode: String, CaseIterable, Identifiable, Sendable {
    case inboxDraft = "inbox"
    case directPost = "direct"

    var id: String { rawValue }
    var label: String {
        switch self {
        case .inboxDraft: return "Brouillon TikTok (Inbox)"
        case .directPost: return "Publication Directe"
        }
    }
}

enum SocialAPIError: LocalizedError {
    case missingClientConfig(String)
    case notConnected(String)
    case authCancelled
    case invalidCallback
    case httpError(Int, String)
    case missingUploadURL
    case fileReadError

    var errorDescription: String? {
        switch self {
        case .missingClientConfig(let msg): return msg
        case .notConnected(let platform): return "Compte \(platform) non connecté. Connecte-le dans Connexions API."
        case .authCancelled: return "Connexion OAuth annulée."
        case .invalidCallback: return "Réponse OAuth invalide."
        case .httpError(let code, let detail): return "Erreur API (\(code)) : \(detail)"
        case .missingUploadURL: return "L'API n'a pas renvoyé d'URL d'upload."
        case .fileReadError: return "Impossible de lire le fichier vidéo MP4."
        }
    }
}

// MARK: - PKCE Helpers (RFC 7636)

enum OAuthPKCEHelper {
    nonisolated static func generateCodeVerifier() -> String {
        var bytes = [UInt8](repeating: 0, count: 32)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        return base64URLEncode(Data(bytes))
    }

    nonisolated static func codeChallenge(for verifier: String) -> String {
        let hash = SHA256.hash(data: Data(verifier.utf8))
        return base64URLEncode(Data(hash))
    }

    nonisolated static func base64URLEncode(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}

// MARK: - ASWebAuthenticationSession Presentation Anchor

@MainActor
private final class SocialWebAuthAnchor: NSObject, ASWebAuthenticationPresentationContextProviding {
    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }
            .first(where: { $0.isKeyWindow }) ?? ASPresentationAnchor()
    }
}

// MARK: - Unified Official Social API Service (YouTube Data API v3 + TikTok API v2)

@MainActor
final class SocialAPIOAuthAndUploadService: ObservableObject {
    static let shared = SocialAPIOAuthAndUploadService()

    static let callbackScheme = "pokevault"
    static let defaultYouTubeClientID = "1004935933514-u2ct3d6jg3gfeusqm0irquv54ps59eb2.apps.googleusercontent.com"
    static let tiktokRedirectURI = "https://bmk94010.github.io/PokeVaultUltra/tiktok-callback.html"

    nonisolated static func youtubeCallbackScheme(for clientID: String) -> String {
        let trimmed = clientID.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasSuffix(".apps.googleusercontent.com") {
            let prefix = trimmed.replacingOccurrences(of: ".apps.googleusercontent.com", with: "")
            return "com.googleusercontent.apps.\(prefix)"
        }
        return callbackScheme
    }

    nonisolated static func youtubeRedirectURI(for clientID: String) -> String {
        let scheme = youtubeCallbackScheme(for: clientID)
        return scheme == callbackScheme ? "pokevault://oauth/youtube" : "\(scheme):/oauth2redirect"
    }

    @Published var isYouTubeConnected: Bool = false
    @Published var isTikTokConnected: Bool = false
    @Published var youtubeClientID: String = ""
    @Published var tiktokClientKey: String = ""
    @Published var tiktokClientSecret: String = ""

    @Published var analytics: SocialAnalyticsCache = SocialAnalyticsCache()
    @Published var isSyncingAnalytics: Bool = false
    @Published var isUploading: Bool = false
    @Published var uploadStatusText: String = ""
    @Published var lastErrorMessage: String? = nil

    private let authAnchor = SocialWebAuthAnchor()
    private var activeAuthSession: ASWebAuthenticationSession?

    private var analyticsCacheURL: URL {
        SocialVideoCloudStore.videosDirectory.appendingPathComponent("social_analytics_cache.json")
    }

    private init() {
        loadCachedAnalytics()
        Task { await reloadStoredCredentials() }
    }

    func reloadStoredCredentials() async {
        let storedYT = await KeychainManager.shared.readString(for: .youtubeClientID) ?? ""
        youtubeClientID = storedYT.isEmpty ? Self.defaultYouTubeClientID : storedYT
        tiktokClientKey = await KeychainManager.shared.readString(for: .tiktokClientKey) ?? ""
        tiktokClientSecret = await KeychainManager.shared.readString(for: .tiktokClientSecret) ?? ""

        isYouTubeConnected = (await loadTokens(for: .youtubeOAuthTokens)) != nil
        isTikTokConnected = (await loadTokens(for: .tiktokOAuthTokens)) != nil
    }

    func saveYouTubeConfig(clientID: String) async {
        let trimmed = clientID.trimmingCharacters(in: .whitespacesAndNewlines)
        youtubeClientID = trimmed
        try? await KeychainManager.shared.save(trimmed, for: .youtubeClientID)
    }

    func saveTikTokConfig(clientKey: String, clientSecret: String) async {
        let key = clientKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let secret = clientSecret.trimmingCharacters(in: .whitespacesAndNewlines)
        tiktokClientKey = key
        tiktokClientSecret = secret
        try? await KeychainManager.shared.save(key, for: .tiktokClientKey)
        try? await KeychainManager.shared.save(secret, for: .tiktokClientSecret)
    }

    func disconnectYouTube() async {
        await KeychainManager.shared.delete(for: .youtubeOAuthTokens)
        isYouTubeConnected = false
        analytics.youtubeProfile = nil
        analytics.youtubeVideos = []
        saveCachedAnalytics()
    }

    func disconnectTikTok() async {
        await KeychainManager.shared.delete(for: .tiktokOAuthTokens)
        isTikTokConnected = false
        analytics.tiktokProfile = nil
        analytics.tiktokVideos = []
        saveCachedAnalytics()
    }

    // MARK: - 1. YouTube OAuth2 PKCE (Google Cloud iOS Client ID — 0 €)

    func connectYouTube() async throws {
        let clientID = youtubeClientID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clientID.isEmpty else {
            throw SocialAPIError.missingClientConfig("Renseigne d'abord ton Client ID OAuth iOS Google Cloud (gratuit).")
        }

        let verifier = OAuthPKCEHelper.generateCodeVerifier()
        let challenge = OAuthPKCEHelper.codeChallenge(for: verifier)
        let state = UUID().uuidString
        let ytScheme = Self.youtubeCallbackScheme(for: clientID)
        let ytRedirect = Self.youtubeRedirectURI(for: clientID)

        var comps = URLComponents(string: "https://accounts.google.com/o/oauth2/v2/auth")!
        comps.queryItems = [
            URLQueryItem(name: "client_id", value: clientID),
            URLQueryItem(name: "redirect_uri", value: ytRedirect),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "scope", value: "https://www.googleapis.com/auth/youtube.upload https://www.googleapis.com/auth/youtube.readonly"),
            URLQueryItem(name: "code_challenge", value: challenge),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
            URLQueryItem(name: "access_type", value: "offline"),
            URLQueryItem(name: "prompt", value: "consent"),
            URLQueryItem(name: "state", value: state)
        ]

        let callbackURL = try await startWebAuth(url: comps.url!, callbackScheme: ytScheme)
        guard let code = URLComponents(url: callbackURL, resolvingAgainstBaseURL: false)?
            .queryItems?.first(where: { $0.name == "code" })?.value else {
            throw SocialAPIError.invalidCallback
        }

        // Exchange code -> tokens
        var req = URLRequest(url: URL(string: "https://oauth2.googleapis.com/token")!)
        req.httpMethod = "POST"
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        let bodyParams = [
            "client_id": clientID,
            "code": code,
            "code_verifier": verifier,
            "grant_type": "authorization_code",
            "redirect_uri": ytRedirect
        ]
        req.httpBody = formEncode(bodyParams)

        let (data, resp) = try await URLSession.shared.data(for: req)
        try validateHTTP(resp, data: data)

        struct GoogleTokenResp: Decodable {
            let access_token: String
            let refresh_token: String?
            let expires_in: Double
        }
        let decoded = try JSONDecoder().decode(GoogleTokenResp.self, from: data)
        let tokens = SocialOAuthTokenSet(
            accessToken: decoded.access_token,
            refreshToken: decoded.refresh_token,
            expiresAt: Date().addingTimeInterval(decoded.expires_in),
            openId: nil
        )
        try await saveTokens(tokens, for: .youtubeOAuthTokens)
        isYouTubeConnected = true
        try? await syncYouTubeAnalytics()
    }

    private func validYouTubeAccessToken() async throws -> String {
        guard var tokens = await loadTokens(for: .youtubeOAuthTokens) else {
            throw SocialAPIError.notConnected("YouTube")
        }
        if !tokens.isExpired { return tokens.accessToken }
        guard let refresh = tokens.refreshToken, !youtubeClientID.isEmpty else {
            throw SocialAPIError.notConnected("YouTube (reconnecte-toi)")
        }

        var req = URLRequest(url: URL(string: "https://oauth2.googleapis.com/token")!)
        req.httpMethod = "POST"
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        req.httpBody = formEncode([
            "client_id": youtubeClientID,
            "refresh_token": refresh,
            "grant_type": "refresh_token"
        ])
        let (data, resp) = try await URLSession.shared.data(for: req)
        try validateHTTP(resp, data: data)

        struct RefreshResp: Decodable {
            let access_token: String
            let expires_in: Double
        }
        let refreshed = try JSONDecoder().decode(RefreshResp.self, from: data)
        tokens.accessToken = refreshed.access_token
        tokens.expiresAt = Date().addingTimeInterval(refreshed.expires_in)
        try await saveTokens(tokens, for: .youtubeOAuthTokens)
        return tokens.accessToken
    }

    /// Taille lue hors MainActor ; le corps de la vidéo est ensuite streamé depuis le disque.
    nonisolated private static func videoFileSize(at url: URL) async throws -> Int {
        let values = await Task.detached(priority: .userInitiated) {
            try? url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
        }.value
        guard values?.isRegularFile == true, let bytes = values?.fileSize, bytes > 0 else {
            throw SocialAPIError.fileReadError
        }
        return bytes
    }

    // MARK: - 2. Real Direct Upload to YouTube Shorts (Resumable API v3)

    func uploadYouTubeShort(
        videoURL: URL,
        title: String,
        description: String,
        tags: [String],
        privacy: YouTubePrivacyStatus = .public,
        scheduledPublishAt: Date? = nil
    ) async throws -> String {
        isUploading = true
        uploadStatusText = scheduledPublishAt != nil
            ? "Programmation serveur YouTube Shorts…"
            : "Initialisation upload YouTube Shorts…"
        defer { isUploading = false }

        let token = try await validYouTubeAccessToken()
        let videoSize = try await Self.videoFileSize(at: videoURL)

        let shortTitle = title.contains("#Shorts") ? title : "\(title) #Shorts"
        var statusDict: [String: Any] = [
            "privacyStatus": scheduledPublishAt != nil ? "private" : privacy.rawValue,
            "selfDeclaredMadeForKids": false
        ]
        if let publishDate = scheduledPublishAt {
            let iso = ISO8601DateFormatter()
            iso.formatOptions = [.withInternetDateTime]
            statusDict["publishAt"] = iso.string(from: publishDate)
        }
        let metadata: [String: Any] = [
            "snippet": [
                "title": String(shortTitle.prefix(98)),
                "description": description,
                "tags": tags,
                "categoryId": "20" // Gaming / TCG
            ],
            "status": statusDict
        ]

        // Step 1: Start resumable upload session
        var initReq = URLRequest(url: URL(string: "https://www.googleapis.com/upload/youtube/v3/videos?uploadType=resumable&part=snippet,status")!)
        initReq.httpMethod = "POST"
        initReq.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        initReq.setValue("application/json; charset=UTF-8", forHTTPHeaderField: "Content-Type")
        initReq.setValue("video/mp4", forHTTPHeaderField: "X-Upload-Content-Type")
        initReq.setValue("\(videoSize)", forHTTPHeaderField: "X-Upload-Content-Length")
        initReq.httpBody = try JSONSerialization.data(withJSONObject: metadata)

        let (initData, initResp) = try await URLSession.shared.data(for: initReq)
        try validateHTTP(initResp, data: initData)

        guard let httpInit = initResp as? HTTPURLResponse,
              let locationStr = httpInit.value(forHTTPHeaderField: "Location"),
              let uploadURL = URL(string: locationStr) else {
            throw SocialAPIError.missingUploadURL
        }

        // Step 2: PUT MP4 binary
        uploadStatusText = "Envoi du MP4 vers YouTube (\(videoSize / 1_048_576) Mo)…"
        var putReq = URLRequest(url: uploadURL)
        putReq.httpMethod = "PUT"
        putReq.setValue("video/mp4", forHTTPHeaderField: "Content-Type")
        putReq.setValue("\(videoSize)", forHTTPHeaderField: "Content-Length")
        putReq.timeoutInterval = 300

        let (putData, putResp) = try await URLSession.shared.upload(for: putReq, fromFile: videoURL)
        try validateHTTP(putResp, data: putData)

        struct UploadResp: Decodable { let id: String }
        let uploaded = try JSONDecoder().decode(UploadResp.self, from: putData)
        let shortURL = "https://youtube.com/shorts/\(uploaded.id)"
        uploadStatusText = "Publié sur YouTube Shorts ✓"
        try? await syncYouTubeAnalytics()
        return shortURL
    }

    // MARK: - 3. Real YouTube Channel & Shorts Analytics Sync (API v3)

    func syncYouTubeAnalytics() async throws {
        let token = try await validYouTubeAccessToken()

        // 1. Channel stats & uploads playlist
        var chReq = URLRequest(url: URL(string: "https://www.googleapis.com/youtube/v3/channels?part=snippet,statistics,contentDetails&mine=true")!)
        chReq.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        let (chData, chResp) = try await URLSession.shared.data(for: chReq)
        try validateHTTP(chResp, data: chData)

        struct ChannelResp: Decodable {
            struct Item: Decodable {
                struct Snippet: Decodable { let title: String }
                struct Stats: Decodable {
                    let subscriberCount: String?
                    let viewCount: String?
                    let videoCount: String?
                }
                struct ContentDetails: Decodable {
                    struct Related: Decodable { let uploads: String? }
                    let relatedPlaylists: Related?
                }
                let snippet: Snippet
                let statistics: Stats
                let contentDetails: ContentDetails?
            }
            let items: [Item]?
        }

        let parsedCh = try JSONDecoder().decode(ChannelResp.self, from: chData)
        guard let ch = parsedCh.items?.first else { return }

        var profile = SocialChannelProfileStats(
            platform: .youtubeShorts,
            displayName: ch.snippet.title,
            followersCount: Int(ch.statistics.subscriberCount ?? "0") ?? 0,
            totalViewsCount: Int(ch.statistics.viewCount ?? "0") ?? 0,
            totalLikesCount: 0,
            videoCount: Int(ch.statistics.videoCount ?? "0") ?? 0
        )

        // 2. Latest 15 uploaded videos
        var metrics: [SocialRemoteVideoMetric] = []
        if let uploadsID = ch.contentDetails?.relatedPlaylists?.uploads,
           let plURL = URL(string: "https://www.googleapis.com/youtube/v3/playlistItems?part=contentDetails&playlistId=\(uploadsID)&maxResults=15") {
            var plReq = URLRequest(url: plURL)
            plReq.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            if let (plData, plResp) = try? await URLSession.shared.data(for: plReq),
               (plResp as? HTTPURLResponse)?.statusCode == 200 {
                struct PLResp: Decodable {
                    struct Item: Decodable {
                        struct CD: Decodable { let videoId: String }
                        let contentDetails: CD
                    }
                    let items: [Item]?
                }
                let ids = (try? JSONDecoder().decode(PLResp.self, from: plData))?.items?.map { $0.contentDetails.videoId } ?? []
                if !ids.isEmpty,
                   let vURL = URL(string: "https://www.googleapis.com/youtube/v3/videos?part=snippet,statistics&id=\(ids.joined(separator: ","))") {
                    var vReq = URLRequest(url: vURL)
                    vReq.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
                    if let (vData, vResp) = try? await URLSession.shared.data(for: vReq),
                       (vResp as? HTTPURLResponse)?.statusCode == 200 {
                        struct VidResp: Decodable {
                            struct Item: Decodable {
                                struct Snippet: Decodable {
                                    let title: String
                                    let publishedAt: String
                                    struct Thumbs: Decodable {
                                        struct T: Decodable { let url: String }
                                        let medium: T?
                                    }
                                    let thumbnails: Thumbs?
                                }
                                struct Stats: Decodable {
                                    let viewCount: String?
                                    let likeCount: String?
                                    let commentCount: String?
                                }
                                let id: String
                                let snippet: Snippet
                                let statistics: Stats
                            }
                            let items: [Item]?
                        }
                        let iso = ISO8601DateFormatter()
                        let vItems = (try? JSONDecoder().decode(VidResp.self, from: vData))?.items ?? []
                        metrics = vItems.map { item in
                            SocialRemoteVideoMetric(
                                id: item.id,
                                platform: .youtubeShorts,
                                title: item.snippet.title,
                                publishedAt: iso.date(from: item.snippet.publishedAt) ?? Date(),
                                views: Int(item.statistics.viewCount ?? "0") ?? 0,
                                likes: Int(item.statistics.likeCount ?? "0") ?? 0,
                                comments: Int(item.statistics.commentCount ?? "0") ?? 0,
                                shares: 0,
                                thumbnailURL: item.snippet.thumbnails?.medium?.url,
                                watchURL: "https://youtube.com/shorts/\(item.id)"
                            )
                        }
                        profile.totalLikesCount = metrics.reduce(0) { $0 + $1.likes }
                    }
                }
            }
        }

        analytics.youtubeProfile = profile
        analytics.youtubeVideos = metrics
        saveCachedAnalytics()
    }

    // MARK: - 4. TikTok OAuth2 PKCE (TikTok for Developers API v2 — 0 €)

    func connectTikTok() async throws {
        let key = tiktokClientKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else {
            throw SocialAPIError.missingClientConfig("Renseigne d'abord ta Client Key TikTok for Developers (gratuit).")
        }

        let verifier = OAuthPKCEHelper.generateCodeVerifier()
        let challenge = OAuthPKCEHelper.codeChallenge(for: verifier)
        let state = UUID().uuidString

        var comps = URLComponents(string: "https://www.tiktok.com/v2/auth/authorize/")!
        comps.queryItems = [
            URLQueryItem(name: "client_key", value: key),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "scope", value: "user.info.basic,user.info.stats,video.list,video.upload,video.publish"),
            URLQueryItem(name: "redirect_uri", value: Self.tiktokRedirectURI),
            URLQueryItem(name: "state", value: state),
            URLQueryItem(name: "code_challenge", value: challenge),
            URLQueryItem(name: "code_challenge_method", value: "S256")
        ]

        let callbackURL = try await startWebAuth(url: comps.url!, callbackScheme: Self.callbackScheme)
        guard let code = URLComponents(url: callbackURL, resolvingAgainstBaseURL: false)?
            .queryItems?.first(where: { $0.name == "code" })?.value else {
            throw SocialAPIError.invalidCallback
        }

        var req = URLRequest(url: URL(string: "https://open.tiktokapis.com/v2/oauth/token/")!)
        req.httpMethod = "POST"
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        var params = [
            "client_key": key,
            "code": code,
            "grant_type": "authorization_code",
            "redirect_uri": Self.tiktokRedirectURI,
            "code_verifier": verifier
        ]
        if !tiktokClientSecret.isEmpty {
            params["client_secret"] = tiktokClientSecret
        }
        req.httpBody = formEncode(params)

        let (data, resp) = try await URLSession.shared.data(for: req)
        try validateHTTP(resp, data: data)

        struct TikTokTokenResp: Decodable {
            let access_token: String
            let refresh_token: String?
            let expires_in: Double
            let open_id: String?
        }
        let decoded = try JSONDecoder().decode(TikTokTokenResp.self, from: data)
        let tokens = SocialOAuthTokenSet(
            accessToken: decoded.access_token,
            refreshToken: decoded.refresh_token,
            expiresAt: Date().addingTimeInterval(decoded.expires_in),
            openId: decoded.open_id
        )
        try await saveTokens(tokens, for: .tiktokOAuthTokens)
        isTikTokConnected = true
        try? await syncTikTokAnalytics()
    }

    private func validTikTokAccessToken() async throws -> String {
        guard var tokens = await loadTokens(for: .tiktokOAuthTokens) else {
            throw SocialAPIError.notConnected("TikTok")
        }
        if !tokens.isExpired { return tokens.accessToken }
        guard let refresh = tokens.refreshToken, !tiktokClientKey.isEmpty else {
            throw SocialAPIError.notConnected("TikTok (reconnecte-toi)")
        }

        var req = URLRequest(url: URL(string: "https://open.tiktokapis.com/v2/oauth/token/")!)
        req.httpMethod = "POST"
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        var params = [
            "client_key": tiktokClientKey,
            "grant_type": "refresh_token",
            "refresh_token": refresh
        ]
        if !tiktokClientSecret.isEmpty { params["client_secret"] = tiktokClientSecret }
        req.httpBody = formEncode(params)

        let (data, resp) = try await URLSession.shared.data(for: req)
        try validateHTTP(resp, data: data)

        struct RefResp: Decodable {
            let access_token: String
            let refresh_token: String?
            let expires_in: Double
        }
        let refreshed = try JSONDecoder().decode(RefResp.self, from: data)
        tokens.accessToken = refreshed.access_token
        if let r = refreshed.refresh_token { tokens.refreshToken = r }
        tokens.expiresAt = Date().addingTimeInterval(refreshed.expires_in)
        try await saveTokens(tokens, for: .tiktokOAuthTokens)
        return tokens.accessToken
    }

    // MARK: - 5. Real Direct Upload to TikTok (Content Posting API v2 — Inbox Draft or Direct Post)

    func uploadTikTokVideo(
        videoURL: URL,
        caption: String,
        mode: TikTokUploadMode = .inboxDraft
    ) async throws -> String {
        isUploading = true
        uploadStatusText = "Initialisation upload TikTok API v2…"
        defer { isUploading = false }

        let token = try await validTikTokAccessToken()
        let size = try await Self.videoFileSize(at: videoURL)

        let endpoint = mode == .directPost
            ? "https://open.tiktokapis.com/v2/post/publish/video/init/"
            : "https://open.tiktokapis.com/v2/post/publish/inbox/video/init/"

        var payload: [String: Any] = [
            "source_info": [
                "source": "FILE_UPLOAD",
                "video_size": size,
                "chunk_size": size,
                "total_chunk_count": 1
            ]
        ]
        if mode == .directPost {
            payload["post_info"] = [
                "title": String(caption.prefix(2000)),
                "privacy_level": "PUBLIC_TO_EVERYONE",
                "disable_duet": false,
                "disable_comment": false,
                "disable_stitch": false
            ]
        }

        var initReq = URLRequest(url: URL(string: endpoint)!)
        initReq.httpMethod = "POST"
        initReq.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        initReq.setValue("application/json; charset=UTF-8", forHTTPHeaderField: "Content-Type")
        initReq.httpBody = try JSONSerialization.data(withJSONObject: payload)

        let (initData, initResp) = try await URLSession.shared.data(for: initReq)
        try validateHTTP(initResp, data: initData)

        struct InitResp: Decodable {
            struct Inner: Decodable {
                let publish_id: String
                let upload_url: String
            }
            let data: Inner?
        }
        guard let inner = try JSONDecoder().decode(InitResp.self, from: initData).data,
              let uploadURL = URL(string: inner.upload_url) else {
            throw SocialAPIError.missingUploadURL
        }

        uploadStatusText = "Envoi du MP4 vers TikTok (\(max(1, size / 1_048_576)) Mo)…"
        var putReq = URLRequest(url: uploadURL)
        putReq.httpMethod = "PUT"
        putReq.setValue("video/mp4", forHTTPHeaderField: "Content-Type")
        putReq.setValue("\(size)", forHTTPHeaderField: "Content-Length")
        putReq.setValue("bytes 0-\(size - 1)/\(size)", forHTTPHeaderField: "Content-Range")
        putReq.timeoutInterval = 300

        let (putData, putResp) = try await URLSession.shared.upload(for: putReq, fromFile: videoURL)
        try validateHTTP(putResp, data: putData)

        uploadStatusText = mode == .inboxDraft
            ? "Envoyé dans tes brouillons TikTok ✓"
            : "Publié directement sur TikTok ✓"
        try? await syncTikTokAnalytics()
        return inner.publish_id
    }

    // MARK: - 6. Real TikTok Profile & Video Analytics Sync (Display API v2)

    func syncTikTokAnalytics() async throws {
        let token = try await validTikTokAccessToken()

        // 1. User profile stats
        var uReq = URLRequest(url: URL(string: "https://open.tiktokapis.com/v2/user/info/?fields=open_id,display_name,follower_count,following_count,likes_count,video_count")!)
        uReq.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        let (uData, uResp) = try await URLSession.shared.data(for: uReq)
        try validateHTTP(uResp, data: uData)

        struct UserResp: Decodable {
            struct DataObj: Decodable {
                struct User: Decodable {
                    let display_name: String?
                    let follower_count: Int?
                    let likes_count: Int?
                    let video_count: Int?
                }
                let user: User?
            }
            let data: DataObj?
        }

        var profile = SocialChannelProfileStats(
            platform: .tiktok,
            displayName: "TikTok",
            followersCount: 0,
            totalViewsCount: 0,
            totalLikesCount: 0,
            videoCount: 0
        )
        if let u = try? JSONDecoder().decode(UserResp.self, from: uData).data?.user {
            profile.displayName = u.display_name ?? "TikTok"
            profile.followersCount = u.follower_count ?? 0
            profile.totalLikesCount = u.likes_count ?? 0
            profile.videoCount = u.video_count ?? 0
        }

        // 2. Latest 20 videos stats
        var vReq = URLRequest(url: URL(string: "https://open.tiktokapis.com/v2/video/list/?fields=id,title,create_time,cover_image_url,view_count,like_count,comment_count,share_count")!)
        vReq.httpMethod = "POST"
        vReq.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        vReq.setValue("application/json", forHTTPHeaderField: "Content-Type")
        vReq.httpBody = try JSONSerialization.data(withJSONObject: ["max_count": 20])

        var metrics: [SocialRemoteVideoMetric] = []
        if let (vData, vResp) = try? await URLSession.shared.data(for: vReq),
           (vResp as? HTTPURLResponse)?.statusCode == 200 {
            struct VListResp: Decodable {
                struct DataObj: Decodable {
                    struct Vid: Decodable {
                        let id: String
                        let title: String?
                        let create_time: Double?
                        let cover_image_url: String?
                        let view_count: Int?
                        let like_count: Int?
                        let comment_count: Int?
                        let share_count: Int?
                    }
                    let videos: [Vid]?
                }
                let data: DataObj?
            }
            let vids = (try? JSONDecoder().decode(VListResp.self, from: vData))?.data?.videos ?? []
            metrics = vids.map { v in
                SocialRemoteVideoMetric(
                    id: v.id,
                    platform: .tiktok,
                    title: (v.title?.isEmpty == false ? v.title! : "TikTok #\(v.id.prefix(6))"),
                    publishedAt: Date(timeIntervalSince1970: v.create_time ?? Date().timeIntervalSince1970),
                    views: v.view_count ?? 0,
                    likes: v.like_count ?? 0,
                    comments: v.comment_count ?? 0,
                    shares: v.share_count ?? 0,
                    thumbnailURL: v.cover_image_url,
                    watchURL: nil
                )
            }
            profile.totalViewsCount = metrics.reduce(0) { $0 + $1.views }
        }

        analytics.tiktokProfile = profile
        analytics.tiktokVideos = metrics
        saveCachedAnalytics()
    }

    func syncAllConnectedAnalytics() async {
        isSyncingAnalytics = true
        lastErrorMessage = nil
        defer { isSyncingAnalytics = false }

        if isYouTubeConnected {
            do { try await syncYouTubeAnalytics() }
            catch { lastErrorMessage = "YouTube : \(error.localizedDescription)" }
        }
        if isTikTokConnected {
            do { try await syncTikTokAnalytics() }
            catch { lastErrorMessage = "TikTok : \(error.localizedDescription)" }
        }
    }

    // MARK: - Helpers

    private func startWebAuth(url: URL, callbackScheme: String) async throws -> URL {
        try await withCheckedThrowingContinuation { continuation in
            let session = ASWebAuthenticationSession(url: url, callbackURLScheme: callbackScheme) { [weak self] callbackURL, error in
                self?.activeAuthSession = nil
                if let error {
                    let nsErr = error as NSError
                    if nsErr.domain == ASWebAuthenticationSessionErrorDomain && nsErr.code == ASWebAuthenticationSessionError.canceledLogin.rawValue {
                        continuation.resume(throwing: SocialAPIError.authCancelled)
                    } else {
                        continuation.resume(throwing: error)
                    }
                    return
                }
                guard let callbackURL else {
                    continuation.resume(throwing: SocialAPIError.invalidCallback)
                    return
                }
                continuation.resume(returning: callbackURL)
            }
            session.presentationContextProvider = authAnchor
            session.prefersEphemeralWebBrowserSession = false
            self.activeAuthSession = session
            session.start()
        }
    }

    private func validateHTTP(_ response: URLResponse, data: Data) throws {
        guard let http = response as? HTTPURLResponse else { return }
        guard (200...299).contains(http.statusCode) else {
            let body = String(data: data.prefix(300), encoding: .utf8) ?? ""
            throw SocialAPIError.httpError(http.statusCode, body)
        }
    }

    private func formEncode(_ params: [String: String]) -> Data? {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-._~"))
        let str = params.map { k, v in
            let ek = k.addingPercentEncoding(withAllowedCharacters: allowed) ?? k
            let ev = v.addingPercentEncoding(withAllowedCharacters: allowed) ?? v
            return "\(ek)=\(ev)"
        }.joined(separator: "&")
        return str.data(using: .utf8)
    }

    private func saveTokens(_ tokens: SocialOAuthTokenSet, for key: KeychainKey) async throws {
        let data = try JSONEncoder().encode(tokens)
        try await KeychainManager.shared.saveData(data, for: key)
    }

    private func loadTokens(for key: KeychainKey) async -> SocialOAuthTokenSet? {
        guard let data = await KeychainManager.shared.readData(for: key) else { return nil }
        return try? JSONDecoder().decode(SocialOAuthTokenSet.self, from: data)
    }

    private func loadCachedAnalytics() {
        guard let data = try? Data(contentsOf: analyticsCacheURL),
              let decoded = try? JSONDecoder().decode(SocialAnalyticsCache.self, from: data) else { return }
        analytics = decoded
    }

    private func saveCachedAnalytics() {
        if let data = try? JSONEncoder().encode(analytics) {
            try? data.write(to: analyticsCacheURL, options: .atomic)
        }
    }
}
