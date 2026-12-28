import SwiftUI
import AVFoundation
import PhotosUI
import Photos

struct InteractiveVideoEditorView: View {
    @Environment(\.dismiss) var dismiss
    @ObservedObject var cloudStore = SocialVideoCloudStore.shared
    @StateObject var vm: InteractiveVideoEditorViewModel
    @State var pickedPhotoItem: PhotosPickerItem? = nil
    // Custom hit form
    @State var customAmountText: String = ""

    @State var customCardName: String = ""
    @State var shareURL: ShareableURL? = nil
    @State var showEpisodeSplit: Bool = false
    @State var showSafeZones: Bool = false
    init(initialVideoURL: URL? = nil, initialBoosterCost: Double = 5.50) {
        _vm = StateObject(wrappedValue: InteractiveVideoEditorViewModel(
            initialVideoURL: initialVideoURL,
            initialBoosterCost: initialBoosterCost
        ))
    }

    var body: some View {
        ZStack {
            KardsBackdrop()
            VStack(spacing: 0) {
                topToolbar.kardsFlat()

                if vm.videoURL != nil {
                    ZStack(alignment: .topLeading) {
                        videoPreviewStage.kardsFlat()
                        if showSafeZones {
                            tiktokShortsSafeZonesOverlay.kardsFlat()
                        }
                        Button {
                            KardsMotion.animate(KardsMotion.snappy) { showSafeZones.toggle() }
                            Haptics.selection()
                        } label: {
                            Label(showSafeZones ? "Masquer les zones" : "Zones TikTok", systemImage: "viewfinder")
                                .font(.caption2.bold())
                                .foregroundStyle(.white)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(showSafeZones ? KardsTokens.info.opacity(0.88) : Color.black.opacity(0.62), in: Capsule())
                        }
                        .frame(minHeight: KardsMetrics.minTapTarget)
                        .contentShape(Rectangle())
                        .padding(KardsMetrics.s2)
                    }
                    .kardsFlat()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)

                    bottomInteractiveDock.kardsFlat()
                } else {
                    emptyVideoPickerStage.kardsFlat()
                }
            }

            if let toast = vm.toastMessage {
                VStack {
                    Text(toast)
                        .font(.caption.bold())
                        .foregroundStyle(KardsTokens.onAccent)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .background(KardsTokens.gain.opacity(0.95), in: Capsule())
                        .shadow(radius: 10)
                        .padding(.top, 56)
                    Spacer()
                }
                .kardsFlat()
                .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .kardsFlat()
        .onDisappear {
            vm.cleanupObservers()
        }
        .onChange(of: pickedPhotoItem) { _, newItem in
            guard let newItem else { return }
            Task { await loadPickedPhotoVideo(newItem) }
        }
        .sheet(isPresented: $vm.showBoosterSettings) { boosterSettingsSheet.kardsFlat() }
        .sheet(isPresented: $vm.showCustomHitSheet) { customHitSheet.kardsFlat() }
        .sheet(isPresented: $vm.showHitsListSheet) { hitsListSheet.kardsFlat() }
        .sheet(isPresented: $vm.showExportSheet) { exportSheet.kardsFlat() }
        .sheet(item: $vm.editingEvent) { ev in editSingleHitSheet(event: ev) }
        .sheet(item: $shareURL) { item in ShareSheet(activityItems: [item.url]) }
        .sheet(isPresented: $showEpisodeSplit) {
            if let url = vm.videoURL {
                MultiBoosterEpisodeSplitSheet(
                    sourceVideoURL: url,
                    totalDurationSeconds: vm.duration,
                    project: $vm.project
                )
            }
        }
    }

    // MARK: - 1. Top Toolbar
}
