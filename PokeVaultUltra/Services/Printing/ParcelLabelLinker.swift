import Foundation
import OSLog
import SwiftData

/// Keeps a copy of each cropped 100 × 150 label next to the parcel whose tracking number (or recipient) appears in the PDF.
enum ParcelLabelLinker {
    private static let logger = Logger(subsystem: "com.pokevault.ultra", category: "labels")

    static var directory: URL? {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first?
            .appendingPathComponent("KardsLabels", isDirectory: true)
    }

    static func normalized(_ string: String) -> String {
        string.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
            .uppercased()
            .filter { $0.isLetter || $0.isNumber }
    }

    /// True when `needle` (tracking number or name) is long enough to be meaningful and appears in `text`, ignoring spaces and case.
    static func text(_ text: String, mentions needle: String, minimumLength: Int) -> Bool {
        normalizedText(normalized(text), mentions: needle, minimumLength: minimumLength)
    }

    private static func normalizedText(_ normalizedText: String, mentions needle: String, minimumLength: Int) -> Bool {
        let key = normalized(needle)
        return key.count >= minimumLength && normalizedText.contains(key)
    }

    static func match(text: String, parcels: [Parcel]) -> Parcel? {
        let open = parcels.filter { $0.status == .toPrepare || $0.status == .packed }
        guard !open.isEmpty else { return nil }
        let haystack = normalized(text)
        return open.first { normalizedText(haystack, mentions: $0.trackingNumber, minimumLength: 6) }
            ?? open.first { normalizedText(haystack, mentions: $0.recipientName, minimumLength: 6) }
    }

    private static var openParcelsDescriptor: FetchDescriptor<Parcel> {
        let toPrepare = ParcelStatus.toPrepare.rawValue
        let packed = ParcelStatus.packed.rawValue
        return FetchDescriptor<Parcel>(predicate: #Predicate { $0.statusRaw == toPrepare || $0.statusRaw == packed })
    }

    static func labelURL(for parcel: Parcel) -> URL? {
        guard let name = parcel.labelPDFFilename, let directory else { return nil }
        let url = directory.appendingPathComponent(name)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    /// Returns the linked parcel id, or nil when no open parcel matches.
    static func attach(thermalPDF: Data, sourceText: String, context: ModelContext) -> UUID? {
        do {
            let parcels = try context.fetch(openParcelsDescriptor)
            guard let parcel = match(text: sourceText, parcels: parcels), let directory else { return nil }
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let name = "\(parcel.id.uuidString).pdf"
            try thermalPDF.write(to: directory.appendingPathComponent(name), options: .atomic)
            parcel.labelPDFFilename = name
            try context.save()
            return parcel.id
        } catch {
            logger.error("Label link failed: \(String(describing: error), privacy: .public)")
            return nil
        }
    }
}
