import Foundation
import CryptoKit

// MARK: - Actor-isolated Real-Time Devin-iPhone Bridge (WebSocket + REST + HMAC + SYNC_MISSED)

protocol DevinBridgeClientProtocol: Sendable {
    func requeueJob(jobId: String, category: SessionCategory) async
}

actor DevinBridgeManager: DevinBridgeClientProtocol {
    static let shared = DevinBridgeManager()

    private(set) var connectionState: BridgeConnectionState = .disconnected
    private(set) var lastSequenceId: Int = UserDefaults.standard.integer(forKey: "kards.bridge.lastSeqId")

    private var webSocketTask: URLSessionWebSocketTask?
    private var receiveTask: Task<Void, Never>?
    private var pingTask: Task<Void, Never>?
    private var isManuallyDisconnected = false
    private var reconnectAttempt = 0
    private var localThumbnailByJob: [String: String] = [:]

    private var stateHandlers: [UUID: @Sendable (BridgeConnectionState) -> Void] = [:]
    private var cardHandlers: [UUID: @Sendable (ScannedCardResult) -> Void] = [:]

    let session: URLSession = {
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 12
        cfg.waitsForConnectivity = true
        return URLSession(configuration: cfg)
    }()

    func onStateChange(_ handler: @escaping @Sendable (BridgeConnectionState) -> Void) -> UUID {
        let id = UUID()
        stateHandlers[id] = handler
        handler(connectionState)
        return id
    }

    func onCardReady(_ handler: @escaping @Sendable (ScannedCardResult) -> Void) -> UUID {
        let id = UUID()
        cardHandlers[id] = handler
        return id
    }

    func removeObservers(ids: [UUID]) {
        for id in ids {
            stateHandlers.removeValue(forKey: id)
            cardHandlers.removeValue(forKey: id)
        }
    }

    func registerLocalThumbnail(jobId: String, path: String) {
        localThumbnailByJob[jobId] = path
    }

    // MARK: - WebSocket Stream with Exponential Backoff & SYNC_MISSED

    func connectStream() async {
        isManuallyDisconnected = false
        let creds = await loadCredentials()
        guard !creds.baseURL.isEmpty, !creds.apiKey.isEmpty else {
            updateState(.disconnected)
            return
        }

        let wsBase = creds.baseURL
            .replacingOccurrences(of: "https://", with: "wss://")
            .replacingOccurrences(of: "http://", with: "ws://")
        guard var comps = URLComponents(string: "\(wsBase)/v1/stream") else { return }
        comps.queryItems = [
            URLQueryItem(name: "api_key", value: creds.apiKey),
            URLQueryItem(name: "last_sequence_id", value: String(lastSequenceId))
        ]
        guard let wsURL = comps.url else { return }

        disconnectSocketOnly()
        updateState(reconnectAttempt == 0 ? .connecting : .reconnecting(attempt: reconnectAttempt))

        var request = URLRequest(url: wsURL)
        request.setValue(creds.apiKey, forHTTPHeaderField: "X-API-Key")
        let task = session.webSocketTask(with: request)
        self.webSocketTask = task
        task.resume()

        let start = Date()
        task.sendPing { [weak self] error in
            Task {
                guard let self else { return }
                if error == nil {
                    let ms = max(1, Int(Date().timeIntervalSince(start) * 1000))
                    await self.onSocketConnected(latencyMs: ms)
                }
            }
        }

        receiveTask = Task { [weak self] in
            await self?.receiveLoop(task: task)
        }
        pingTask = Task { [weak self] in
            await self?.heartbeatLoop(task: task)
        }
    }

    func disconnectStream() {
        isManuallyDisconnected = true
        reconnectAttempt = 0
        disconnectSocketOnly()
        updateState(.disconnected)
    }

    private func onSocketConnected(latencyMs: Int) async {
        reconnectAttempt = 0
        updateState(.connected(latencyMs: latencyMs))
        if lastSequenceId > 0, let task = webSocketTask {
            let syncMsg = "{\"action\":\"SYNC_MISSED\",\"last_sequence_id\":\(lastSequenceId)}"
            try? await task.send(.string(syncMsg))
        }
    }

    private func receiveLoop(task: URLSessionWebSocketTask) async {
        while !Task.isCancelled {
            do {
                let message = try await task.receive()
                switch message {
                case .string(let text):
                    handleIncomingText(text)
                case .data(let data):
                    if let text = String(data: data, encoding: .utf8) {
                        handleIncomingText(text)
                    }
                @unknown default:
                    break
                }
            } catch {
                break
            }
        }
        await scheduleReconnectIfNeeded()
    }

    private func heartbeatLoop(task: URLSessionWebSocketTask) async {
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(25))
            guard !Task.isCancelled else { return }
            let pingMsg = "{\"action\":\"PING\"}"
            do {
                try await task.send(.string(pingMsg))
            } catch {
                return
            }
        }
    }

    private func handleIncomingText(_ text: String) {
        guard let data = text.data(using: .utf8) else { return }
        guard let wire = try? JSONDecoder().decode(CardReadyWireEvent.self, from: data),
              wire.event == "CARD_READY" else { return }

        if wire.sequenceId > lastSequenceId {
            lastSequenceId = wire.sequenceId
            UserDefaults.standard.set(lastSequenceId, forKey: "kards.bridge.lastSeqId")
        }

        let thumb = localThumbnailByJob.removeValue(forKey: wire.payload.jobId)
        let card = wire.toScannedCardResult(localThumbnailPath: thumb)
        for handler in cardHandlers.values {
            handler(card)
        }
    }

    private func scheduleReconnectIfNeeded() async {
        guard !isManuallyDisconnected else { return }
        disconnectSocketOnly()
        reconnectAttempt += 1
        updateState(.reconnecting(attempt: reconnectAttempt))
        // Exponential backoff: 1s, 2s, 4s, 8s, 16s, max 30s
        let delaySec = min(30.0, pow(2.0, Double(max(0, reconnectAttempt - 1))))
        try? await Task.sleep(for: .seconds(delaySec))
        guard !isManuallyDisconnected else { return }
        await connectStream()
    }

    private func disconnectSocketOnly() {
        receiveTask?.cancel()
        pingTask?.cancel()
        receiveTask = nil
        pingTask = nil
        webSocketTask?.cancel(with: .normalClosure, reason: nil)
        webSocketTask = nil
    }

    func updateState(_ newState: BridgeConnectionState) {
        connectionState = newState
        for handler in stateHandlers.values {
            handler(newState)
        }
    }
}
