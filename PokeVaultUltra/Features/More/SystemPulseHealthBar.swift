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
            KardsSection("System Pulse", subtitle: "État en direct · Touche une diode pour réparer")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: KardsMetrics.s2) {
                    diode("Devin FR/JP", ok: devin.hasSavedDevinKey) { showDevinSheet = true }
                    diode("YouTube API", ok: socialAPI.isYouTubeConnected) { showSocialAPISheet = true }
                    diode("TikTok API", ok: socialAPI.isTikTokConnected) { showSocialAPISheet = true }
                    diode("Base Offline", ok: true)
                    diode("Vidéos (\(videoStore.videos.count))", ok: true)
                }
            }
        }
        .kardsCard(padding: 12, radius: 16)
        .sheet(isPresented: $showDevinSheet) { SuperVisionAIView() }
        .sheet(isPresented: $showSocialAPISheet) { SocialAPIConnectionsAndAnalyticsView() }
    }

    @ViewBuilder
    private func diode(_ label: String, ok: Bool, action: (() -> Void)? = nil) -> some View {
        if let action {
            Button {
                Haptics.selection()
                action()
            } label: {
                diodeContent(label, ok: ok)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(label)
            .accessibilityValue(ok ? "OK" : "À réparer")
            .accessibilityHint(ok ? "Ouvre les réglages" : "Ouvre l'écran de réparation")
        } else {
            diodeContent(label, ok: ok)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(label)
                .accessibilityValue(ok ? "OK" : "À réparer")
        }
    }

    private func diodeContent(_ label: String, ok: Bool) -> some View {
        let tint = ok ? KardsTokens.gain : KardsTokens.warning
        return HStack(spacing: 6) {
            Image(systemName: ok ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                .kardsText(.caption)
                .foregroundStyle(tint)
                .shadow(color: tint.opacity(0.7), radius: 4)
                .accessibilityHidden(true)
            Text(label)
                .kardsText(.caption)
                .foregroundStyle(KardsTokens.text)
        }
        .padding(.horizontal, 10)
        .frame(minHeight: KardsMetrics.touch)
        .background(KardsTokens.surfaceElevated, in: Capsule())
        .contentShape(Capsule())
    }
}
