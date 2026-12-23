import SwiftUI

/// Scanner settings: auto-add threshold + auto-add log (count, latency, last entries).
struct KardsAutoAddSettingsSection: View {
    @AppStorage("qol.autoAddThreshold.v1") private var threshold: Double = 0.88
    private var log: KardsAutoAddLog { .shared }

    var body: some View {
        Section {
            Picker("Seuil de confiance", selection: $threshold) {
                Text("80 %").tag(0.80)
                Text("88 %").tag(0.88)
                Text("95 %").tag(0.95)
            }
            .pickerStyle(.segmented)
            .accessibilityLabel("Seuil de confiance pour l'ajout automatique")

            LabeledContent("Ajoutées automatiquement", value: "\(log.sessionCount) cette session")
            if let avg = log.averageLatency {
                LabeledContent("Scan → stock (hors Devin)", value: String(format: "%.1f s", avg))
            }
            ForEach(log.entries.prefix(15)) { entry in
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(entry.name)\(entry.quantity > 1 ? " ×\(entry.quantity)" : "")")
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                    Text("\(entry.source) · \(Int(entry.confidence * 100)) %\(entry.latencySeconds.map { String(format: " · %.1f s", $0) } ?? "") · \(entry.date.formatted(date: .omitted, time: .shortened))")
                        .font(.caption)
                        .foregroundStyle(KardsTokens.textSecondary)
                        .lineLimit(1)
                }
            }
            if !log.entries.isEmpty {
                Button("Vider le journal", role: .destructive) { log.clear() }
                    .accessibilityLabel("Vider le journal d'ajout automatique")
            }
        } header: {
            Text("Auto-ajout au stock")
        } footer: {
            Text("80 % ajoute plus de cartes, 95 % se trompe moins. La carte doit être reconnue sur plusieurs images.")
        }
    }
}
