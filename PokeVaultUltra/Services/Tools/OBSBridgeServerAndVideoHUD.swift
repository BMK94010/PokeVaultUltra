import Foundation
import Network

// MARK: - Local Wi-Fi HTTP Server for OBS Studio Browser Source (NWListener, 0€, Port 8787)

@MainActor
final class OBSLocalHTTPServer: ObservableObject {
    static let shared = OBSLocalHTTPServer()

    @Published var isRunning: Bool = false
    @Published var port: UInt16 = 8787
    @Published var localIPAddress: String = "192.168.1.X"
    @Published var state: OBSLiveOverlayState = OBSLiveOverlayState()
    @Published var lastError: String? = nil

    @Published var isCloudRelayEnabled: Bool = true
    @Published var cloudChannel: String = "pokepoka-live-94010-bmk"
    @Published var lastCloudSyncAt: Date? = nil
    @Published var cloudRelayError: String? = nil

    private var listener: NWListener?
    private var cloudPushTask: Task<Void, Never>?
    let queue = DispatchQueue(label: "com.pokevault.obs.httpserver")
    let mjpegLock = NSLock()
    nonisolated(unsafe) var mjpegClients: [ObjectIdentifier: NWConnection] = [:]
    nonisolated(unsafe) var mjpegBusyClients: Set<ObjectIdentifier> = []
    nonisolated(unsafe) var latestJSONPayload: Data = Data("{}".utf8)

    nonisolated var hasActiveVideoClients: Bool {
        mjpegLock.lock()
        let active = !mjpegClients.isEmpty
        mjpegLock.unlock()
        return active
    }

    var cameraStreamURLString: String { "http://\(localIPAddress):\(port)/camera" }
    var overlayURLString: String { "http://\(localIPAddress):\(port)/overlay" }
    var tiktokOverlayURLString: String { "http://\(localIPAddress):\(port)/tiktok" }
    var jsonURLString: String { "http://\(localIPAddress):\(port)/api/state.json" }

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
}
