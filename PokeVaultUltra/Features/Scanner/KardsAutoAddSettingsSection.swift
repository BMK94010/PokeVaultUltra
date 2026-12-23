import SwiftUI

/// Scanner settings: auto-add threshold + auto-add log (count, latency, last entries).
struct KardsAutoAddSettingsSection: View {
    @AppStorage("qol.autoAddThreshold.v1") private var threshold: Double = 0.88
    @AppStorage("qol.valueHapticEUR.v1") private var valueHaptic: Double = 50
    @AppStorage("qol.scanSound.v1") private var scanSound = false
    @AppStorage("qol.autoTorch.v1") private var autoTorch = true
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

            Picker("Vibration forte dès", selection: $valueHaptic) {
                Text("Off").tag(0.0)
                Text("20 €").tag(20.0)
                Text("50 €").tag(50.0)
                Text("100 €").tag(100.0)
            }
            .accessibilityLabel("Vibration forte quand la carte vaut au moins ce montant")
            Toggle("Son à chaque ajout", isOn: $scanSound)
                .frame(minHeight: 44)
            Toggle("Torche auto si peu de lumière", isOn: $autoTorch)
                .frame(minHeight: 44)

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
            if log.sessionCount > 0 {
                ShareLink(item: log.sessionSummary) {
                    Label("Partager le résumé de session", systemImage: "square.and.arrow.up")
                }
                .frame(minHeight: 44)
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
