import SwiftUI

// MARK: - Multi-Booster ~1 Min Episode Splitter Sheet (v9.1)

struct MultiBoosterEpisodeSplitSheet: View {
    @Environment(\.dismiss) private var dismiss

    let sourceVideoURL: URL
    let totalDurationSeconds: Double
    @Binding var project: InteractiveVideoTimelineProject

    @State private var targetSeconds: Double = 60.0
    @State private var isExporting: Bool = false
    @State private var exportStatusText: String = ""
    @State private var exportedCount: Int? = nil
    @State private var errorMessage: String? = nil

    private var computedEpisodes: [BoosterEpisodeSegment] {
        MultiBoosterEpisodeSplitter.computeEpisodes(
            totalDurationSeconds: totalDurationSeconds,
            boosterEndTimestamps: project.boosterEndTimestamps,
            targetSeconds: targetSeconds,
            playbackSpeed: project.playbackSpeed
        )
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 8) {
                        KardsMicroLabel(text: "DURÉE CIBLE PAR VIDÉO (COUPE PILE EN FIN DE BOOSTER)")
                        Picker("Durée cible", selection: $targetSeconds) {
                            Text("~45 s").tag(45.0)
                            Text("~60 s (1 min)").tag(60.0)
                            Text("~90 s").tag(90.0)
                        }
                        .pickerStyle(.segmented)

                        HStack {
                            Text("\(project.boosterEndTimestamps.count) repère(s) « Fin Booster » posé(s)")
                                .font(.footnote.bold())
                                .foregroundStyle(KardsTokens.text)
                            Spacer()
                            if !project.boosterEndTimestamps.isEmpty {
                                Button("Effacer repères", role: .destructive) {
                                    project.boosterEndTimestamps.removeAll()
                                    project.saveToDisk()
                                    Haptics.selection()
                                }
                                .font(.caption.bold())
                            }
                        }
                    }
                    .kardsCard(padding: 14, radius: 20)

                    if project.boosterEndTimestamps.isEmpty {
                        Text("Astuce : pendant la lecture dans le Monteur 9:16, appuie sur le bouton jaune « Fin Booster » (icône drapeau) à la fin de chaque booster ouvert. L'app regroupera automatiquement tes boosters entiers en vidéos d'environ 1 minute sans jamais couper en plein milieu !")
                            .font(.footnote)
                            .foregroundStyle(KardsTokens.textSecondary)
                            .kardsCard(padding: 14, radius: 18)
                    }

                    // Preview of computed ~1 min episodes
                    VStack(alignment: .leading, spacing: 10) {
                        KardsMicroLabel(text: "APERÇU DU DÉCOUPAGE (\(computedEpisodes.count) VIDÉO\(computedEpisodes.count > 1 ? "S" : ""))")
                        ForEach(computedEpisodes) { ep in
                            let outSec = ep.durationSeconds / max(0.5, project.playbackSpeed)
                            let epHits = project.events.filter { $0.timestamp >= ep.startSeconds && $0.timestamp <= ep.endSeconds }
                            let epTotalEUR = epHits.reduce(0.0) { $0 + $1.amountEUR }
                            HStack {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(ep.label)
                                        .font(.subheadline.bold())
                                        .foregroundStyle(KardsTokens.text)
                                    Text("\(formatTime(ep.startSeconds)) → \(formatTime(ep.endSeconds)) · Durée finale ~\(Int(outSec.rounded())) s · \(epHits.count) hits")
                                        .font(.caption.monospacedDigit())
                                        .foregroundStyle(KardsTokens.textSecondary)
                                }
                                Spacer()
                                Text(String(format: "+%.2f €", epTotalEUR).replacingOccurrences(of: ".", with: ","))
                                    .font(.footnote.bold().monospacedDigit())
                                    .foregroundStyle(.black)
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 5)
                                    .background(KardsTokens.accent(.pro), in: Capsule())
                            }
                            .padding(.vertical, 4)
                        }
                    }
                    .kardsCard(padding: 14, radius: 20)

                    if let err = errorMessage {
                        Text(err)
                            .font(.footnote.bold())
                            .foregroundStyle(KardsTokens.loss)
                    }

                    if let count = exportedCount {
                        Text("\(count) vidéo(s) ~1 min exportée(s) et ajoutée(s) à ta Bibliothèque Cloud Vidéos ✓")
                            .font(.footnote.bold())
                            .foregroundStyle(.black)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(12)
                            .background(KardsTokens.accent(.pro), in: RoundedRectangle(cornerRadius: KardsMetrics.rS, style: .continuous))
                    }

                    Button {
                        startBatchExport()
                    } label: {
                        HStack(spacing: 8) {
                            if isExporting { ProgressView().tint(.black) }
                            Text(isExporting
                                 ? exportStatusText
                                 : "Exporter les \(computedEpisodes.count) vidéos (~1 min) en 1 tap")
                                .font(.subheadline.bold())
                        }
                        .foregroundStyle(.black)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(KardsTokens.accent(.pro), in: Capsule())
                    }
                    .disabled(isExporting || computedEpisodes.isEmpty)
                }
                .padding(16)
            }
            .background(KardsTokens.canvas.ignoresSafeArea())
            .navigationTitle("Découpe par booster")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fermer") { dismiss() }
                }
            }
        }
    }

    private func startBatchExport() {
        let eps = computedEpisodes
        guard !eps.isEmpty else { return }
        isExporting = true
        errorMessage = nil
        exportedCount = nil
        exportStatusText = "Export Partie 1/\(eps.count)…"

        Task {
            do {
                let urls = try await MultiBoosterEpisodeSplitter.exportAllEpisodes(
                    sourceVideoURL: sourceVideoURL,
                    baseProject: project,
                    episodes: eps
                ) { current, total, pct in
                    Task { @MainActor in
                        exportStatusText = "Export Partie \(current)/\(total) (\(Int(pct * 100))%)…"
                    }
                }
                await MainActor.run {
                    isExporting = false
                    exportedCount = urls.count
                    Haptics.success()
                }
            } catch {
                await MainActor.run {
                    isExporting = false
                    errorMessage = error.localizedDescription
                    Haptics.error()
                }
            }
        }
    }

    private func formatTime(_ s: Double) -> String {
        let total = max(0, Int(s.rounded()))
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}
