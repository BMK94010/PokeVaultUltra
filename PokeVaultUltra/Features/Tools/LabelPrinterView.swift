import SwiftUI
import PDFKit

struct LabelPrinterView: View {
    @Environment(\.dismiss) private var dismiss
    let items: [StockItem]

    @State private var format: LabelPaperFormat = .a4Grid3x8
    @State private var pdfData: Data = Data()

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                Picker("Format", selection: $format) {
                    ForEach(LabelPaperFormat.allCases) { f in Text(f.rawValue).tag(f) }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)

                if !pdfData.isEmpty {
                    PDFKitPreviewRepresentable(data: pdfData)
                        .clipShape(RoundedRectangle(cornerRadius: KardsMetrics.rS))
                        .padding(.horizontal)
                }

                Button {
                    printPDF()
                } label: {
                    Label("Imprimer via AirPrint (\(items.count) étiquettes)", systemImage: "printer.fill")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                }
                .buttonStyle(KardsProminentStyle())
                .tint(KardsTokens.accent())
                .padding(.horizontal)

                Button {
                    KardsPrintQueue.shared.printLabels(items.map { item in { ThermalLabelTemplates.productLabel(for: item) } },
                                                       label: "\(items.count) étiquette\(items.count > 1 ? "s" : "") produit")
                } label: {
                    Label("Imprimante Bluetooth 100×150 (\(items.count))", systemImage: "dot.radiowaves.left.and.right")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                }
                .buttonStyle(KardsProminentStyle())
                .tint(KardsTokens.gain)
                .disabled(items.isEmpty)
                .accessibilityLabel("Imprimer les étiquettes produit sur l'imprimante Bluetooth")
                .padding(.horizontal)
                .padding(.bottom)
            }
            .background(KardsTokens.canvas)
            .navigationTitle("Étiquettes QR")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Fermer") { dismiss() } }
            }
            .onAppear { regenerate() }
            .onChange(of: format) { _, _ in regenerate() }
        }
    }

    private func regenerate() {
        pdfData = LabelPDFGenerator.generatePDF(items: items, format: format)
    }

    private func printPDF() {
        let controller = UIPrintInteractionController.shared
        let info = UIPrintInfo(dictionary: nil)
        info.outputType = .general
        info.jobName = "Étiquettes KARDS"
        controller.printInfo = info
        controller.printingItem = pdfData
        controller.present(animated: true)
    }
}

private struct PDFKitPreviewRepresentable: UIViewRepresentable {
    let data: Data

    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        view.autoScales = true
        view.document = PDFDocument(data: data)
        return view
    }

    func updateUIView(_ uiView: PDFView, context: Context) {
        uiView.document = PDFDocument(data: data)
    }
}
