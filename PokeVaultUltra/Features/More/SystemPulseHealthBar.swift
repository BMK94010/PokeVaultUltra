import SwiftUI

// MARK: - System Pulse 5-Diode Health Bar (Idea #15 · v8.0)

struct SystemPulseHealthBar: View {
    @ObservedObject private var devin = DevinCardExpertService.shared
    @ObservedObject private var socialAPI = SocialAPIOAuthAndUploadService.shared
    @ObservedObject private var videoStore = SocialVideoCloudStore.shared

    @State private var showDevinSheet = false
    @State private var showSocialAPISheet = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            KardsSection("System Pulse", subtitle: "État en direct · Tap pour réparer")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    diode("Devin FR/KR", ok: devin.hasSavedDevinKey) { showDevinSheet = true }
                    diode("YouTube API", ok: socialAPI.isYouTubeConnected) { showSocialAPISheet = true }
                    diode("TikTok API", ok: socialAPI.isTikTokConnected) { showSocialAPISheet = true }
                    diode("Base Offline", ok: true) {}
                    diode("Vidéos (\(videoStore.videos.count))", ok: true) {}
                }
            }
        }
        .kardsCard(padding: 12, radius: 16)
        .sheet(isPresented: $showDevinSheet) { SuperVisionAIView() }
        .sheet(isPresented: $showSocialAPISheet) { SocialAPIConnectionsAndAnalyticsView() }
    }

    private func diode(_ label: String, ok: Bool, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.selection()
            action()
        } label: {
            HStack(spacing: 6) {
                Circle()
                    .fill(ok ? KardsTokens.gain : KardsTokens.warning)
                    .frame(width: 8, height: 8)
                    .shadow(color: (ok ? KardsTokens.gain : KardsTokens.warning).opacity(0.7), radius: 4)
                Text(label)
                    .font(.caption2.bold())
                    .foregroundStyle(KardsTokens.text)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(KardsTokens.surfaceElevated, in: Capsule())
        }
        .buttonStyle(.plain)
    }
}
