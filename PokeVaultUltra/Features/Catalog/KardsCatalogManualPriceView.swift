import SwiftUI

struct KardsKoreanPriceHistoryView: View {
    @Environment(AppContainer.self) private var container
    let priceKey: String
    var onChange: () -> Void = {}

    @State private var observations: [KoreanPriceObservation] = []
    @State private var amountText = ""
    @State private var inWon = true
    @State private var note = ""
    @State private var errorText: String?
    @FocusState private var amountFocused: Bool

    var body: some View {
        let theme = container.surfaceTheme
        let accent = theme.accent(for: container.activeWorkspace)
        VStack(alignment: .leading, spacing: 10) {
            Text("Tes prix relevés")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(theme.textPrimary)
            Text("Note ici les prix observés. Dès qu'il y en a un, il remplace l'estimation calculée.")
                .font(.caption)
                .foregroundStyle(theme.textSecondary)

            HStack(spacing: 8) {
                TextField(inWon ? "Prix en ₩" : "Prix en €", text: $amountText)
                    .keyboardType(.decimalPad)
                    .focused($amountFocused)
                    .padding(.horizontal, 12)
                    .frame(minHeight: KardsTokens.minTouch)
                    .background(theme.surfaceElevated, in: RoundedRectangle(cornerRadius: KardsMetrics.rS))
                Picker("Devise", selection: $inWon) {
                    Text("₩").tag(true)
                    Text("€").tag(false)
                }
                .pickerStyle(.segmented)
                .frame(width: 96)
            }
            TextField("Note (état, vendeur…)", text: $note)
                .padding(.horizontal, 12)
                .frame(minHeight: KardsTokens.minTouch)
                .background(theme.surfaceElevated, in: RoundedRectangle(cornerRadius: KardsMetrics.rS))

            Button("Ajouter ce prix") { Task { await add() } }
                .buttonStyle(KardsButtonStyle(kind: .secondary, workspace: container.activeWorkspace))
                .disabled(parsedAmount == nil)

            if let errorText {
                Text(errorText).font(.footnote).foregroundStyle(KardsTokens.loss)
            }

            ForEach(observations) { observation in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(observation.priceEUR.formatted(.currency(code: "EUR")))
                            .font(.subheadline.weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(theme.textPrimary)
                        Text(detail(for: observation))
                            .font(.caption)
                            .foregroundStyle(theme.textSecondary)
                    }
                    Spacer()
                    Button {
                        Task { await remove(observation) }
                    } label: {
                        Image(systemName: "trash")
                            .foregroundStyle(KardsTokens.loss)
                            .frame(width: KardsTokens.minTouch, height: KardsTokens.minTouch)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Supprimer ce prix")
                }
            }
            .tint(accent)
        }
        .kardsCard(theme: theme, padding: 14)
        .task(id: priceKey) { await reload() }
    }

    private var parsedAmount: Double? {
        let value = Double(amountText.replacingOccurrences(of: ",", with: ".").replacingOccurrences(of: " ", with: ""))
        return (value ?? 0) > 0 ? value : nil
    }

    private func detail(for observation: KoreanPriceObservation) -> String {
        var parts = [observation.date.formatted(date: .abbreviated, time: .omitted), observation.source]
        if let won = observation.priceKRW {
            parts.append("\(won.formatted(.number.precision(.fractionLength(0)))) ₩")
        }
        if !observation.note.isEmpty { parts.append(observation.note) }
        return parts.joined(separator: " · ")
    }

    private func reload() async {
        observations = await KardsKoreanPriceBook.shared.observations(for: priceKey)
    }

    private func add() async {
        guard let amount = parsedAmount else { return }
        errorText = nil
        var observation = KoreanPriceObservation(priceEUR: amount, note: note.trimmingCharacters(in: .whitespaces))
        if inWon {
            _ = await container.currencyService.convertToEUR(amount: 1, from: "KRW")
            guard let rate = await container.currencyService.currentRates()["KRW"], rate > 0 else {
                errorText = "Taux de change indisponible pour l'instant. Saisis le prix en euros."
                return
            }
            observation.priceKRW = amount
            observation.priceEUR = (amount / rate * 100).rounded() / 100
        }
        await KardsKoreanPriceBook.shared.add(observation, for: priceKey)
        amountText = ""
        note = ""
        amountFocused = false
        Haptics.success()
        await reload()
        onChange()
    }

    private func remove(_ observation: KoreanPriceObservation) async {
        await KardsKoreanPriceBook.shared.remove(id: observation.id, for: priceKey)
        await reload()
        onChange()
    }
}
