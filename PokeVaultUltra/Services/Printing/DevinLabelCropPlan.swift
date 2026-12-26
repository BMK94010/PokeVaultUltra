import CoreGraphics
import Foundation

/// Where Devin found the shipping label on one page: normalized box (origin top-left) and clockwise rotation.
struct DevinLabelBox: Equatable {
    var rect: CGRect
    var rotation: Int

    /// Rejects boxes outside the page or too small to hold a label.
    init?(x: Double, y: Double, w: Double, h: Double, rotation: Int = 0) {
        let rect = CGRect(x: x, y: y, width: w, height: h).intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
        guard !rect.isNull, rect.width >= 0.15, rect.height >= 0.10 else { return nil }
        self.rect = rect
        self.rotation = [0, 90, 180, 270].contains(rotation) ? rotation : 0
    }
}

enum DevinLabelCropPlan {
    static let version = 1
    static let sessionKey = "pv.devin.labelSessionID.v1"
    /// Ready-made « KARDS · Bordereaux » session; a custom one replaces it only when this one is gone.
    static let defaultSessionID = "509cf9687f6540669f3011d3b8d7f7a4"
    static let enabledKey = "pv.auto.devinLabelCrop.enabled.v1"
    static let maxPages = 20

    static let sessionPrompt = """
    Tu es la session KARDS « Bordereaux ». Tu reçois des images de bons de livraison Vinted (pages A4). \
    Pour chaque image, tu repères uniquement l'étiquette d'expédition à coller sur le colis et tu réponds par un JSON de cadres, \
    sans texte ni recommandation, puis tu attends le message suivant. Pour l'instant réponds seulement OK.
    """

    static func message(attachmentURLs: [String]) -> String {
        let attachments = attachmentURLs.map { "ATTACHMENT:\"\($0)\"" }.joined(separator: "\n")
        return """
        /queue [KARDS bordereaux v\(version)] \(attachmentURLs.count) page(s) de bons de livraison Vinted, dans l'ordre des pièces jointes. \
        Pour chaque page, donne le cadre de l'étiquette d'expédition seule (codes-barres, adresses, transporteur), sans les consignes de pliage ni le reçu vendeur. \
        x, y, w, h sont des fractions de la page entre 0 et 1, origine en haut à gauche. rotate = angle horaire (0, 90, 180 ou 270) à appliquer au cadre découpé \
        pour que l'étiquette soit lisible en portrait 100×150 mm. Réponds dans le chat UNIQUEMENT ce JSON : \
        {"labels":[{"x":0,"y":0,"w":0,"h":0,"rotate":0}]} avec une entrée par page dans le même ordre (null si aucune étiquette). Puis attends.
        \(attachments)
        """
    }

    /// Reads `{"labels":[…]}` from Devin's answer; an entry is nil when Devin found no label or sent an invalid box.
    static func parse(_ text: String, expected: Int) -> [DevinLabelBox?]? {
        guard let start = text.range(of: "{"), let end = text.range(of: "}", options: .backwards),
              start.lowerBound < end.lowerBound,
              let data = String(text[start.lowerBound...end.lowerBound]).data(using: .utf8),
              let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return nil }
        return boxes(from: object, expected: expected)
    }

    static func boxes(from object: [String: Any], expected: Int) -> [DevinLabelBox?]? {
        guard let entries = object["labels"] as? [Any], entries.count == expected else { return nil }
        return entries.map { entry in
            guard let box = entry as? [String: Any],
                  let x = number(box["x"]), let y = number(box["y"]),
                  let w = number(box["w"]), let h = number(box["h"]) else { return nil }
            return DevinLabelBox(x: x, y: y, w: w, h: h, rotation: Int(number(box["rotate"]) ?? 0))
        }
    }

    /// Answer found in structured_output (if it changed) or in Devin's chat messages after `index`.
    static func boxes(inSession json: [String: Any], baseline: String?, after index: Int, expected: Int) -> [DevinLabelBox?]? {
        if let structured = json["structured_output"] as? [String: Any],
           DevinCardExpertService.structuredSignature(json) != baseline,
           let found = boxes(from: structured, expected: expected) {
            return found
        }
        guard let messages = json["messages"] as? [[String: Any]], messages.count > index else { return nil }
        for message in messages[index...].reversed() where ((message["type"] as? String) ?? "").contains("devin") {
            if let found = parse((message["message"] as? String) ?? "", expected: expected) { return found }
        }
        return nil
    }

    private static func number(_ value: Any?) -> Double? {
        if let number = value as? NSNumber { return number.doubleValue }
        if let string = value as? String { return Double(string.replacingOccurrences(of: ",", with: ".")) }
        return nil
    }
}
