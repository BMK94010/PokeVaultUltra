import Foundation
import SwiftData

struct BordereauBatchResult: Equatable {
    var queued = 0
    var duplicates = 0
    var unreadable: [String] = []
    var ignored = 0
}

extension KardsPrintQueue {
    static let maxBordereauxPerImport = 20

    @discardableResult
    func enqueueBordereaux(urls: [URL], fallbackPreset: ThermalCarrierPreset,
                           adjustments: ThermalCropAdjustments, context: ModelContext?) -> BordereauBatchResult {
        var files: [(data: Data, filename: String)] = []
        var unreadable: [String] = []

        for url in urls.prefix(Self.maxBordereauxPerImport) {
            let accessed = url.startAccessingSecurityScopedResource()
            let data = try? Data(contentsOf: url)
            if accessed { url.stopAccessingSecurityScopedResource() }
            guard let data else {
                unreadable.append(url.lastPathComponent)
                continue
            }
            files.append((data: data, filename: url.lastPathComponent))
        }

        var result = enqueueBordereaux(files: files, fallbackPreset: fallbackPreset,
                                       adjustments: adjustments, context: context)
        result.unreadable.insert(contentsOf: unreadable, at: 0)
        result.ignored = max(0, urls.count - Self.maxBordereauxPerImport)
        updateLastMessage(summary(for: result))
        return result
    }

    @discardableResult
    func enqueueBordereaux(files: [(data: Data, filename: String)], fallbackPreset: ThermalCarrierPreset,
                           adjustments: ThermalCropAdjustments, context: ModelContext?) -> BordereauBatchResult {
        let batch = Array(files.prefix(Self.maxBordereauxPerImport))
        var result = BordereauBatchResult(ignored: max(0, files.count - batch.count))

        for file in batch {
            let preset = ThermalLabelCropperService.detectCarrier(from: file.data) ?? fallbackPreset
            let pendingCount = pending.count
            guard enqueueBordereau(sourcePDF: file.data, preset: preset, adjustments: adjustments,
                                   title: file.filename, context: context) != nil else {
                result.unreadable.append(file.filename)
                continue
            }
            if pending.count > pendingCount {
                result.queued += 1
            } else {
                result.duplicates += 1
            }
        }

        updateLastMessage(summary(for: result))
        return result
    }

    private func summary(for result: BordereauBatchResult) -> String {
        var segments: [String] = []
        if result.queued > 0 {
            segments.append("\(result.queued) bordereau\(result.queued == 1 ? "" : "x") ajouté\(result.queued == 1 ? "" : "s") à la file")
        }
        if result.duplicates > 0 {
            segments.append("\(result.duplicates) déjà en attente")
        }
        if !result.unreadable.isEmpty {
            let count = result.unreadable.count
            segments.append("\(count) fichier\(count == 1 ? "" : "s") illisible\(count == 1 ? "" : "s")")
        }
        if result.ignored > 0 {
            segments.append("\(result.ignored) fichier\(result.ignored == 1 ? "" : "s") ignoré\(result.ignored == 1 ? "" : "s") (20 max)")
        }
        return segments.isEmpty ? "Aucun bordereau ajouté." : segments.joined(separator: " · ")
    }
}
