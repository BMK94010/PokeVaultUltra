import SwiftData
import SwiftUI

/// Ajout #1 — full-screen 9:16 opening overlay made to be screen-recorded (TikTok / Shorts, no voice needed).
struct DropAndRipLiveView: View {
    struct Hit: Identifiable {
        let id = UUID()
        let name: String
        let priceEUR: Double
        let elapsed: TimeInterval
    }

    @Environment(\.modelContext) private var modelContext
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var productName = ""
    @State private var costEUR: Double = 0
    @State private var packs = 1
    @State private var startedAt: Date?
    @State private var hits: [Hit] = []
    @State private var hitName = ""
    @State private var hitPrice: Double = 0
    @State private var savedMessage: String?

    private var totalEUR: Double { hits.reduce(0) { $0 + $1.priceEUR } }
    private var netEUR: Double { totalEUR - costEUR }
    private var roiPercent: Double { costEUR > 0 ? netEUR / costEUR * 100 : 0 }
    private let quickPrices: [Double] = [2, 5, 10, 20, 50, 100]

    var body: some View {
        Group {
            if let startedAt {
                live(startedAt: startedAt)
            } else {
                setup
            }
        }
        .navigationTitle("Drop & Rip Live")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var setup: some View {
        KardsScreen {
            Text("Remplis l'ouverture, lance l'enregistrement d'écran iOS (ou le Studio 9:16), puis ajoute chaque hit : la jauge raconte la vidéo à ta place.")
                .kardsText(.callout)
                .foregroundStyle(KardsTokens.textSecondary)
            VStack(alignment: .leading, spacing: KardsMetrics.s3) {
                TextField("Produit (ex. Display 151 JP)", text: $productName)
                    .textFieldStyle(.roundedBorder)
                TextField("Prix payé", value: $costEUR, format: .currency(code: "EUR"))
                    .keyboardType(.decimalPad)
                    .textFieldStyle(.roundedBorder)
                Stepper("Boosters : \(packs)", value: $packs, in: 1...36)
            }
            .kardsCard(padding: KardsMetrics.s3)
            Button {
                hits = []
                savedMessage = nil
                startedAt = Date()
                Haptics.medium()
            } label: {
                Label("Démarrer l'ouverture", systemImage: "flame.fill")
                    .frame(maxWidth: .infinity, minHeight: 48)
            }
            .buttonStyle(.borderedProminent)
            .tint(KardsTokens.loss)
            .disabled(productName.trimmingCharacters(in: .whitespaces).isEmpty)
            .accessibilityLabel(Text("Démarrer l'ouverture"))
            if let savedMessage {
                Text(savedMessage).kardsText(.callout).foregroundStyle(KardsTokens.gain)
            }
        }
    }

    private func live(startedAt: Date) -> some View {
        VStack(spacing: KardsMetrics.s4) {
            TimelineView(.periodic(from: startedAt, by: 1)) { context in
                Text(Duration.seconds(context.date.timeIntervalSince(startedAt)).formatted(.time(pattern: .minuteSecond)))
                    .kardsText(.mono)
                    .foregroundStyle(KardsTokens.textSecondary)
            }
            Text(productName).kardsText(.title2).foregroundStyle(KardsTokens.text).lineLimit(1)
            VStack(spacing: KardsMetrics.s1) {
                Text(totalEUR.formatted(.currency(code: "EUR")))
                    .kardsText(.amountL)
                    .foregroundStyle(netEUR >= 0 ? KardsTokens.gain : KardsTokens.text)
                    .contentTransition(.numericText())
                Text("payé \(costEUR.formatted(.currency(code: "EUR"))) · \(netEUR >= 0 ? "+" : "")\(Int(roiPercent)) %")
                    .kardsText(.bodyStrong)
                    .foregroundStyle(netEUR >= 0 ? KardsTokens.gain : KardsTokens.loss)
                KardsProgress(value: costEUR > 0 ? totalEUR / costEUR : 0, tint: netEUR >= 0 ? KardsTokens.gain : KardsTokens.warning)
                    .padding(.horizontal, KardsMetrics.s6)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("Total tiré"))
            .accessibilityValue(Text("\(totalEUR.formatted(.currency(code: "EUR"))), rentabilité \(Int(roiPercent)) %"))

            ScrollView {
                VStack(spacing: KardsMetrics.s2) {
                    ForEach(hits.reversed()) { hit in
                        HStack {
                            Text(hit.name).kardsText(.body).foregroundStyle(KardsTokens.text).lineLimit(1)
                            Spacer()
                            Text(hit.priceEUR.formatted(.currency(code: "EUR")))
                                .kardsText(.bodyStrong)
                                .foregroundStyle(hit.priceEUR >= 50 ? KardsTokens.warning : KardsTokens.gain)
                        }
                        .kardsCard(padding: KardsMetrics.s2)
                        .transition(reduceMotion ? AnyTransition.opacity : AnyTransition.move(edge: .top).combined(with: .opacity))
                    }
                }
            }

            hitComposer(startedAt: startedAt)
        }
        .padding(KardsMetrics.s4)
        .background(KardsTokens.canvas.ignoresSafeArea())
    }

    private func hitComposer(startedAt: Date) -> some View {
        VStack(spacing: KardsMetrics.s2) {
            TextField("Carte tirée", text: $hitName)
                .textFieldStyle(.roundedBorder)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: KardsMetrics.s2) {
                    ForEach(quickPrices, id: \.self) { price in
                        Button {
                            addHit(price: price, startedAt: startedAt)
                        } label: {
                            Text(price.formatted(.currency(code: "EUR").precision(.fractionLength(0))))
                                .frame(minWidth: 52, minHeight: 44)
                        }
                        .buttonStyle(.bordered)
                        .tint(price >= 50 ? KardsTokens.warning : KardsTokens.gain)
                        .accessibilityLabel(Text("Ajouter un hit à \(Int(price)) euros"))
                    }
                }
            }
            HStack(spacing: KardsMetrics.s2) {
                TextField("Autre prix", value: $hitPrice, format: .currency(code: "EUR"))
                    .keyboardType(.decimalPad)
                    .textFieldStyle(.roundedBorder)
                Button {
                    addHit(price: hitPrice, startedAt: startedAt)
                } label: {
                    Image(systemName: "plus.circle.fill").font(.title2)
                }
                .kardsIconButtonAccessibility("Ajouter le hit")
                .disabled(hitPrice <= 0)
                Button {
                    finish()
                } label: {
                    Text("Terminer").frame(minHeight: 44)
                }
                .buttonStyle(.borderedProminent)
                .tint(KardsTokens.accent())
                .accessibilityLabel(Text("Terminer et enregistrer l'ouverture"))
            }
        }
    }

    private func addHit(price: Double, startedAt: Date) {
        guard price > 0 else { return }
        let name = hitName.trimmingCharacters(in: .whitespaces).isEmpty ? "Hit \(hits.count + 1)" : hitName
        KardsMotion.animate(KardsMotion.snappy) {
            hits.append(Hit(name: name, priceEUR: price, elapsed: Date().timeIntervalSince(startedAt)))
        }
        hitName = ""
        hitPrice = 0
        if price >= 50 { Haptics.hitJackpot() } else { Haptics.light() }
        KardsAnnouncer.announce("\(name), total \(totalEUR.formatted(.currency(code: "EUR")))")
    }

    private func finish() {
        let summary = hits.map { "\($0.name) \($0.priceEUR.formatted(.currency(code: "EUR")))" }.joined(separator: ", ")
        let session = OpeningSession(
            productName: productName,
            sealedCostEUR: costEUR,
            packsOpened: packs,
            hitsSummary: summary,
            hitsTotalValueEUR: totalEUR,
            notes: "Drop & Rip Live"
        )
        modelContext.insert(session)
        do {
            try modelContext.save()
            savedMessage = "Ouverture enregistrée dans le journal (\(netEUR >= 0 ? "+" : "")\(netEUR.formatted(.currency(code: "EUR"))))."
            Haptics.success()
        } catch {
            savedMessage = "Enregistrement impossible : \(error.localizedDescription)"
        }
        startedAt = nil
    }
}
