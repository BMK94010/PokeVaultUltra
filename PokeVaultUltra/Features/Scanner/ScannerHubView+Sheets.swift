import UIKit
import SwiftUI
import SwiftData
import PhotosUI
import AVFoundation
import AVKit

extension ScannerHubView {
    var setLockSheet: some View {
        NavigationStack {
            List {
                Group {
                Button {
                    viewModel.lockSet(nil)
                    showSetLockPicker = false
                } label: {
                    HStack {
                        Text("Toutes les séries (5 blocs · 11 028 cartes)")
                            .font(KardsFont.cardTitle)
                        Spacer()
                        if viewModel.lockedSetId == nil {
                            Image(systemName: "checkmark").foregroundStyle(KardsTokens.accent())
                        }
                    }
                }

                if !PriorityBlocksCatalog.shared.isReady {
                    ProgressView("Chargement des séries…")
                }

                ForEach(PriorityBlocksCatalog.shared.availableSets) { setOpt in
                    Button {
                        viewModel.lockSet(setOpt)
                        showSetLockPicker = false
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(setOpt.name).font(KardsFont.cardTitle)
                                Text("\(setOpt.id.uppercased()) · \(setOpt.cardCount) cartes")
                                    .font(KardsFont.caption)
                                    .foregroundStyle(KardsTokens.textSecondary)
                            }
                            Spacer()
                            if viewModel.lockedSetId == setOpt.id {
                                Image(systemName: "checkmark").foregroundStyle(KardsTokens.accent())
                            }
                        }
                    }
                }
            }
                .listRowBackground(KardsListRowBackground())
            }
            .kardsListStyle()
            .navigationTitle("Verrouiller un set")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fermer") { showSetLockPicker = false }
                }
            }
        }
    }

    var recentScansSheet: some View {
        NavigationStack {
            Group {
                if viewModel.recentScans.isEmpty {
                    EmptyStateView(
                        title: "Aucun scan récent",
                        message: "Les 30 dernières cartes reconnues par le scanner apparaîtront ici.",
                        systemImage: "clock.arrow.circlepath"
                    )
                } else {
                    List(viewModel.recentScans) { card in
                        Group {
                        HStack(spacing: 10) {
                            AsyncCachedImage(urlString: card.imageURL, localFilename: nil, fallbackText: card.name, maxPointSize: 50)
                                .frame(width: 36, height: 50)
                                .clipShape(RoundedRectangle(cornerRadius: 6))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(card.name).font(KardsFont.cardTitle)
                                Text("\(card.setName)\(card.cardNumber.map { " · #\($0)" } ?? "")")
                                    .font(KardsFont.caption)
                                    .foregroundStyle(KardsTokens.textSecondary)
                            }
                            Spacer()
                            Button("Ajouter") {
                                quickAddSuggestion(card)
                                showRecentScans = false
                            }
                            .buttonStyle(KardsProminentStyle())
                            .controlSize(.small)
                        }
                    }
                        .listRowBackground(KardsListRowBackground())
                    }
                    .kardsListStyle()
                }
            }
            .navigationTitle("Historique des scans")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fermer") { showRecentScans = false }
                }
            }
        }
    }

    func top5CarouselStrip(selectedId: String) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Array(viewModel.matchedCandidates.prefix(5).enumerated()), id: \.element.id) { idx, cand in
                    let isSelected = (cand.id == selectedId)
                    Button {
                        let matcher = CardMatcherService(tcgdex: container.tcgdexService)
                        viewModel.selectCandidate(cand, matcher: matcher)
                    } label: {
                        HStack(spacing: 6) {
                            AsyncCachedImage(urlString: cand.imageURL, localFilename: nil, fallbackText: cand.name, maxPointSize: 36)
                                .frame(width: 26, height: 36)
                                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                            VStack(alignment: .leading, spacing: 1) {
                                Text("#\(idx + 1) \(cand.name)")
                                    .kardsFont(10, weight: .bold)
                                    .foregroundStyle(.white)
                                    .lineLimit(1)
                                Text("\(cand.setName)\(cand.cardNumber.map { " #\($0)" } ?? "") · \(Int((cand.confidenceScore * 100).rounded()))%")
                                    .kardsFont(9)
                                    .foregroundStyle(.white.opacity(0.78))
                                    .lineLimit(1)
                                if let r = cand.rarity, !r.isEmpty {
                                    Text(r)
                                        .kardsFont(8, weight: .semibold)
                                        .foregroundStyle(KardsTokens.warning)
                                        .lineLimit(1)
                                }
                            }
                            .frame(maxWidth: 110, alignment: .leading)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(
                            isSelected ? KardsTokens.accent().opacity(0.85) : Color.black.opacity(0.68),
                            in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(isSelected ? Color.white.opacity(0.8) : Color.white.opacity(0.16), lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                    .kardsFlat()
                }
            }
        }
    }

    var manualCatalogSearchSheet: some View {
        let results = PriorityBlocksCatalog.shared.searchLocal(
            query: manualSearchQuery,
            lockedSetId: viewModel.lockedSetId,
            limit: 40
        )
        return NavigationStack {
            List {
                Group {
                Section("\(results.count) cartes (Ultra Rares + 100 % 30ᵉ Anniversaire)") {
                    if !PriorityBlocksCatalog.shared.isReady {
                        ProgressView("Chargement du catalogue…")
                    }
                    ForEach(results) { card in
                        Button {
                            let matcher = CardMatcherService(tcgdex: container.tcgdexService)
                            viewModel.selectCandidate(card, matcher: matcher)
                            showManualSearch = false
                        } label: {
                            HStack(spacing: 10) {
                                AsyncCachedImage(urlString: card.imageURL, localFilename: nil, fallbackText: card.name, maxPointSize: 50)
                                    .frame(width: 36, height: 50)
                                    .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(card.name).font(KardsFont.cardTitle).foregroundStyle(KardsTokens.text)
                                    Text("\(card.setName) \(card.cardNumber.map { "#\($0)" } ?? "")")
                                        .font(KardsFont.caption).foregroundStyle(KardsTokens.textSecondary)
                                    if let r = card.rarity, !r.isEmpty {
                                        Text(r).kardsFont(10, weight: .semibold).foregroundStyle(KardsTokens.warning)
                                    }
                                }
                                Spacer()
                                Image(systemName: "plus.circle.fill").foregroundStyle(KardsTokens.accent())
                            }
                        }
                    }
                }
            }
                .listRowBackground(KardsListRowBackground())
            }
            .kardsListStyle()
            .searchable(text: $manualSearchQuery, prompt: "Nom, n° (ex: 199), 30th, Pikachu…")
            .autocorrectionDisabled()
            .navigationTitle("Base de cartes")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fermer") { showManualSearch = false }
                }
            }
        }
    }

    var aiPreGradingSheet: some View {
        NavigationStack {
            List {
                Group {
                if let report = aiPreGradingReport {
                    Section("Verdict Gradation IA (On-Device 0 €)") {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("\(report.estimatedPSA) · \(report.estimatedPCA)")
                                    .font(KardsFont.sectionTitle)
                                    .foregroundStyle(report.isGradingRecommended ? KardsTokens.gain : KardsTokens.warning)
                                Text(report.verdict)
                                    .font(KardsFont.caption)
                                    .foregroundStyle(KardsTokens.textSecondary)
                            }
                            Spacer()
                            Text(String(format: "%.1f/10", report.overallScore))
                                .font(.title2.bold().monospacedDigit())
                                .foregroundStyle(KardsTokens.accent())
                        }
                    }

                    Section("Sous-notes 4 critères") {
                        LabeledContent("Centrage (G/D · H/B)") {
                            Text("\(report.leftRightRatio) · \(report.topBottomRatio) (\(String(format: "%.1f", report.centeringScore)))")
                                .monospacedDigit()
                        }
                        LabeledContent("Coins (Whitening)") {
                            Text(String(format: "%.1f / 10", report.cornersScore)).monospacedDigit()
                        }
                        LabeledContent("Bords (Blanchiment \(String(format: "%.1f", report.whiteningPercent))%)") {
                            Text(String(format: "%.1f / 10", report.edgesScore)).monospacedDigit()
                        }
                        LabeledContent("Surface (Rayures / Print lines)") {
                            Text(String(format: "%.1f / 10", report.surfaceScore)).monospacedDigit()
                        }
                    }
                }
            }
                .listRowBackground(KardsListRowBackground())
            }
            .kardsListStyle()
            .navigationTitle("Pré-grading")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fermer") { showAIPreGrading = false }
                }
            }
        }
    }

    var aiVisionSetupSheet: some View {
        NavigationStack {
            Form {
                Group {
                KardsAutoAddSettingsSection()

                Section("IA utilisée") {
                    Label("Uniquement tes sessions Devin FR / JP", systemImage: "sparkles")
                    Text("Aucune autre IA n'est appelée. La photo part vers ta session Devin, puis KARDS recherche la carte dans le catalogue et les prix.")
                        .font(.caption)
                        .foregroundStyle(KardsTokens.textSecondary)
                    Label(
                        DevinCardExpertService.shared.hasSavedDevinKey ? "Clé Devin enregistrée" : "Clé Devin manquante",
                        systemImage: DevinCardExpertService.shared.hasSavedDevinKey ? "checkmark.seal.fill" : "exclamationmark.triangle.fill"
                    )
                    .foregroundStyle(DevinCardExpertService.shared.hasSavedDevinKey ? KardsTokens.gain : KardsTokens.warning)
                }

                Section {
                    NavigationLink {
                        DevinConnectionView()
                    } label: {
                        Label("Connexion Devin", systemImage: "link")
                    }
                    .accessibilityLabel("Ouvrir la connexion Devin")
                }
            }
                .listRowBackground(KardsListRowBackground())
            }
            .kardsListStyle()
            .navigationTitle("Analyse renforcée")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fermer") { showAISetupSheet = false }
                }
            }
        }
    }

    func showToast(_ message: String) {
        KardsMotion.animate(KardsMotion.snappy) {
            feedbackToast = message
        }
        Task {
            try? await Task.sleep(for: .seconds(2.2))
            if feedbackToast == message {
                KardsMotion.animate(KardsMotion.snappy) { feedbackToast = nil }
            }
        }
    }
}

extension View {
    func scannerControlStyle(active: Bool) -> some View {
        self
            .font(.callout.weight(.semibold))
            .foregroundStyle(active ? KardsTokens.onAccentColor(for: KardsTokens.workspace) : KardsTokens.text)
            .frame(width: 44, height: 44)
            .background {
                RoundedRectangle(cornerRadius: KardsMetrics.rS, style: .continuous)
                    .fill(active ? AnyShapeStyle(KardsTokens.accent()) : AnyShapeStyle(.ultraThinMaterial))
            }
            .overlay(
                RoundedRectangle(cornerRadius: KardsMetrics.rS, style: .continuous)
                    .strokeBorder(KardsTokens.hairline, lineWidth: 1)
            )
    }
}

struct CameraPreviewRepresentable: UIViewRepresentable {
    let session: AVCaptureSession
    var onHardwareCapture: () -> Void

    func makeUIView(context: Context) -> PreviewUIView {
        let view = PreviewUIView()
        view.previewLayer.session = session
        view.previewLayer.videoGravity = .resizeAspectFill
        if #available(iOS 17.2, *) {
            let interaction = AVCaptureEventInteraction { event in
                if event.phase == .ended {
                    onHardwareCapture()
                }
            }
            view.addInteraction(interaction)
        }
        return view
    }

    func updateUIView(_ uiView: PreviewUIView, context: Context) {}

    final class PreviewUIView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var previewLayer: AVCaptureVideoPreviewLayer {
            (layer as? AVCaptureVideoPreviewLayer) ?? AVCaptureVideoPreviewLayer()
        }
    }
}
