import Foundation
import Network
import AVFoundation
import CoreImage
import UIKit
import Photos
import QuartzCore

// MARK: - Live Booster & Quotes Profitability State

struct OBSLiveHit: Codable, Identifiable, Equatable {
    let id: UUID
    let cardName: String
    let setName: String
    let quoteEUR: Double
    let timestamp: Date
}

struct OBSLiveOverlayState: Codable, Equatable {
    var boosterTitle: String = "Booster 30e Anniversaire"
    var boosterStartPriceEUR: Double = 5.50
    var boostersCount: Int = 1
    var hits: [OBSLiveHit] = []
    var updatedAt: Date = Date()

    var totalCostEUR: Double {
        max(0, boosterStartPriceEUR) * Double(max(1, boostersCount))
    }

    var totalQuotesEUR: Double {
        hits.reduce(0) { $0 + max(0, $1.quoteEUR) }
    }

    var netProfitEUR: Double {
        totalQuotesEUR - totalCostEUR
    }

    var isProfitable: Bool {
        netProfitEUR >= 0
    }

    var roiPercent: Double {
        guard totalCostEUR > 0 else { return 0 }
        return (netProfitEUR / totalCostEUR) * 100.0
    }
}

// MARK: - Local Wi-Fi HTTP Server for OBS Studio Browser Source (NWListener, 0€, Port 8787)

@MainActor
final class OBSLocalHTTPServer: ObservableObject {
    static let shared = OBSLocalHTTPServer()

    @Published var isRunning: Bool = false
    @Published var port: UInt16 = 8787
    @Published var localIPAddress: String = "192.168.1.X"
    @Published var state: OBSLiveOverlayState = OBSLiveOverlayState()
    @Published var lastError: String? = nil

    private var listener: NWListener?
    private let queue = DispatchQueue(label: "com.pokevault.obs.httpserver")
    private nonisolated(unsafe) var latestJSONPayload: Data = Data("{}".utf8)

    var overlayURLString: String {
        "http://\(localIPAddress):\(port)/overlay"
    }

    var jsonURLString: String {
        "http://\(localIPAddress):\(port)/api/state.json"
    }

    func updateState(_ newState: OBSLiveOverlayState) {
        var copy = newState
        copy.updatedAt = Date()
        state = copy
        syncPayload()
    }

    private func syncPayload() {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let payload: [String: Any] = [
            "boosterTitle": state.boosterTitle,
            "boosterStartPriceEUR": state.boosterStartPriceEUR,
            "boostersCount": state.boostersCount,
            "totalCostEUR": state.totalCostEUR,
            "totalQuotesEUR": state.totalQuotesEUR,
            "netProfitEUR": state.netProfitEUR,
            "roiPercent": state.roiPercent,
            "isProfitable": state.isProfitable,
            "hitsCount": state.hits.count,
            "lastHitName": state.hits.first?.cardName ?? "",
            "lastHitQuoteEUR": state.hits.first?.quoteEUR ?? 0.0,
            "hits": state.hits.prefix(5).map { [
                "name": $0.cardName,
                "set": $0.setName,
                "quoteEUR": $0.quoteEUR
            ] }
        ]
        if let data = try? JSONSerialization.data(withJSONObject: payload, options: []) {
            latestJSONPayload = data
        }
    }

    func start(port: UInt16 = 8787) {
        stop()
        self.port = port
        self.localIPAddress = Self.deviceWiFiIPAddress() ?? "192.168.1.X"
        syncPayload()

        guard let nwPort = NWEndpoint.Port(rawValue: port) else { return }
        do {
            let listener = try NWListener(using: .tcp, on: nwPort)
            listener.stateUpdateHandler = { [weak self] newState in
                Task { @MainActor in
                    switch newState {
                    case .ready:
                        self?.isRunning = true
                        self?.lastError = nil
                    case .failed(let err):
                        self?.isRunning = false
                        self?.lastError = err.localizedDescription
                    case .cancelled:
                        self?.isRunning = false
                    default:
                        break
                    }
                }
            }
            listener.newConnectionHandler = { [weak self] conn in
                self?.handle(connection: conn)
            }
            listener.start(queue: queue)
            self.listener = listener
        } catch {
            self.lastError = error.localizedDescription
            self.isRunning = false
        }
    }

    func stop() {
        listener?.cancel()
        listener = nil
        isRunning = false
    }

    private nonisolated func handle(connection: NWConnection) {
        connection.start(queue: queue)
        connection.receive(minimumIncompleteLength: 1, maximumLength: 8192) { [weak self] data, _, _, _ in
            guard let self else {
                connection.cancel()
                return
            }
            let reqStr = data.flatMap { String(data: $0, encoding: .utf8) } ?? ""
            let firstLine = reqStr.components(separatedBy: "\r\n").first ?? ""
            let path = firstLine.components(separatedBy: " ").dropFirst().first ?? "/overlay"

            let responseData: Data
            if path.hasPrefix("/api/state") {
                responseData = Self.httpResponse(
                    contentType: "application/json; charset=utf-8",
                    body: self.latestJSONPayload
                )
            } else {
                let html = Self.verticalOBSOverlayHTML()
                responseData = Self.httpResponse(
                    contentType: "text/html; charset=utf-8",
                    body: Data(html.utf8)
                )
            }

            connection.send(content: responseData, completion: .contentProcessed { _ in
                connection.cancel()
            })
        }
    }

    private nonisolated static func httpResponse(contentType: String, body: Data) -> Data {
        let headers = [
            "HTTP/1.1 200 OK",
            "Content-Type: \(contentType)",
            "Content-Length: \(body.count)",
            "Access-Control-Allow-Origin: *",
            "Cache-Control: no-cache, no-store",
            "Connection: close",
            "",
            ""
        ].joined(separator: "\r\n")
        var data = Data(headers.utf8)
        data.append(body)
        return data
    }

    /// Compact Top-Right 9:16 Transparent HTML Overlay for OBS Studio Browser Source (1080x1920)
    nonisolated static func verticalOBSOverlayHTML() -> String {
        """
        <!DOCTYPE html>
        <html lang="fr">
        <head>
        <meta charset="utf-8" />
        <meta name="viewport" content="width=device-width, initial-scale=1.0" />
        <title>PokéVault Ultra OBS Overlay 9:16</title>
        <style>
          * { box-sizing: border-box; margin: 0; padding: 0; }
          html, body {
            width: 1080px; height: 1920px;
            background: transparent;
            overflow: hidden;
            font-family: -apple-system, BlinkMacSystemFont, "SF Pro Display", "Segoe UI", sans-serif;
          }
          .hud {
            position: fixed;
            top: 42px;
            right: 34px;
            width: 340px;
            background: rgba(10, 12, 18, 0.78);
            backdrop-filter: blur(12px);
            border: 1.5px solid rgba(255,255,255,0.16);
            border-radius: 18px;
            padding: 14px 16px;
            color: #F4F5F7;
            box-shadow: 0 12px 32px rgba(0,0,0,0.45);
          }
          .brand {
            font-size: 13px; font-weight: 700; letter-spacing: 1px;
            color: #8A8F9E; text-transform: uppercase;
            display: flex; justify-content: space-between; align-items: center;
            margin-bottom: 8px;
          }
          .pill {
            font-size: 12px; font-weight: 800; padding: 3px 9px; border-radius: 999px;
          }
          .pill.ok { background: rgba(52, 211, 153, 0.22); color: #34D399; }
          .pill.ko { background: rgba(248, 113, 113, 0.22); color: #F87171; }
          .row {
            display: flex; justify-content: space-between; align-items: baseline;
            font-size: 17px; margin: 4px 0;
          }
          .label { color: #A0A6B8; font-size: 14px; }
          .val { font-weight: 800; font-variant-numeric: tabular-nums; }
          .net {
            margin-top: 8px; padding-top: 8px;
            border-top: 1px solid rgba(255,255,255,0.12);
            display: flex; justify-content: space-between; align-items: baseline;
          }
          .net .val { font-size: 22px; }
          .pos { color: #34D399; }
          .neg { color: #F87171; }
          .last-hit {
            margin-top: 8px; font-size: 13px; color: #C5CAE0;
            white-space: nowrap; overflow: hidden; text-overflow: ellipsis;
          }
        </style>
        </head>
        <body>
          <div class="hud">
            <div class="brand">
              <span id="title">BOOSTER</span>
              <span id="badge" class="pill ko">EN COURS</span>
            </div>
            <div class="row"><span class="label">Prix départ</span><span id="cost" class="val">0,00 €</span></div>
            <div class="row"><span class="label">Cotes hits</span><span id="quotes" class="val">0,00 €</span></div>
            <div class="net">
              <span class="label">Bilan</span>
              <span id="net" class="val neg">0,00 €</span>
            </div>
            <div id="lastHit" class="last-hit">En attente d'un hit…</div>
          </div>
          <script>
            function fmt(v) { return (Number(v) || 0).toFixed(2).replace('.', ',') + ' €'; }
            async function poll() {
              try {
                const res = await fetch('/api/state.json', { cache: 'no-store' });
                const s = await res.json();
                document.getElementById('title').textContent = (s.boosterTitle || 'BOOSTER') + (s.boostersCount > 1 ? ' ×' + s.boostersCount : '');
                document.getElementById('cost').textContent = fmt(s.totalCostEUR);
                document.getElementById('quotes').textContent = fmt(s.totalQuotesEUR);
                const netEl = document.getElementById('net');
                const badgeEl = document.getElementById('badge');
                const net = Number(s.netProfitEUR) || 0;
                netEl.textContent = (net >= 0 ? '+' : '') + fmt(net);
                netEl.className = 'val ' + (net >= 0 ? 'pos' : 'neg');
                badgeEl.textContent = net >= 0 ? 'RENTABLE' : 'EN COURS';
                badgeEl.className = 'pill ' + (net >= 0 ? 'ok' : 'ko');
                document.getElementById('lastHit').textContent = s.lastHitName
                  ? ('Dernier hit : ' + s.lastHitName + ' (' + fmt(s.lastHitQuoteEUR) + ')')
                  : 'Hits : ' + (s.hitsCount || 0);
              } catch (e) {}
            }
            poll();
            setInterval(poll, 400);
          </script>
        </body>
        </html>
        """
    }

    static func deviceWiFiIPAddress() -> String? {
        var address: String?
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let firstAddr = ifaddr else { return nil }
        defer { freeifaddrs(ifaddr) }

        for ptr in sequence(first: firstAddr, next: { $0.pointee.ifa_next }) {
            let interface = ptr.pointee
            let addrFamily = interface.ifa_addr.pointee.sa_family
            if addrFamily == UInt8(AF_INET) {
                let name = String(cString: interface.ifa_name)
                if name == "en0" || name == "en1" {
                    var hostname = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                    getnameinfo(
                        interface.ifa_addr,
                        socklen_t(interface.ifa_addr.pointee.sa_len),
                        &hostname,
                        socklen_t(hostname.count),
                        nil,
                        socklen_t(0),
                        NI_NUMERICHOST
                    )
                    address = String(cString: hostname)
                    break
                }
            }
        }
        return address
    }

    static func obsSetupPromptText(overlayURL: String) -> String {
        """
        PROMPT / CONFIG OBS STUDIO VERTICAL 9:16 ↔ POKÉVAULT ULTRA (0 €)

        1. PROFIL OBS VERTICAL TIKTOK (9:16) :
           - Paramètres → Vidéo :
             • Résolution de base (canevas) : 1080x1920
             • Résolution de sortie (mise à l'échelle) : 1080x1920
             • Valeurs courantes de FPS : 60 (ou 30)
           - Paramètres → Sortie :
             • Encodeur : NVENC H.264 (ou x264) · Débit vidéo : 6000 Kbps · Audio : 160 Kbps

        2. LIEN DIRECT POKÉVAULT ULTRA → OBS STUDIO (WI-FI LOCAL) :
           - Vérifie que ton iPhone et ton PC sont sur le même Wi-Fi.
           - Dans PokéVault Ultra → Outils → Vidéo Cotes & Pont OBS → Active « Serveur OBS Wi-Fi ».
           - Dans OBS Studio → Sources → + → Navigateur (Browser Source) :
             • Nom : PokéVault HUD Cotes
             • URL : \(overlayURL)
             • Largeur : 1080 | Hauteur : 1920
             • CSS personnalisé : body { background-color: rgba(0, 0, 0, 0); margin: 0px auto; overflow: hidden; }
             • Cocher « Actualiser le navigateur lorsque la scène devient active »

        3. CAMÉRA IPHONE EN VERTICAL :
           - Ajoute ta caméra PC ou ton iPhone (Camo / EpocCam / Iriun / câble USB) en dessous de la source « PokéVault HUD Cotes ».
           - Dès que tu renseignes le prix du booster et ajoutes un hit dans PokéVault Ultra, le petit encart en haut à droite sur OBS se met à jour en direct (Prix départ · Cotes · Bilan RENTABLE / EN COURS).
        """
    }
}

// MARK: - Native Video Burn-In Exporter (Small Top-Right Quotes & Booster Profitability Filter)

enum VideoHUDBurnInExporter {
    /// Burns the compact top-right Booster Price / Quotes / Profitability HUD directly into the recorded 9:16 MP4.
    static func exportVideoWithTopRightHUD(
        sourceURL: URL,
        state: OBSLiveOverlayState
    ) async throws -> URL {
        let asset = AVURLAsset(url: sourceURL)
        let composition = AVMutableComposition()

        guard let sourceVideoTrack = try await asset.loadTracks(withMediaType: .video).first else {
            throw NSError(domain: "PokeVaultVideoHUD", code: 1, userInfo: [NSLocalizedDescriptionKey: "Piste vidéo introuvable"])
        }
        let duration = try await asset.load(.duration)
        let naturalSize = try await sourceVideoTrack.load(.naturalSize)
        let preferredTransform = try await sourceVideoTrack.load(.preferredTransform)

        guard let compVideoTrack = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) else {
            throw NSError(domain: "PokeVaultVideoHUD", code: 2, userInfo: [NSLocalizedDescriptionKey: "Impossible de créer la piste vidéo"])
        }
        try compVideoTrack.insertTimeRange(CMTimeRange(start: .zero, duration: duration), of: sourceVideoTrack, at: .zero)

        if let sourceAudioTrack = try? await asset.loadTracks(withMediaType: .audio).first,
           let compAudioTrack = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) {
            try? compAudioTrack.insertTimeRange(CMTimeRange(start: .zero, duration: duration), of: sourceAudioTrack, at: .zero)
        }

        // Compute display size after orientation transform (ensures portrait 9:16)
        let transformedRect = CGRect(origin: .zero, size: naturalSize).applying(preferredTransform)
        let renderSize = CGSize(width: abs(transformedRect.width), height: abs(transformedRect.height))

        let videoComposition = AVMutableVideoComposition()
        videoComposition.renderSize = renderSize
        videoComposition.frameDuration = CMTime(value: 1, timescale: 30)

        let instruction = AVMutableVideoCompositionInstruction()
        instruction.timeRange = CMTimeRange(start: .zero, duration: duration)

        let layerInstruction = AVMutableVideoCompositionLayerInstruction(assetTrack: compVideoTrack)
        var fixedTransform = preferredTransform
        fixedTransform.tx -= transformedRect.origin.x
        fixedTransform.ty -= transformedRect.origin.y
        layerInstruction.setTransform(fixedTransform, at: .zero)
        instruction.layerInstructions = [layerInstruction]
        videoComposition.instructions = [instruction]

        // Build CoreAnimation top-right compact HUD overlay
        let parentLayer = CALayer()
        let videoLayer = CALayer()
        parentLayer.frame = CGRect(origin: .zero, size: renderSize)
        videoLayer.frame = CGRect(origin: .zero, size: renderSize)
        parentLayer.addSublayer(videoLayer)

        let hudLayer = makeTopRightHUDLayer(renderSize: renderSize, state: state)
        parentLayer.addSublayer(hudLayer)

        videoComposition.animationTool = AVVideoCompositionCoreAnimationTool(
            postProcessingAsVideoLayer: videoLayer,
            in: parentLayer
        )

        let outputURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("PokeVault_LiveHUD_\(Int(Date().timeIntervalSince1970)).mp4")
        try? FileManager.default.removeItem(at: outputURL)

        guard let exportSession = AVAssetExportSession(asset: composition, presetName: AVAssetExportPresetHighestQuality) else {
            throw NSError(domain: "PokeVaultVideoHUD", code: 3, userInfo: [NSLocalizedDescriptionKey: "Exporteur vidéo indisponible"])
        }
        exportSession.outputURL = outputURL
        exportSession.outputFileType = .mp4
        exportSession.videoComposition = videoComposition
        exportSession.shouldOptimizeForNetworkUse = true

        await exportSession.export()
        if exportSession.status == .completed {
            return outputURL
        }
        throw exportSession.error ?? NSError(domain: "PokeVaultVideoHUD", code: 4, userInfo: [NSLocalizedDescriptionKey: "Échec de l'incrustation vidéo"])
    }

    private static func makeTopRightHUDLayer(renderSize: CGSize, state: OBSLiveOverlayState) -> CALayer {
        // CoreAnimation origin in AVVideoCompositionCoreAnimationTool is bottom-left!
        // So top-right means high X and high Y.
        let scale = max(renderSize.width / 1080.0, 0.5)
        let hudW: CGFloat = 310 * scale
        let hudH: CGFloat = 148 * scale
        let marginRight: CGFloat = 28 * scale
        let marginTop: CGFloat = 56 * scale

        let box = CALayer()
        box.frame = CGRect(
            x: renderSize.width - hudW - marginRight,
            y: renderSize.height - hudH - marginTop,
            width: hudW,
            height: hudH
        )
        box.backgroundColor = UIColor(red: 0.05, green: 0.06, blue: 0.10, alpha: 0.80).cgColor
        box.cornerRadius = 16 * scale
        box.borderWidth = 1.5 * scale
        box.borderColor = (state.isProfitable
            ? UIColor(red: 0.20, green: 0.83, blue: 0.60, alpha: 0.85)
            : UIColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.25)).cgColor

        let statusText = state.isProfitable ? "RENTABLE" : "EN COURS"
        let sign = state.netProfitEUR >= 0 ? "+" : ""
        let header = "\(state.boosterTitle.prefix(18)) • \(statusText)"
        let line1 = String(format: "Départ : %.2f €  |  Cotes : %.2f €", state.totalCostEUR, state.totalQuotesEUR)
        let line2 = String(format: "Bilan : %@%.2f € (%.0f%%)", sign, state.netProfitEUR, state.roiPercent)
        let line3 = state.hits.first.map { String(format: "Top hit : %@ (%.2f €)", String($0.cardName.prefix(18)), $0.quoteEUR) } ?? "Hits : \(state.hits.count)"

        func addText(_ str: String, yFromTop: CGFloat, fontSize: CGFloat, bold: Bool, color: UIColor) {
            let tl = CATextLayer()
            tl.string = str
            tl.font = bold ? UIFont.boldSystemFont(ofSize: fontSize * scale) : UIFont.systemFont(ofSize: fontSize * scale, weight: .medium)
            tl.fontSize = fontSize * scale
            tl.foregroundColor = color.cgColor
            tl.contentsScale = 2.0
            tl.alignmentMode = .left
            tl.truncationMode = .end
            let h = (fontSize + 8) * scale
            tl.frame = CGRect(
                x: 14 * scale,
                y: hudH - yFromTop * scale - h,
                width: hudW - 28 * scale,
                height: h
            )
            box.addSublayer(tl)
        }

        addText(header, yFromTop: 12, fontSize: 15, bold: true, color: UIColor(white: 0.72, alpha: 1))
        addText(line1, yFromTop: 38, fontSize: 16, bold: false, color: .white)
        addText(
            line2,
            yFromTop: 68,
            fontSize: 21,
            bold: true,
            color: state.isProfitable
                ? UIColor(red: 0.20, green: 0.83, blue: 0.60, alpha: 1)
                : UIColor(red: 0.97, green: 0.44, blue: 0.44, alpha: 1)
        )
        addText(line3, yFromTop: 108, fontSize: 14, bold: false, color: UIColor(white: 0.80, alpha: 1))

        return box
    }

    static func saveVideoToPhotosLibrary(url: URL) async -> Bool {
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else { return false }
        return await withCheckedContinuation { continuation in
            PHPhotoLibrary.shared().performChanges({
                PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: url)
            }) { success, _ in
                continuation.resume(returning: success)
            }
        }
    }
}
