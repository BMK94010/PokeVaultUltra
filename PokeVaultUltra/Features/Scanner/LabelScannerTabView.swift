import SwiftUI
import SwiftData
import AVFoundation
import Vision
import CoreImage.CIFilterBuiltins
import PhotosUI
import UIKit

struct LabelScannerTabView: View {
    @Environment(\.modelContext) var modelContext
    @Environment(AppContainer.self) var container
    @Query(sort: \StockItem.updatedAt, order: .reverse) var allItems: [StockItem]
    @StateObject var labelStore = CardLabelLinkStore.shared
    @StateObject var galleryStore = VaultPhotoGalleryStore.shared
    enum SubTab: String, CaseIterable {
        case scanner = "Scanner"
        case linked = "Étiquettes liées"
    }

    enum LabelSheet {
        case linkPicker
        case matchedCardPhotos
    }

    @State var activeSubTab: SubTab = .scanner
    @State var isTorchOn = false
    @State var manualCodeInput = ""
    @State var scannedCode: String? = nil
    @State var matchedItem: StockItem? = nil
    @State var showLinkPickerSheet = false
    @State var showMatchedCardPhotosSheet = false
    @State var pendingSheet: LabelSheet? = nil
    @State var showOCRCamera = false
    @State var searchLinksQuery = ""
    @State var toastMessage: String? = nil
    var body: some View {
        ZStack {
            KardsTokens.canvas.ignoresSafeArea()

            VStack(spacing: 0) {
                // Sub-mode switcher
                Picker("Mode", selection: $activeSubTab) {
                    Text("📷 Scanner").tag(SubTab.scanner)
                    Text("🏷️ Liées (\(labelStore.links.count))").tag(SubTab.linked)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 10)

                if activeSubTab == .scanner {
                    scannerContent
                } else {
                    linkedLabelsListContent
                }
            }

            if let toast = toastMessage {
                VStack {
                    Spacer()
                    Text(toast)
                        .font(.caption.bold())
                        .foregroundStyle(KardsTokens.onAccent)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(KardsTokens.accent().opacity(0.95), in: Capsule())
                        .padding(.bottom, 24)
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = true
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
            isTorchOn = false
        }
        .sheet(isPresented: $showMatchedCardPhotosSheet, onDismiss: presentPendingSheet) {
            if let item = matchedItem {
                LabelLinkedCardPhotosSheet(
                    item: item,
                    scannedCode: scannedCode ?? labelStore.links(for: item.id).first?.code ?? "",
                    onRelinkOtherCard: {
                        pendingSheet = .linkPicker
                        showMatchedCardPhotosSheet = false
                    }
                )
            }
        }
        .sheet(isPresented: $showLinkPickerSheet, onDismiss: presentPendingSheet) {
            if let code = scannedCode {
                LabelToCardLinkPickerSheet(
                    scannedCode: code,
                    allItems: allItems,
                    onCardLinked: { item in
                        labelStore.link(code: code, to: item)
                        matchedItem = item
                        Haptics.notification(.success)
                        pendingSheet = .matchedCardPhotos
                        showLinkPickerSheet = false
                        showToast("Étiquette \(code) reliée à \(item.name)")
                    }
                )
            }
        }
        .fullScreenCover(isPresented: $showOCRCamera) {
            NativeCameraCaptureView(sourceType: .camera) { image in
                recognizeLabelText(from: image)
            }
            .ignoresSafeArea()
        }
    }

    func presentPendingSheet() {
        guard let next = pendingSheet else { return }
        pendingSheet = nil
        switch next {
        case .linkPicker:
            showLinkPickerSheet = true
        case .matchedCardPhotos:
            showMatchedCardPhotosSheet = true
        }
    }

    // MARK: - Scanner View
}
