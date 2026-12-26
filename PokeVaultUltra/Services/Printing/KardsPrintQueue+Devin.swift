import Foundation
import SwiftData

extension KardsPrintQueue {
    /// Asks Devin where the label is on each page, crops to 100 × 150 and queues. Falls back to the local crop when Devin is unavailable.
    @MainActor
    @discardableResult
    func enqueueBordereauxWithDevin(
        files: [(data: Data, filename: String)], fallbackPreset: ThermalCarrierPreset,
        adjustments: ThermalCropAdjustments, context: ModelContext?,
        locate: ([Data]) async throws -> [DevinLabelBox?] = { try await DevinCardExpertService.shared.requestLabelBoxes(pageJPEGs: $0) }
    ) async -> BordereauBatchResult {
        let batch = Array(files.prefix(Self.maxBordereauxPerImport))
        let pages = batch.map { ThermalLabelCropperService.pageJPEGs(sourceData: $0.data) }
        let flat = Array(pages.joined().prefix(DevinLabelCropPlan.maxPages))

        var boxes: [DevinLabelBox?] = []
        var devinNote = ""
        if flat.isEmpty {
            devinNote = ""
        } else {
            do {
                boxes = try await locate(flat)
            } catch {
                devinNote = " · Devin indisponible (\(error.localizedDescription)) : découpe automatique utilisée"
            }
        }

        var result = BordereauBatchResult(ignored: max(0, files.count - batch.count))
        var offset = 0
        var cutByDevin = 0
        for (file, filePages) in zip(batch, pages) {
            let fileBoxes = (offset..<(offset + filePages.count)).map { $0 < boxes.count ? boxes[$0] : nil }
            offset += filePages.count
            let preset = ThermalLabelCropperService.detectCarrier(from: file.data) ?? fallbackPreset
            guard let thermal = ThermalLabelCropperService.cropPDFToThermal(
                sourceData: file.data, boxes: fileBoxes, fallbackPreset: preset, adjustments: adjustments) else {
                result.unreadable.append(file.filename)
                continue
            }
            let pendingCount = pending.count
            guard enqueueBordereau(sourcePDF: file.data, thermal: thermal, title: file.filename, context: context) != nil else {
                result.unreadable.append(file.filename)
                continue
            }
            if pending.count > pendingCount {
                result.queued += 1
                cutByDevin += fileBoxes.contains { $0 != nil } ? 1 : 0
            } else {
                result.duplicates += 1
            }
        }
        let devinPart = cutByDevin > 0 ? " · \(cutByDevin) découpé\(cutByDevin == 1 ? "" : "s") par Devin" : ""
        updateLastMessage(summary(for: result) + devinPart + devinNote)
        return result
    }
}
