import SwiftUI

/// Copies, density and alignment for 100 × 150 mm labels.
struct PrinterOptionsSection: View {
    @Bindable private var queue = KardsPrintQueue.shared

    var body: some View {
        VStack(alignment: .leading, spacing: KardsMetrics.s2) {
            Text("Réglages d'impression · 100 × 150 mm").font(.subheadline.bold()).foregroundStyle(KardsTokens.text)
            Stepper("Copies : \(queue.options.copies)", value: $queue.options.copies, in: ThermalPrintOptions.copiesRange)
            Stepper("Densité : \(queue.options.density)", value: $queue.options.density, in: ThermalPrintOptions.densityRange)
            Stepper("Décalage horizontal : \(queue.options.offsetXMM.formatted()) mm", value: $queue.options.offsetXMM,
                    in: ThermalPrintOptions.offsetRange, step: 0.5)
            Stepper("Décalage vertical : \(queue.options.offsetYMM.formatted()) mm", value: $queue.options.offsetYMM,
                    in: ThermalPrintOptions.offsetRange, step: 0.5)
            Text("Étiquette en portrait : 100 mm de large × 150 mm de haut. Augmente la densité si les codes-barres sont pâles.")
                .font(KardsFont.micro)
                .foregroundStyle(KardsTokens.textSecondary)
        }
        .font(KardsFont.caption)
        .foregroundStyle(KardsTokens.text)
        .kardsCard()
    }
}

/// In-app automations: print on open, print when nearby, quiet hours, parcel linking, thank-you label.
struct PrinterAutomationSection: View {
    @Bindable private var queue = KardsPrintQueue.shared

    var body: some View {
        VStack(alignment: .leading, spacing: KardsMetrics.s2) {
            Text("Automatisations").font(.subheadline.bold()).foregroundStyle(KardsTokens.text)
            Toggle("Imprimer dès qu'un bordereau PDF est ouvert dans KARDS", isOn: $queue.printOnOpen)
            Toggle("Imprimer la file dès que l'imprimante est à portée", isOn: $queue.printWhenNearby)
                .onChange(of: queue.printWhenNearby) { _, enabled in
                    if enabled { Task { _ = await NotificationManager.requestAuthorization() } }
                }
            Toggle("Heures calmes (pas d'impression auto 22 h – 8 h)", isOn: $queue.quietHours)
            Toggle("Relier chaque bordereau à son colis (n° de suivi)", isOn: $queue.linkParcels)
            Toggle("Étiquette « Merci » après chaque bordereau", isOn: $queue.thankYouAfterLabel)
            if queue.thankYouAfterLabel {
                TextField("Message de remerciement", text: $queue.thankYouMessage, axis: .vertical)
                    .lineLimit(2...4)
                    .textFieldStyle(.roundedBorder)
            }
            Text("Astuce : app Raccourcis > Automatisation > « En arrivant à la maison » > action KARDS « Imprimer les étiquettes en attente ».")
                .font(KardsFont.micro)
                .foregroundStyle(KardsTokens.textSecondary)
        }
        .font(KardsFont.caption)
        .tint(KardsTokens.gain)
        .foregroundStyle(KardsTokens.text)
        .kardsCard()
    }
}

/// Prints a whole series of labels in one go (e.g. 40 « Merci » labels for the week's parcels).
struct SeriesPrintSection: View {
    @State private var count = 40
    private let queue = KardsPrintQueue.shared

    var body: some View {
        VStack(alignment: .leading, spacing: KardsMetrics.s2) {
            Text("Impression en série").font(.subheadline.bold()).foregroundStyle(KardsTokens.text)
            Stepper("Étiquettes « Merci » : \(count)", value: $count, in: 1...100)
                .font(KardsFont.caption)
            Button {
                Haptics.selection()
                queue.printThankYouSeries(count: count)
            } label: {
                Label("Imprimer \(count) étiquettes d'un coup", systemImage: "square.stack.3d.down.right")
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(KardsProminentStyle())
            .tint(KardsTokens.gain)
            .disabled(queue.isPrinting)
            .accessibilityLabel("Imprimer \(count) étiquettes Merci d'un coup")
            Text("Les étiquettes partent une par une (compteur ci-dessous). Pour 40 étiquettes produit, sélectionne tes objets puis « Étiquettes QR » > Imprimante Bluetooth.")
                .font(KardsFont.micro)
                .foregroundStyle(KardsTokens.textSecondary)
        }
        .kardsCard()
    }
}

/// Waiting labels and the last printed ones (one tap to reprint).
struct PrintQueueSection: View {
    private let queue = KardsPrintQueue.shared

    var body: some View {
        VStack(alignment: .leading, spacing: KardsMetrics.s2) {
            HStack {
                Text("File d'impression").font(.subheadline.bold()).foregroundStyle(KardsTokens.text)
                Spacer()
                if !queue.pending.isEmpty {
                    Button("Tout imprimer (\(queue.pending.count))") { queue.printPending() }
                        .font(.caption.bold())
                        .frame(minHeight: 44)
                        .disabled(queue.isPrinting)
                        .accessibilityLabel("Imprimer toutes les étiquettes en attente")
                }
            }
            if queue.pending.isEmpty {
                Text("Aucune étiquette en attente.").font(KardsFont.caption).foregroundStyle(KardsTokens.textSecondary)
            }
            ForEach(queue.pending) { job in
                row(job, icon: "clock") {
                    Button { queue.remove(job) } label: { Image(systemName: "xmark.circle.fill") }
                        .frame(width: 44, height: 44)
                        .accessibilityLabel("Retirer \(job.title) de la file")
                }
                .kardsRowActions(
                    primary: .init("Tout imprimer", icon: "printer.fill") { queue.printPending() },
                    menu: [.init("Retirer de la file", icon: "trash", isDestructive: true) { queue.remove(job) }]
                )
            }
            if !queue.history.isEmpty {
                Text("Déjà imprimées").font(KardsFont.micro).foregroundStyle(KardsTokens.textSecondary).padding(.top, KardsMetrics.s2)
                ForEach(queue.history.prefix(5)) { job in
                    row(job, icon: "checkmark.circle") {
                        Button { queue.reprint(job) } label: { Image(systemName: "arrow.clockwise") }
                            .frame(width: 44, height: 44)
                            .accessibilityLabel("Réimprimer \(job.title)")
                    }
                    .kardsRowActions(primary: .init("Réimprimer", icon: "arrow.clockwise") { queue.reprint(job) })
                }
            }
            if let progress = queue.batchProgress {
                ProgressView(value: Double(progress.done), total: Double(max(progress.total, 1))) {
                    Text("Impression \(progress.done)/\(progress.total)…").font(KardsFont.caption)
                }
                .tint(KardsTokens.gain)
            }
            if let message = queue.lastMessage {
                Text(message).font(KardsFont.micro).foregroundStyle(KardsTokens.textSecondary)
            }
        }
        .kardsCard()
    }

    private func row<Trailing: View>(_ job: KardsPrintJob, icon: String, @ViewBuilder trailing: () -> Trailing) -> some View {
        HStack(spacing: KardsMetrics.s2) {
            Image(systemName: icon).foregroundStyle(KardsTokens.textSecondary)
            VStack(alignment: .leading, spacing: 2) {
                Text(job.title).font(KardsFont.caption).foregroundStyle(KardsTokens.text).lineLimit(1)
                Text((job.printedAt ?? job.createdAt).formatted(date: .abbreviated, time: .shortened)
                     + (job.parcelID == nil ? "" : " · relié au colis"))
                    .font(KardsFont.micro).foregroundStyle(KardsTokens.textSecondary)
            }
            Spacer()
            trailing().foregroundStyle(KardsTokens.textSecondary)
        }
    }
}
