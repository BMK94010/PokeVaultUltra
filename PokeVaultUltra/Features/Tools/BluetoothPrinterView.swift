import SwiftUI

/// Pairs KARDS with a BLE label printer (FlashLabel Y41BT…) and prints a test page.
struct BluetoothPrinterView: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable private var printer = KardsBluetoothPrinter.shared

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: KardsMetrics.s4) {
                    statusCard
                    tipCard
                    languagePicker
                    scanSection
                    if printer.savedPrinterName != nil { savedActions }
                    PrintQueueSection()
                    SeriesPrintSection()
                    PrinterAutomationSection()
                    PrinterOptionsSection()
                }
                .padding(KardsMetrics.s5)
            }
            .background(KardsTokens.canvas)
            .navigationTitle("Imprimante Bluetooth")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fermer") { dismiss() }
                        .accessibilityLabel("Fermer l'imprimante Bluetooth")
                }
            }
            .onAppear { printer.activate() }
            .onDisappear { printer.stopScan() }
        }
    }

    private var statusCard: some View {
        HStack(spacing: KardsMetrics.s3) {
            Image(systemName: statusIcon)
                .font(.title2)
                .foregroundStyle(statusTint)
                .frame(width: 44, height: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(statusTitle).font(.headline).foregroundStyle(KardsTokens.text)
                Text(printer.savedPrinterName.map { "Imprimante associée : \($0)" } ?? "Aucune imprimante associée")
                    .font(KardsFont.caption)
                    .foregroundStyle(KardsTokens.textSecondary)
            }
            Spacer()
        }
        .kardsCard()
        .accessibilityElement(children: .combine)
    }

    private var tipCard: some View {
        Text("Ferme d'abord FlashLabel (ou déconnecte l'imprimante dans l'app) : l'imprimante n'accepte qu'une connexion Bluetooth à la fois. Inutile de l'associer dans Réglages > Bluetooth.")
            .font(KardsFont.caption)
            .foregroundStyle(KardsTokens.textSecondary)
            .kardsCard()
    }

    private var languagePicker: some View {
        VStack(alignment: .leading, spacing: KardsMetrics.s2) {
            Text("Langage de l'imprimante").font(.subheadline.bold()).foregroundStyle(KardsTokens.text)
            Picker("Langage de l'imprimante", selection: $printer.language) {
                ForEach(ThermalPrinterLanguage.allCases) { Text($0.label).tag($0) }
            }
            .pickerStyle(.segmented)
            Text("Si la page test sort blanche ou en caractères bizarres, essaie l'autre langage.")
                .font(KardsFont.micro)
                .foregroundStyle(KardsTokens.textSecondary)
        }
    }

    private var scanSection: some View {
        VStack(alignment: .leading, spacing: KardsMetrics.s2) {
            Button {
                Haptics.selection()
                printer.startScan()
            } label: {
                Label(printer.status == .scanning ? "Recherche en cours…" : "Rechercher les imprimantes",
                      systemImage: "dot.radiowaves.left.and.right")
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(KardsProminentStyle())
            .disabled(printer.status == .scanning)
            .accessibilityLabel("Rechercher les imprimantes Bluetooth")

            ForEach(printer.discovered) { device in
                Button {
                    Haptics.selection()
                    printer.connect(device.id)
                } label: {
                    HStack {
                        Image(systemName: KardsBluetoothPrinter.looksLikePrinter(device.name) ? "printer.fill" : "wave.3.right")
                        Text(device.name).foregroundStyle(KardsTokens.text).lineLimit(1)
                        Spacer()
                        Text("Connecter").font(.caption.bold()).foregroundStyle(KardsTokens.accent())
                    }
                    .frame(minHeight: 44)
                }
                .kardsCard()
                .accessibilityLabel("Connecter \(device.name)")
            }
        }
    }

    private var savedActions: some View {
        VStack(spacing: KardsMetrics.s2) {
            Button {
                Haptics.selection()
                let page = ThermalPrinterCommands.testPage(printerName: printer.savedPrinterName ?? "")
                KardsPrintQueue.shared.printImages([page], label: "Page test")
            } label: {
                Label("Imprimer une page test", systemImage: "printer.fill")
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(KardsProminentStyle())
            .tint(KardsTokens.gain)
            .accessibilityLabel("Imprimer une page test")

            Button(role: .destructive) {
                printer.forget()
            } label: {
                Text("Oublier cette imprimante").frame(maxWidth: .infinity, minHeight: 44)
            }
            .accessibilityLabel("Oublier cette imprimante")
        }
    }

    private var statusTitle: String {
        switch printer.status {
        case .idle: return printer.savedPrinterName == nil ? "Prête à rechercher" : "Déconnectée"
        case .bluetoothOff: return "Active le Bluetooth"
        case .unauthorized: return "Autorise le Bluetooth dans Réglages > KARDS"
        case .scanning: return "Recherche…"
        case .connecting(let name): return "En attente de \(name)…"
        case .connected(let name): return "Connectée à \(name)"
        case .printing(let progress): return "Impression… \(Int(progress * 100)) %"
        case .failed(let message): return message
        }
    }

    private var statusIcon: String {
        switch printer.status {
        case .connected, .printing: return "printer.fill"
        case .failed, .unauthorized, .bluetoothOff: return "exclamationmark.triangle.fill"
        default: return "printer"
        }
    }

    private var statusTint: Color {
        switch printer.status {
        case .connected, .printing: return KardsTokens.gain
        case .failed, .unauthorized, .bluetoothOff: return KardsTokens.loss
        default: return KardsTokens.textSecondary
        }
    }
}
