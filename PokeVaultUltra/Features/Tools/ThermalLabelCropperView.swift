import SwiftUI
import UniformTypeIdentifiers
import UIKit
import PDFKit

struct ThermalLabelCropperView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(AppContainer.self) private var container
    var initialPDFURL: URL? = nil

    @State private var showFileImporter = false
    @State private var sourcePDFData: Data?
    @State private var sourceFilename: String = ""
    @State private var selectedPreset: ThermalCarrierPreset = .mondialRelay
    @State private var adjustments = ThermalCropAdjustments()
    @State private var previewImage: UIImage?
    @State private var previewRequest = 0
    @State private var exportedURL: URL?
    @State private var errorMessage: String?
    @State private var showBluetoothPrinter = false
    @AppStorage(DevinLabelCropPlan.enabledKey) private var devinCropEnabled = false
    @State private var isDevinCropping = false
    @ObservedObject private var devin = DevinCardExpertService.shared
    private let printer = KardsBluetoothPrinter.shared
    private let queue = KardsPrintQueue.shared

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    // Import PDF button
                    Button {
                        showFileImporter = true
                        Haptics.selection()
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "doc.badge.plus")
                                .font(.title3)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Choisir des PDF (jusqu'à 20)")
                                    .font(.subheadline.bold())
                                    .lineLimit(1)
                                Text("Sélectionne plusieurs bordereaux Vinted pour les imprimer d'un coup.")
                                    .font(KardsFont.micro)
                                    .foregroundStyle(KardsTokens.onAccent.opacity(0.8))
                            }
                            Spacer()
                        }
                        .padding(14)
                        .foregroundStyle(KardsTokens.onAccent)
                        .background(KardsTokens.accent())
                        .clipShape(RoundedRectangle(cornerRadius: KardsMetrics.rM, style: .continuous))
                    }
                    .buttonStyle(KardsPressStyle())

                    devinCropToggle
                    VintedDailyFolderRow(refreshToken: queue.jobs.count)

                    if let progress = queue.batchProgress {
                        ProgressView(value: Double(progress.done), total: Double(max(progress.total, 1))) {
                            Text("Impression \(progress.done)/\(progress.total)").kardsText(.caption)
                        }
                        .tint(KardsTokens.gain)
                    }
                    if let message = queue.lastMessage {
                        Text(message)
                            .font(KardsFont.micro)
                            .foregroundStyle(KardsTokens.textSecondary)
                    }

                    // Carrier presets
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Transporteur")
                            .font(KardsFont.caption)
                            .foregroundStyle(KardsTokens.textSecondary)

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(ThermalCarrierPreset.allCases) { preset in
                                    let selected = selectedPreset == preset
                                    Button {
                                        selectedPreset = preset
                                        adjustments = ThermalCropAdjustments(rotate90: preset.defaultRotate90)
                                        refreshPreview()
                                        Haptics.selection()
                                    } label: {
                                        Text(preset.rawValue)
                                            .font(.footnote.weight(.semibold))
                                            .padding(.horizontal, 12)
                                            .padding(.vertical, 7)
                                            .foregroundStyle(selected ? KardsTokens.onAccent : KardsTokens.text)
                                            .background(selected ? KardsTokens.accent() : KardsTokens.surfaceElevated)
                                            .clipShape(Capsule())
                                    }
                                    .buttonStyle(KardsPressStyle(scale: 0.96))
                                }
                            }
                        }
                    }
                    .kardsCard()

                    // Live 100x150 mm thermal preview
                    if let previewImage {
                        VStack(spacing: 10) {
                            HStack {
                                Text("Aperçu étiquette thermique 100×150 mm")
                                    .font(KardsFont.caption)
                                    .foregroundStyle(KardsTokens.textSecondary)
                                Spacer()
                                Toggle("Pivoter 90°", isOn: $adjustments.rotate90)
                                    .toggleStyle(.button)
                                    .font(.caption.bold())
                                    .onChange(of: adjustments.rotate90) { _, _ in refreshPreview() }
                            }

                            Image(uiImage: previewImage)
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                                .frame(maxHeight: 340)
                                .background(Color.white)
                                .clipShape(RoundedRectangle(cornerRadius: KardsMetrics.rS, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: KardsMetrics.rS, style: .continuous)
                                        .strokeBorder(KardsTokens.hairline, lineWidth: 1)
                                )
                        }
                        .kardsCard()

                        // Fine trim sliders
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text("Ajustement fin des marges")
                                    .font(KardsFont.caption)
                                    .foregroundStyle(KardsTokens.textSecondary)
                                Spacer()
                                Button("Réinitialiser") {
                                    adjustments = ThermalCropAdjustments(rotate90: selectedPreset.defaultRotate90)
                                    refreshPreview()
                                }
                                .font(.caption.bold())
                            }
                            trimSlider("Haut", value: $adjustments.topTrim)
                            trimSlider("Bas", value: $adjustments.bottomTrim)
                            trimSlider("Gauche", value: $adjustments.leftTrim)
                            trimSlider("Droite", value: $adjustments.rightTrim)
                        }
                        .kardsCard()

                        Button {
                            printViaBluetooth()
                        } label: {
                            Label(printer.isReady ? "Imprimer en Bluetooth" : "Imprimer en Bluetooth (\(printer.savedPrinterName ?? "connecter"))",
                                  systemImage: "dot.radiowaves.left.and.right")
                                .font(.subheadline.bold())
                                .lineLimit(1).minimumScaleFactor(0.8)
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .foregroundStyle(KardsTokens.onAccent)
                                .background(KardsTokens.gain)
                                .clipShape(RoundedRectangle(cornerRadius: KardsMetrics.rM, style: .continuous))
                        }
                        .buttonStyle(KardsPressStyle())
                        .accessibilityLabel("Imprimer le bordereau sur l'imprimante Bluetooth")
                        // Print / Share to Thermal Printer App
                        HStack(spacing: 10) {
                            Button {
                                printThermalPDF()
                            } label: {
                                Label("Imprimer (AirPrint)", systemImage: "printer.fill")
                                    .font(.subheadline.bold())
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 12)
                                    .foregroundStyle(KardsTokens.onAccent)
                                    .background(KardsTokens.gain)
                                    .clipShape(RoundedRectangle(cornerRadius: KardsMetrics.rM, style: .continuous))
                            }
                            .buttonStyle(KardsPressStyle())

                            Button {
                                exportThermalPDF()
                            } label: {
                                Label("App Thermique", systemImage: "square.and.arrow.up")
                                    .font(.subheadline.bold())
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 12)
                                    .foregroundStyle(KardsTokens.onAccent)
                                    .background(KardsTokens.accent())
                                    .clipShape(RoundedRectangle(cornerRadius: KardsMetrics.rM, style: .continuous))
                            }
                            .buttonStyle(KardsPressStyle())
                        }
                    } else {
                        KardsEmptyState(title: "Aucun bordereau ouvert",
                                        message: "Choisis tes PDF Vinted : KARDS garde seulement l'étiquette, au format 100 × 150 mm.")
                    }

                    if let errorMessage {
                        Text(errorMessage)
                            .font(KardsFont.caption)
                            .foregroundStyle(KardsTokens.loss)
                    }
                }
                .padding()
            }
            .background(KardsBackdrop())
            .navigationTitle("Bordereaux")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Fermer") { dismiss() } }
                ToolbarItem(placement: .primaryAction) {
                    Button { showBluetoothPrinter = true } label: { Image(systemName: "printer.fill") }
                        .accessibilityLabel("Réglages de l'imprimante Bluetooth")
                }
            }
            .fileImporter(
                isPresented: $showFileImporter,
                allowedContentTypes: [.pdf],
                allowsMultipleSelection: true
            ) { result in
                switch result {
                case .success(let urls):
                    guard !urls.isEmpty else { return }
                    if devinCropEnabled {
                        cropWithDevin(urls)
                        return
                    }
                    if urls.count == 1, let url = urls.first {
                        let accessed = url.startAccessingSecurityScopedResource()
                        defer { if accessed { url.stopAccessingSecurityScopedResource() } }
                        if let data = try? Data(contentsOf: url) {
                            previewImage = nil
                            sourcePDFData = data
                            sourceFilename = url.lastPathComponent
                            errorMessage = nil
                            if let detected = ThermalLabelCropperService.detectCarrier(from: data) { selectedPreset = detected }
                            refreshPreview()
                            Haptics.notification(.success)
                        } else {
                            errorMessage = "Impossible de lire le fichier PDF."
                        }
                    } else {
                        errorMessage = nil
                        let result = queue.enqueueBordereaux(urls: urls, fallbackPreset: selectedPreset,
                                                             adjustments: adjustments, context: modelContext)
                        if result.queued > 0 { Haptics.notification(.success) }
                        if printer.savedPrinterName != nil {
                            queue.printPending()
                        } else {
                            container.proposeNextStep(after: .pdfsImported(count: result.queued))
                            showBluetoothPrinter = true
                        }
                    }
                case .failure(let err):
                    errorMessage = err.localizedDescription
                }
            }
            .task(id: previewRequest) {
                guard let sourcePDFData else { return }
                do { try await Task.sleep(for: .milliseconds(140)) } catch { return }
                let preset = selectedPreset
                let crop = adjustments
                let image = await Task.detached(priority: .userInitiated) {
                    ThermalLabelCropperService.previewImage(sourceData: sourcePDFData, preset: preset, adjustments: crop)
                }.value
                guard !Task.isCancelled else { return }
                previewImage = image
                if image == nil { errorMessage = "Aperçu indisponible. Vérifie le PDF." }
            }
            .sheet(isPresented: $showBluetoothPrinter) { BluetoothPrinterView() }
            .sheet(item: Binding(
                get: { exportedURL.map { ShareableURL(url: $0) } },
                set: { if $0 == nil { exportedURL = nil } }
            )) { ShareSheet(activityItems: [$0.url]) }
            .task {
                if let url = initialPDFURL, sourcePDFData == nil {
                    let accessed = url.startAccessingSecurityScopedResource()
                    defer { if accessed { url.stopAccessingSecurityScopedResource() } }
                    if let data = try? Data(contentsOf: url) {
                        previewImage = nil
                        sourcePDFData = data
                        sourceFilename = url.lastPathComponent
                        if let detected = ThermalLabelCropperService.detectCarrier(from: data) {
                            selectedPreset = detected
                        }
                        refreshPreview()
                        if queue.printOnOpen { printViaBluetooth() }
                    }
                }
            }
        }
    }

    private var devinCropToggle: some View {
        VStack(alignment: .leading, spacing: KardsMetrics.s2) {
            Toggle("Faire découper par Devin", isOn: $devinCropEnabled)
                .font(.subheadline.bold())
                .foregroundStyle(KardsTokens.text)
                .frame(minHeight: 44)
            Text(isDevinCropping
                 ? devin.progressLabel
                 : "Devin repère l'étiquette sur le bon, KARDS la découpe en 100×150. Utilise des crédits Devin ; l'adresse de l'acheteur lui est envoyée.")
                .font(KardsFont.micro)
                .foregroundStyle(KardsTokens.textSecondary)
            if isDevinCropping { ProgressView().tint(KardsTokens.accent()) }
            if devinCropEnabled, let url = URL(string: "https://app.devin.ai/sessions/\(UserDefaults.standard.string(forKey: DevinLabelCropPlan.sessionKey) ?? DevinLabelCropPlan.defaultSessionID)") {
                Link("Ouvrir la session Devin « Bordereaux »", destination: url)
                    .font(KardsFont.caption)
                    .frame(minHeight: 44)
            }
        }
        .padding(14)
        .kardsCard(padding: 0)
    }

    private func cropWithDevin(_ urls: [URL]) {
        var files: [(data: Data, filename: String)] = []
        var unreadable = 0
        for url in urls.prefix(KardsPrintQueue.maxBordereauxPerImport) {
            let accessed = url.startAccessingSecurityScopedResource()
            defer { if accessed { url.stopAccessingSecurityScopedResource() } }
            do {
                files.append((data: try Data(contentsOf: url), filename: url.lastPathComponent))
            } catch {
                unreadable += 1
            }
        }
        errorMessage = unreadable > 0 ? "\(unreadable) fichier(s) impossible(s) à lire." : nil
        guard !files.isEmpty, !isDevinCropping else { return }
        isDevinCropping = true
        Task {
            let result = await queue.enqueueBordereauxWithDevin(files: files, fallbackPreset: selectedPreset,
                                                                adjustments: adjustments, context: modelContext)
            isDevinCropping = false
            guard result.queued > 0 else { return }
            Haptics.notification(.success)
            if printer.savedPrinterName != nil {
                queue.printPending()
            } else {
                showBluetoothPrinter = true
            }
        }
    }

    private func trimSlider(_ label: String, value: Binding<CGFloat>) -> some View {
        HStack {
            Text(label)
                .font(KardsFont.micro)
                .frame(width: 50, alignment: .leading)
            Slider(value: value, in: -0.08...0.25, step: 0.01)
                .onChange(of: value.wrappedValue) { _, _ in refreshPreview() }
        }
    }

    private func refreshPreview() {
        previewRequest &+= 1
    }

    private func generateThermalData() -> Data? {
        guard let sourcePDFData else { return nil }
        return ThermalLabelCropperService.cropPDFToThermal(
            sourceData: sourcePDFData,
            preset: selectedPreset,
            adjustments: adjustments
        )
    }

    private func printViaBluetooth() {
        guard let sourcePDFData else { return }
        let title = sourceFilename.isEmpty ? "Bordereau \(selectedPreset.rawValue)" : sourceFilename
        guard queue.enqueueBordereau(sourcePDF: sourcePDFData, preset: selectedPreset, adjustments: adjustments,
                                     title: title, context: modelContext) != nil else {
            errorMessage = queue.lastMessage ?? "Impossible de préparer l'étiquette pour l'imprimante."
            return
        }
        guard printer.savedPrinterName != nil else {
            showBluetoothPrinter = true
            return
        }
        queue.printPending()
        Haptics.notification(.success)
    }

    private func printThermalPDF() {
        guard let data = generateThermalData() else { return }
        let printInfo = UIPrintInfo(dictionary: nil)
        printInfo.outputType = .grayscale
        printInfo.jobName = "Bordereau Thermique 100x150"
        let controller = UIPrintInteractionController.shared
        controller.printInfo = printInfo
        controller.printingItem = data
        controller.present(animated: true)
    }

    private func exportThermalPDF() {
        guard let data = generateThermalData() else { return }
        let outURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("Bordereau_Thermique_100x150.pdf")
        try? data.write(to: outURL, options: .atomic)
        exportedURL = outURL
        Haptics.notification(.success)
    }
}
