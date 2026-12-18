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
    var soundEnabled: Bool = true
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

    var progressToBreakEven: Double {
        guard totalCostEUR > 0 else { return totalQuotesEUR > 0 ? 1.0 : 0.0 }
        return min(1.0, max(0.0, totalQuotesEUR / totalCostEUR))
    }

    var topHits: [OBSLiveHit] {
        Array(hits.sorted { $0.quoteEUR > $1.quoteEUR }.prefix(3))
    }

    var recapText: String {
        let sign = netProfitEUR >= 0 ? "+" : ""
        let verdict = isProfitable ? "RENTABLE" : "PAS RENTABLE"
        let topStr = topHits.isEmpty
            ? "Aucun hit majeur"
            : topHits.map { "• \($0.cardName) : \(String(format: "%.2f €", $0.quoteEUR))" }.joined(separator: "\n")
        return """
        RECAP OUVERTURE POKEPOKA — \(boosterTitle) ×\(boostersCount)
        Coût départ : \(String(format: "%.2f €", totalCostEUR))
        Total cotes : \(String(format: "%.2f €", totalQuotesEUR))
        Bilan : \(sign)\(String(format: "%.2f €", netProfitEUR)) (\(String(format: "%.0f%%", roiPercent))) — \(verdict)

        Top Hits :
        \(topStr)

        pokepoka.com · FR · KR · Scellés
        """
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

    // Cloud 4G/5G Relay (0€, zero-config HTTPS via ntfy.sh SSE — works without Wi-Fi or local IP!)
    @Published var isCloudRelayEnabled: Bool = true
    @Published var cloudChannel: String = "pokepoka-live-94010-bmk"
    @Published var lastCloudSyncAt: Date? = nil
    @Published var cloudRelayError: String? = nil

    private var listener: NWListener?
    private var cloudPushTask: Task<Void, Never>?
    private let queue = DispatchQueue(label: "com.pokevault.obs.httpserver")
    private let mjpegLock = NSLock()
    private nonisolated(unsafe) var mjpegClients: [ObjectIdentifier: NWConnection] = [:]
    private nonisolated(unsafe) var mjpegBusyClients: Set<ObjectIdentifier> = []
    private nonisolated(unsafe) var latestJSONPayload: Data = Data("{}".utf8)

    nonisolated var hasActiveVideoClients: Bool {
        mjpegLock.lock()
        let active = !mjpegClients.isEmpty
        mjpegLock.unlock()
        return active
    }

    var cameraStreamURLString: String {
        "http://\(localIPAddress):\(port)/camera"
    }

    /// Broadcasts a live 9:16 JPEG camera frame (~25 FPS) directly to OBS Studio MJPEG clients.
    nonisolated func pushLiveCameraJPEG(_ jpegData: Data) {
        mjpegLock.lock()
        let snapshot = mjpegClients
        mjpegLock.unlock()
        guard !snapshot.isEmpty else { return }

        let header = "--pokevaultframe\r\nContent-Type: image/jpeg\r\nContent-Length: \(jpegData.count)\r\n\r\n"
        var chunk = Data(header.utf8)
        chunk.append(jpegData)
        chunk.append(Data("\r\n".utf8))

        for (id, conn) in snapshot {
            mjpegLock.lock()
            let busy = mjpegBusyClients.contains(id)
            if !busy { mjpegBusyClients.insert(id) }
            mjpegLock.unlock()
            if busy { continue }

            conn.send(content: chunk, completion: .contentProcessed { [weak self] err in
                guard let self else { return }
                self.mjpegLock.lock()
                self.mjpegBusyClients.remove(id)
                if err != nil {
                    self.mjpegClients.removeValue(forKey: id)
                }
                self.mjpegLock.unlock()
                if err != nil {
                    conn.cancel()
                }
            })
        }
    }

    var overlayURLString: String {
        "http://\(localIPAddress):\(port)/overlay"
    }

    var tiktokOverlayURLString: String {
        "http://\(localIPAddress):\(port)/tiktok"
    }

    var jsonURLString: String {
        "http://\(localIPAddress):\(port)/api/state.json"
    }

    var cloudEndpointURLString: String {
        let safe = cloudChannel
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: " ", with: "-")
        return "https://ntfy.sh/\(safe.isEmpty ? "pokepoka-live-94010-bmk" : safe)"
    }

    func updateState(_ newState: OBSLiveOverlayState) {
        var copy = newState
        copy.updatedAt = Date()
        state = copy
        syncPayload()
        if isCloudRelayEnabled {
            scheduleCloudPush()
        }
    }

    func pushToCloudNow() {
        syncPayload()
        scheduleCloudPush(immediate: true)
    }

    private func scheduleCloudPush(immediate: Bool = false) {
        cloudPushTask?.cancel()
        let payloadData = latestJSONPayload
        let urlStr = cloudEndpointURLString
        cloudPushTask = Task { [weak self] in
            if !immediate {
                try? await Task.sleep(nanoseconds: 400_000_000)
            }
            guard !Task.isCancelled, let url = URL(string: urlStr) else { return }
            var req = URLRequest(url: url)
            req.httpMethod = "POST"
            req.setValue("yes", forHTTPHeaderField: "Cache")
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = payloadData
            req.timeoutInterval = 8
            do {
                let (_, resp) = try await URLSession.shared.data(for: req)
                if let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode) {
                    self?.lastCloudSyncAt = Date()
                    self?.cloudRelayError = nil
                } else {
                    self?.cloudRelayError = "Relais Cloud occupé"
                }
            } catch {
                if !Task.isCancelled {
                    self?.cloudRelayError = error.localizedDescription
                }
            }
        }
    }

    private func syncPayload() {
        let payload: [String: Any] = [
            "boosterTitle": state.boosterTitle,
            "boosterStartPriceEUR": state.boosterStartPriceEUR,
            "boostersCount": state.boostersCount,
            "totalCostEUR": state.totalCostEUR,
            "totalQuotesEUR": state.totalQuotesEUR,
            "netProfitEUR": state.netProfitEUR,
            "roiPercent": state.roiPercent,
            "progressToBreakEven": state.progressToBreakEven,
            "isProfitable": state.isProfitable,
            "soundEnabled": state.soundEnabled,
            "hitsCount": state.hits.count,
            "latestHitId": state.hits.first?.id.uuidString ?? "",
            "lastHitName": state.hits.first?.cardName ?? "",
            "lastHitQuoteEUR": state.hits.first?.quoteEUR ?? 0.0,
            "topHits": state.topHits.map { [
                "id": $0.id.uuidString,
                "name": $0.cardName,
                "set": $0.setName,
                "quoteEUR": $0.quoteEUR
            ] },
            "hits": state.hits.prefix(8).map { [
                "id": $0.id.uuidString,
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
        mjpegLock.lock()
        let clients = mjpegClients.values
        mjpegClients.removeAll()
        mjpegBusyClients.removeAll()
        mjpegLock.unlock()
        for conn in clients {
            conn.cancel()
        }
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
            if path.hasPrefix("/stream.mjpg") {
                let header = [
                    "HTTP/1.1 200 OK",
                    "Content-Type: multipart/x-mixed-replace; boundary=pokevaultframe",
                    "Cache-Control: no-cache, no-store, must-revalidate",
                    "Pragma: no-cache",
                    "Access-Control-Allow-Origin: *",
                    "Connection: keep-alive",
                    "",
                    ""
                ].joined(separator: "\r\n")
                let clientId = ObjectIdentifier(connection)
                connection.send(content: Data(header.utf8), completion: .contentProcessed { [weak self] err in
                    guard let self else { return }
                    if err != nil {
                        connection.cancel()
                        return
                    }
                    self.mjpegLock.lock()
                    self.mjpegClients[clientId] = connection
                    self.mjpegLock.unlock()
                })
                return
            } else if path.hasPrefix("/camera") {
                let html = Self.liveCameraOBSHTML()
                responseData = Self.httpResponse(
                    contentType: "text/html; charset=utf-8",
                    body: Data(html.utf8)
                )
            } else if path.hasPrefix("/api/state") {
                responseData = Self.httpResponse(
                    contentType: "application/json; charset=utf-8",
                    body: self.latestJSONPayload
                )
            } else if path.hasPrefix("/tiktok") {
                let html = Self.verticalOBSOverlayHTML(tiktokMode: true)
                responseData = Self.httpResponse(
                    contentType: "text/html; charset=utf-8",
                    body: Data(html.utf8)
                )
            } else {
                let html = Self.verticalOBSOverlayHTML(tiktokMode: false)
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

    /// Full-bleed 9:16 Live Camera HTML wrapper for OBS Browser Source (auto-reconnects if iPhone is replugged)
    nonisolated static func liveCameraOBSHTML() -> String {
        """
        <!DOCTYPE html>
        <html lang="fr">
        <head>
        <meta charset="utf-8" />
        <title>PokéVault Live Camera 9:16</title>
        <style>
          * { margin: 0; padding: 0; box-sizing: border-box; }
          html, body { width: 1080px; height: 1920px; background: #070B14; overflow: hidden; }
          img { width: 1080px; height: 1920px; object-fit: cover; display: block; }
        </style>
        </head>
        <body>
          <img id="cam" src="/stream.mjpg" alt="PokéVault Camera" />
          <script>
            const img = document.getElementById('cam');
            function reconnect() {
              img.src = '/stream.mjpg?t=' + Date.now();
            }
            img.onerror = () => setTimeout(reconnect, 1000);
          </script>
        </body>
        </html>
        """
    }

    /// Compact Top-Right 9:16 Transparent HTML Overlay for OBS Studio Browser Source (1080x1920)
    /// Includes Profitability Gauge, Right-side Card Quotes, Top 3 Hits, GROS HIT (>20€), MAXI HIT (>50€) & WebAudio Gling/Jackpot sounds!
    nonisolated static func verticalOBSOverlayHTML(tiktokMode: Bool = false) -> String {
        let modeFlag = tiktokMode ? "true" : "false"
        return """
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
          .right-stack {
            position: fixed;
            top: 44px;
            right: 32px;
            width: 356px;
            display: flex;
            flex-direction: column;
            gap: 12px;
          }
          .hud {
            background: rgba(11, 15, 25, 0.84);
            backdrop-filter: blur(14px);
            border: 1.5px solid rgba(255,255,255,0.16);
            border-radius: 20px;
            padding: 16px 18px;
            color: #F4F5F7;
            box-shadow: 0 14px 36px rgba(0,0,0,0.5);
            transition: border-color 0.25s ease, box-shadow 0.25s ease;
          }
          .hud.rentable {
            border-color: rgba(52, 211, 153, 0.85);
            box-shadow: 0 14px 36px rgba(16, 185, 129, 0.28);
          }
          .brand {
            font-size: 13px; font-weight: 800; letter-spacing: 0.8px;
            color: #9CA3B8; text-transform: uppercase;
            display: flex; justify-content: space-between; align-items: center;
            margin-bottom: 10px;
          }
          .pill {
            font-size: 12px; font-weight: 900; padding: 4px 10px; border-radius: 999px;
          }
          .pill.ok { background: rgba(52, 211, 153, 0.24); color: #34D399; }
          .pill.ko { background: rgba(248, 113, 113, 0.24); color: #F87171; }
          .row {
            display: flex; justify-content: space-between; align-items: baseline;
            font-size: 18px; margin: 4px 0;
          }
          .label { color: #A0A6B8; font-size: 14px; font-weight: 600; }
          .val { font-weight: 800; font-variant-numeric: tabular-nums; }
          .gauge-wrap {
            margin: 10px 0 6px;
          }
          .gauge-head {
            display: flex; justify-content: space-between; font-size: 12px;
            color: #94A3B8; font-weight: 700; margin-bottom: 5px;
          }
          .gauge-track {
            width: 100%; height: 12px; border-radius: 999px;
            background: rgba(255,255,255,0.12); overflow: hidden;
          }
          .gauge-fill {
            height: 100%; width: 0%; border-radius: 999px;
            background: linear-gradient(90deg, #E11D48, #F59E0B);
            transition: width 0.35s cubic-bezier(.22,1,.36,1), background 0.3s ease;
          }
          .gauge-fill.ok {
            background: linear-gradient(90deg, #10B981, #34D399, #FACC15);
          }
          .net {
            margin-top: 8px; padding-top: 8px;
            border-top: 1px solid rgba(255,255,255,0.12);
            display: flex; justify-content: space-between; align-items: baseline;
          }
          .net .val { font-size: 24px; }
          .pos { color: #34D399; }
          .neg { color: #F87171; }
          .card-list {
            display: flex; flex-direction: column; gap: 7px;
          }
          .card-pill {
            display: flex; justify-content: space-between; align-items: center;
            background: rgba(11, 15, 25, 0.80);
            border: 1px solid rgba(255,255,255,0.14);
            border-radius: 14px;
            padding: 9px 13px;
            color: #F8FAFC;
            font-size: 15px; font-weight: 700;
            animation: slideIn 0.28s ease-out;
          }
          .card-pill.gros {
            border-color: rgba(250, 204, 21, 0.75);
            background: rgba(45, 32, 8, 0.88);
          }
          .card-pill.maxi {
            border-color: #FACC15;
            background: linear-gradient(135deg, rgba(225,29,72,0.92), rgba(245,158,11,0.92));
            box-shadow: 0 0 24px rgba(250,204,21,0.55);
          }
          .card-name {
            max-width: 220px; white-space: nowrap; overflow: hidden; text-overflow: ellipsis;
          }
          .card-price {
            font-weight: 900; color: #FACC15; font-variant-numeric: tabular-nums;
          }
          .card-pill.maxi .card-price { color: #FFFFFF; }
          .alert-banner {
            position: fixed;
            top: 420px; left: 50%;
            transform: translateX(-50%) scale(0.85);
            opacity: 0; pointer-events: none;
            padding: 22px 34px; border-radius: 26px;
            text-align: center; color: #FFFFFF;
            transition: all 0.3s cubic-bezier(.22,1,.36,1);
            z-index: 999;
          }
          .alert-banner.show {
            opacity: 1; transform: translateX(-50%) scale(1);
          }
          .alert-banner.gros {
            background: linear-gradient(135deg, #D97706, #FACC15);
            color: #0B0F19;
            box-shadow: 0 0 50px rgba(250,204,21,0.65);
          }
          .alert-banner.maxi {
            background: linear-gradient(135deg, #E11D48, #F59E0B, #FACC15);
            border: 3px solid #FFFFFF;
            box-shadow: 0 0 70px rgba(250,204,21,0.9);
          }
          .alert-tag { font-size: 20px; font-weight: 900; letter-spacing: 3px; text-transform: uppercase; }
          .alert-card { font-size: 38px; font-weight: 900; margin-top: 6px; }
          .alert-val { font-size: 46px; font-weight: 900; margin-top: 4px; }
          @keyframes slideIn {
            from { opacity: 0; transform: translateX(24px); }
            to { opacity: 1; transform: translateX(0); }
          }
        </style>
        </head>
        <body>
          <div class="right-stack">
            <div id="hud" class="hud">
              <div class="brand">
                <span id="title">BOOSTER</span>
                <span id="badge" class="pill ko">EN COURS</span>
              </div>
              <div class="row"><span class="label">Prix booster</span><span id="cost" class="val">0,00 €</span></div>
              <div class="row"><span class="label">Cotes tirées</span><span id="quotes" class="val">0,00 €</span></div>
              <div class="gauge-wrap">
                <div class="gauge-head">
                  <span>JAUGE RENTABILITÉ</span>
                  <span id="gaugePct">0%</span>
                </div>
                <div class="gauge-track"><div id="gaugeFill" class="gauge-fill"></div></div>
              </div>
              <div class="net">
                <span class="label">Bilan</span>
                <span id="net" class="val neg">0,00 €</span>
              </div>
            </div>
            <div id="cardList" class="card-list"></div>
          </div>

          <div id="alertBanner" class="alert-banner">
            <div id="alertTag" class="alert-tag">GROS HIT</div>
            <div id="alertCard" class="alert-card">Dracaufeu</div>
            <div id="alertVal" class="alert-val">+50,00 €</div>
          </div>

          <script>
            const TIKTOK_MODE = \(modeFlag);
            let lastSeenHitId = null;
            let initialized = false;
            let alertTimer = null;

            function fmt(v) { return (Number(v) || 0).toFixed(2).replace('.', ',') + ' €'; }

            // Petit son "gling" cristallin à chaque carte (< 50€)
            function playGling() {
              try {
                const ctx = new (window.AudioContext || window.webkitAudioContext)();
                const now = ctx.currentTime;
                const osc = ctx.createOscillator();
                const osc2 = ctx.createOscillator();
                const gain = ctx.createGain();
                osc.type = 'sine';
                osc2.type = 'triangle';
                osc.frequency.setValueAtTime(1318.5, now);      // E6
                osc.frequency.exponentialRampToValueAtTime(1975.5, now + 0.08); // B6
                osc2.frequency.setValueAtTime(2637.0, now);     // E7 sparkle
                gain.gain.setValueAtTime(0.001, now);
                gain.gain.exponentialRampToValueAtTime(0.22, now + 0.015);
                gain.gain.exponentialRampToValueAtTime(0.0001, now + 0.42);
                osc.connect(gain); osc2.connect(gain); gain.connect(ctx.destination);
                osc.start(now); osc2.start(now);
                osc.stop(now + 0.45); osc2.stop(now + 0.45);
              } catch (e) {}
            }

            // Son MAXI HIT (> 50€) différent : arpège Jackpot brillant + sub impact
            function playMaxiHit50() {
              try {
                const ctx = new (window.AudioContext || window.webkitAudioContext)();
                const now = ctx.currentTime;
                const notes = [523.25, 659.25, 783.99, 1046.5, 1318.5, 1567.98]; // C5->G6 fanfare
                notes.forEach((freq, i) => {
                  const osc = ctx.createOscillator();
                  const gain = ctx.createGain();
                  osc.type = i >= 3 ? 'triangle' : 'sawtooth';
                  const t = now + i * 0.075;
                  osc.frequency.setValueAtTime(freq, t);
                  gain.gain.setValueAtTime(0.001, t);
                  gain.gain.exponentialRampToValueAtTime(0.20, t + 0.02);
                  gain.gain.exponentialRampToValueAtTime(0.0001, t + 0.55);
                  osc.connect(gain); gain.connect(ctx.destination);
                  osc.start(t); osc.stop(t + 0.6);
                });
              } catch (e) {}
            }

            function triggerHitBanner(name, quote) {
              const el = document.getElementById('alertBanner');
              const isMaxi = quote >= 50;
              document.getElementById('alertTag').textContent = isMaxi ? 'MAXI HIT +50 €' : 'GROS HIT +20 €';
              document.getElementById('alertCard').textContent = name || 'Carte';
              document.getElementById('alertVal').textContent = '+' + fmt(quote);
              el.className = 'alert-banner show ' + (isMaxi ? 'maxi' : 'gros');
              clearTimeout(alertTimer);
              alertTimer = setTimeout(() => { el.className = 'alert-banner'; }, isMaxi ? 4500 : 3200);
            }

            async function poll() {
              try {
                const res = await fetch('/api/state.json', { cache: 'no-store' });
                const s = await res.json();
                const boostersLabel = s.boostersCount > 1 ? (' #' + s.boostersCount) : '';
                document.getElementById('title').textContent = (s.boosterTitle || 'BOOSTER') + boostersLabel;
                document.getElementById('cost').textContent = fmt(s.totalCostEUR);
                document.getElementById('quotes').textContent = fmt(s.totalQuotesEUR);

                const net = Number(s.netProfitEUR) || 0;
                const isOk = net >= 0;
                const pct = Math.min(100, Math.max(0, Math.round((Number(s.progressToBreakEven) || 0) * 100)));

                document.getElementById('hud').className = 'hud' + (isOk ? ' rentable' : '');
                document.getElementById('gaugePct').textContent = pct + '%';
                const fill = document.getElementById('gaugeFill');
                fill.style.width = pct + '%';
                fill.className = 'gauge-fill' + (isOk ? ' ok' : '');

                const netEl = document.getElementById('net');
                netEl.textContent = (net >= 0 ? '+' : '') + fmt(net);
                netEl.className = 'val ' + (isOk ? 'pos' : 'neg');

                const badgeEl = document.getElementById('badge');
                badgeEl.textContent = isOk ? 'RENTABLE' : 'EN COURS';
                badgeEl.className = 'pill ' + (isOk ? 'ok' : 'ko');

                // Cotes à droite : toutes les cartes tirées en mode TikTok, ou Top 3 Hits en mode Live
                const items = TIKTOK_MODE ? (s.hits || []).slice(0, 6) : (s.topHits || []).slice(0, 3);
                const listEl = document.getElementById('cardList');
                listEl.innerHTML = items.map((h, idx) => {
                  const q = Number(h.quoteEUR) || 0;
                  const cls = q >= 50 ? 'maxi' : (q >= 20 ? 'gros' : '');
                  const prefix = TIKTOK_MODE ? '' : ('#' + (idx + 1) + ' ');
                  return '<div class="card-pill ' + cls + '"><span class="card-name">' + prefix + (h.name || 'Carte') + '</span><span class="card-price">+' + fmt(q) + '</span></div>';
                }).join('');

                // Détection d'une nouvelle carte → son "gling" ou MAXI HIT > 50€ !
                if (s.latestHitId && s.latestHitId !== lastSeenHitId) {
                  if (initialized) {
                    const q = Number(s.lastHitQuoteEUR) || 0;
                    if (s.soundEnabled !== false) {
                      if (q >= 50) { playMaxiHit50(); } else { playGling(); }
                    }
                    if (q >= 20) {
                      triggerHitBanner(s.lastHitName, q);
                    }
                  }
                  lastSeenHitId = s.latestHitId;
                }
                initialized = true;
              } catch (e) {}
            }
            poll();
            setInterval(poll, 350);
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
        addText(line1, yFromTop: 36, fontSize: 16, bold: false, color: .white)

        // Profitability gauge bar inside burned-in MP4 HUD
        let gaugeTrack = CALayer()
        let trackW = hudW - 28 * scale
        let trackH: CGFloat = 8 * scale
        gaugeTrack.frame = CGRect(x: 14 * scale, y: hudH - 64 * scale - trackH, width: trackW, height: trackH)
        gaugeTrack.backgroundColor = UIColor(white: 1.0, alpha: 0.16).cgColor
        gaugeTrack.cornerRadius = trackH / 2
        box.addSublayer(gaugeTrack)

        let gaugeFill = CALayer()
        let fillW = max(trackH, trackW * CGFloat(state.progressToBreakEven))
        gaugeFill.frame = CGRect(x: 0, y: 0, width: fillW, height: trackH)
        gaugeFill.backgroundColor = (state.isProfitable
            ? UIColor(red: 0.20, green: 0.83, blue: 0.60, alpha: 1)
            : UIColor(red: 0.96, green: 0.62, blue: 0.04, alpha: 1)).cgColor
        gaugeFill.cornerRadius = trackH / 2
        gaugeTrack.addSublayer(gaugeFill)

        addText(
            line2,
            yFromTop: 76,
            fontSize: 20,
            bold: true,
            color: state.isProfitable
                ? UIColor(red: 0.20, green: 0.83, blue: 0.60, alpha: 1)
                : UIColor(red: 0.97, green: 0.44, blue: 0.44, alpha: 1)
        )
        addText(line3, yFromTop: 112, fontSize: 13.5, bold: false, color: UIColor(white: 0.80, alpha: 1))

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
