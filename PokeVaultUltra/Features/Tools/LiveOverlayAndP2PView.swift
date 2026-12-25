import SwiftUI
import SwiftData
import MultipeerConnectivity

/// Lightweight Serverless P2P Sync Manager (iPhone <-> iPad over local Wi-Fi/Bluetooth via MultipeerConnectivity)
final class P2PVaultSyncManager: NSObject, ObservableObject {
    private let serviceType = "pokevault-sync"
    private let peerID = MCPeerID(displayName: UIDevice.current.name)
    private lazy var session = MCSession(peer: peerID, securityIdentity: nil, encryptionPreference: .required)
    private var advertiser: MCNearbyServiceAdvertiser?
    private var browser: MCNearbyServiceBrowser?

    @Published var connectedPeers: [String] = []
    @Published var statusText: String = "Inactif · Prêt à détecter un iPad / iPhone proche"
    @Published var lastReceivedCount: Int = 0

    override init() {
        super.init()
        session.delegate = self
    }

    func startDiscovery() {
        advertiser = MCNearbyServiceAdvertiser(peer: peerID, discoveryInfo: nil, serviceType: serviceType)
        advertiser?.delegate = self
        advertiser?.startAdvertisingPeer()

        browser = MCNearbyServiceBrowser(peer: peerID, serviceType: serviceType)
        browser?.delegate = self
        browser?.startBrowsingForPeers()
        statusText = "Recherche locale Wi-Fi / Bluetooth active…"
    }

    func stopDiscovery() {
        advertiser?.stopAdvertisingPeer()
        browser?.stopBrowsingForPeers()
        session.disconnect()
        connectedPeers = []
        statusText = "Synchronisation P2P arrêtée."
    }

    func sendSnapshot(count: Int, totalValueEUR: Double) {
        guard !session.connectedPeers.isEmpty else {
            statusText = "Aucun appareil connecté."
            return
        }
        let payload = "POKEVAULT_SYNC|\(count)|\(String(format: "%.2f", totalValueEUR))"
        if let data = payload.data(using: .utf8) {
            try? session.send(data, toPeers: session.connectedPeers, with: .reliable)
            statusText = "Snapshot envoyé à \(session.connectedPeers.count) appareil(s) !"
        }
    }
}

extension P2PVaultSyncManager: MCSessionDelegate, MCNearbyServiceAdvertiserDelegate, MCNearbyServiceBrowserDelegate {
    func session(_ session: MCSession, peer peerID: MCPeerID, didChange state: MCSessionState) {
        DispatchQueue.main.async {
            self.connectedPeers = session.connectedPeers.map(\.displayName)
            self.statusText = self.connectedPeers.isEmpty
                ? "En attente de connexion P2P…"
                : "Connecté à : \(self.connectedPeers.joined(separator: ", "))"
        }
    }

    func session(_ session: MCSession, didReceive data: Data, fromPeer peerID: MCPeerID) {
        guard let text = String(data: data, encoding: .utf8) else { return }
        let parts = text.split(separator: "|")
        DispatchQueue.main.async {
            self.lastReceivedCount = parts.count > 1 ? (Int(parts[1]) ?? 0) : 0
            self.statusText = "Reçu de \(peerID.displayName) : \(self.lastReceivedCount) articles synchronisés."
        }
    }

    func session(_ session: MCSession, didReceive stream: InputStream, withName streamName: String, fromPeer peerID: MCPeerID) {}
    func session(_ session: MCSession, didStartReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, with progress: Progress) {}
    func session(_ session: MCSession, didFinishReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, at localURL: URL?, withError error: Error?) {}

    func advertiser(_ advertiser: MCNearbyServiceAdvertiser, didReceiveInvitationFromPeer peerID: MCPeerID, withContext context: Data?, invitationHandler: @escaping (Bool, MCSession?) -> Void) {
        invitationHandler(true, session)
    }

    func browser(_ browser: MCNearbyServiceBrowser, foundPeer peerID: MCPeerID, withDiscoveryInfo info: [String: String]?) {
        browser.invitePeer(peerID, to: session, withContext: nil, timeout: 15)
    }

    func browser(_ browser: MCNearbyServiceBrowser, lostPeer peerID: MCPeerID) {}
}

/// SOTA Booster Opening Live Overlay (TikTok / Whatnot / OBS ChromaKey) + Serverless P2P iPhone<->iPad Sync
struct LiveOverlayAndP2PView: View {
    @Environment(\.dismiss) private var dismiss
    @Query private var stockItems: [StockItem]

    @State private var tab: Int = 0
    @State private var boxCostEUR: Double = 199.90
    @State private var boostersOpened: Int = 0
    @State private var totalBoosters: Int = 36
    @State private var hitsTotalEUR: Double = 0
    @State private var lastHitName: String = "En attente du 1er hit…"
    @State private var newHitName: String = ""
    @State private var newHitValue: Double = 25
    @State private var chromaKeyGreen: Bool = false
    @State private var showPhotoStudio: Bool = false
    @State private var sessionTitle: String = "Display 30ᵉ Anniversaire"
    @ObservedObject private var liveHistory = LiveSessionHistoryStore.shared

    @StateObject private var p2p = P2PVaultSyncManager()

    private var roiPct: Double {
        guard boxCostEUR > 0 else { return 0 }
        return ((hitsTotalEUR - boxCostEUR) / boxCostEUR) * 100
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                Picker("Mode", selection: $tab) {
                    Text("Overlay Live OBS / TikTok").tag(0)
                    Text("Sync P2P iPhone ↔ iPad").tag(1)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)

                if tab == 0 {
                    liveOverlayBody
                } else {
                    p2pSyncBody
                }
            }
            .navigationTitle(tab == 0 ? "Overlay Live Ouverture" : "Sync P2P Sans Serveur")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fermer") {
                        p2p.stopDiscovery()
                        dismiss()
                    }
                }
            }
            .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
            .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
            .sheet(isPresented: $showPhotoStudio) {
                LiveCardPhotoStudioView()
            }
        }
    }

    private var liveOverlayBody: some View {
        ScrollView {
            VStack(spacing: 14) {
                // Live HUD Card (can be captured on OBS / TikTok Live with optional Chroma Green background)
                VStack(spacing: 10) {
                    HStack {
                        Text("BOOSTERS \(boostersOpened)/\(totalBoosters)")
                            .font(.caption.bold().monospacedDigit())
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(Color.black.opacity(0.55), in: Capsule())
                        Spacer()
                        Text(String(format: "ROI %+.0f%%", roiPct))
                            .font(.caption.bold().monospacedDigit())
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(roiPct >= 0 ? KardsTokens.gain : KardsTokens.loss, in: Capsule())
                    }
                    .foregroundStyle(.white)

                    Text(hitsTotalEUR.formattedEUR())
                        .font(.system(.largeTitle, design: .rounded, weight: .black).monospacedDigit())
                        .foregroundStyle(.white)

                    Text("Dernier Hit : \(lastHitName)")
                        .font(KardsFont.cardTitle)
                        .foregroundStyle(KardsTokens.warning)
                        .lineLimit(1)
                }
                .padding(18)
                .frame(maxWidth: .infinity)
                .background(
                    chromaKeyGreen ? Color(red: 0, green: 0.78, blue: 0.1) : KardsTokens.surface,
                    in: RoundedRectangle(cornerRadius: 18, style: .continuous)
                )

                // Quick Live Controls
                VStack(spacing: 10) {
                    HStack(spacing: 10) {
                        Button {
                            boostersOpened = min(totalBoosters, boostersOpened + 1)
                            Haptics.impact(.light)
                        } label: {
                            Label("+1 Booster", systemImage: "plus.circle.fill")
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(KardsTokens.accent(), in: RoundedRectangle(cornerRadius: 12))
                                .foregroundStyle(KardsTokens.onAccent)
                        }

                        Button {
                            boostersOpened = 0
                            hitsTotalEUR = 0
                            lastHitName = "Nouvelle session prête"
                            Haptics.selection()
                        } label: {
                            Label("Reset", systemImage: "arrow.counterclockwise")
                                .padding(.horizontal, 16)
                                .padding(.vertical, 12)
                                .background(KardsTokens.surfaceElevated, in: RoundedRectangle(cornerRadius: 12))
                                .foregroundStyle(KardsTokens.text)
                        }
                    }

                    // #23 1-Tap Quick Hit Buttons (+5, +15, +50, +100 €)
                    HStack(spacing: 8) {
                        ForEach([5.0, 15.0, 50.0, 100.0], id: \.self) { amount in
                            Button("+\(Int(amount)) €") {
                                hitsTotalEUR += amount
                                lastHitName = "Hit +\(Int(amount)) €"
                                if amount >= 50 { Haptics.hitJackpot() } else { Haptics.notification(.success) }
                            }
                            .font(.caption.bold())
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .background(amount >= 50 ? KardsTokens.gain.opacity(0.22) : KardsTokens.surfaceElevated, in: RoundedRectangle(cornerRadius: 10))
                            .foregroundStyle(amount >= 50 ? KardsTokens.gain : KardsTokens.text)
                        }
                    }

                    HStack {
                        TextField("Nom du Hit (ex: Dracaufeu SIR)", text: $newHitName)
                            .textFieldStyle(.roundedBorder)
                        TextField("€", value: $newHitValue, format: .number)
                            .keyboardType(.decimalPad)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 70)
                        Button("Hit +") {
                            hitsTotalEUR += newHitValue
                            lastHitName = "\(newHitName.isEmpty ? "Ultra Rare" : newHitName) (\(newHitValue.formattedEUR()))"
                            newHitName = ""
                            if newHitValue >= 50 { Haptics.hitJackpot() } else { Haptics.notification(.success) }
                        }
                        .buttonStyle(KardsProminentStyle())
                    }

                    // #24 Save Live Session to History
                    HStack {
                        TextField("Titre session (ex: Display 30 ans)", text: $sessionTitle)
                            .textFieldStyle(.roundedBorder)
                        Button("Archiver") {
                            liveHistory.saveSession(
                                boxTitle: sessionTitle,
                                boxCostEUR: boxCostEUR,
                                boostersOpened: boostersOpened,
                                hitsTotalEUR: hitsTotalEUR,
                                bestHitName: lastHitName
                            )
                            Haptics.notification(.success)
                        }
                        .buttonStyle(KardsQuietStyle())
                    }

                    if !liveHistory.sessions.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Historique des lives (\(liveHistory.sessions.count))")
                                .font(KardsFont.caption.bold())
                                .foregroundStyle(KardsTokens.textSecondary)
                            ForEach(liveHistory.sessions.prefix(4)) { s in
                                HStack {
                                    Text(s.boxTitle).font(KardsFont.caption).lineLimit(1)
                                    Spacer()
                                    Text("\(s.hitsTotalEUR.formattedEUR()) (\(String(format: "%+.0f%%", s.roiPercent)))")
                                        .font(.caption2.bold().monospacedDigit())
                                        .foregroundStyle(s.roiPercent >= 0 ? KardsTokens.gain : KardsTokens.loss)
                                }
                            }
                        }
                        .padding(.top, 4)
                    }

                    Toggle("Fond Vert ChromaKey (OBS / TikTok Studio)", isOn: $chromaKeyGreen)
                        .tint(KardsTokens.gain)

                    Button {
                        showPhotoStudio = true
                        Haptics.impact(.medium)
                    } label: {
                        Label("Prendre une Photo Live & Galerie", systemImage: "camera.on.rectangle.fill")
                            .font(KardsFont.cardTitle)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 11)
                            .background(KardsTokens.surfaceElevated, in: RoundedRectangle(cornerRadius: 12))
                            .foregroundStyle(KardsTokens.accent())
                    }
                }
                .padding(14)
                .background(KardsTokens.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .padding(16)
        }
    }

    private var p2pSyncBody: some View {
        List {
            Group {
            Section("Synchronisation Locale 0 € (MultipeerConnectivity)") {
                Text(p2p.statusText)
                    .font(KardsFont.body)
                    .foregroundStyle(KardsTokens.text)

                Button {
                    p2p.startDiscovery()
                    Haptics.selection()
                } label: {
                    Label("Activer la détection iPhone ↔ iPad", systemImage: "antenna.radiowaves.left.and.right")
                        .font(KardsFont.cardTitle)
                        .foregroundStyle(KardsTokens.accent())
                }

                if !p2p.connectedPeers.isEmpty {
                    Button {
                        let active = stockItems.filter { $0.quantity > 0 }
                        let val = active.reduce(0.0) { $0 + ($1.marketQuoteUnit * Double($1.quantity)) }
                        p2p.sendSnapshot(count: active.count, totalValueEUR: val)
                        Haptics.notification(.success)
                    } label: {
                        Label("Envoyer mon coffre (\(stockItems.filter { $0.quantity > 0 }.count) articles)", systemImage: "paperplane.fill")
                            .foregroundStyle(KardsTokens.gain)
                    }
                }
            }
        }
            .listRowBackground(KardsTokens.surface)
        }
        .kardsListStyle()
    }
}
