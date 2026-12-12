import Foundation

enum VintedTemplateStyle: String, CaseIterable, Identifiable {
    case proCollector = "Pro Collector"
    case concise = "Concis"

    var id: String { rawValue }
}

enum VintedScriptProvider {
    static func psychologicalPrice(from basePrice: Double, addNegotiationBuffer: Bool = false) -> Double {
        guard basePrice > 0 else { return 0 }
        let raw = addNegotiationBuffer ? basePrice * 1.10 : basePrice
        if raw < 3.0 { return max(1.0, (raw * 2).rounded() / 2) }
        let floored = floor(raw)
        return max(1.0, floored + 0.90)
    }

    static func listingTitle(for item: StockItem) -> String {
        var parts: [String] = ["Carte Pokémon", item.name]
        if let num = item.cardNumber, !num.isEmpty { parts.append(num) }
        if !item.setName.isEmpty { parts.append(item.setName) }
        parts.append(item.language.shortCode)
        parts.append(item.condition.code)
        let joined = parts.joined(separator: " - ")
        return String(joined.prefix(100))
    }

    static func listingDescription(for item: StockItem, style: VintedTemplateStyle = .proCollector) -> String {
        let setTag = item.setName.normalizedForSearch.replacingOccurrences(of: " ", with: "")
        switch style {
        case .concise:
            return """
            \(item.name)\(item.cardNumber.map { " #\($0)" } ?? "") — \(item.setName) (\(item.language.shortCode))
            État : \(item.condition.label) · \(item.variant.label)
            Envoi rapide et soigné sous sleeve + toploader.
            #pokemon #cartepokemon #\(setTag)
            """
        case .proCollector:
            return """
            Carte Pokémon officielle : \(item.name)
            • Extension : \(item.setName)\(item.cardNumber.map { " (#\($0))" } ?? "")
            • Langue : \(item.language.label)
            • État : \(item.condition.label) (\(item.condition.code))
            • Variante : \(item.variant.label)

            Protection & expédition :
            • Envoyée sous sleeve + toploader + carton rigide + enveloppe bulle
            • Expédition rapide sous 24/48h
            • Réductions actives sur les lots dans mon dressing !

            #pokemon #cartepokemon #tcgpokemon #pokemonfr #\(setTag)
            """
        }
    }

    static func autoFillScript(title: String, description: String, priceEUR: Double) -> String {
        let escapedTitle = escapeJS(title)
        let escapedDesc = escapeJS(description)
        let priceStr = String(format: "%.2f", priceEUR).replacingOccurrences(of: ".", with: ",")
        return """
        (function() {
            function setNativeValue(el, value) {
                if (!el) return false;
                el.focus();
                const proto = el.tagName === 'TEXTAREA' ? HTMLTextAreaElement.prototype : HTMLInputElement.prototype;
                const setter = Object.getOwnPropertyDescriptor(proto, 'value')?.set;
                if (setter) setter.call(el, value); else el.value = value;
                el.dispatchEvent(new Event('input', { bubbles: true }));
                el.dispatchEvent(new Event('change', { bubbles: true }));
                el.blur();
                return true;
            }
            const titleEl = document.querySelector('input[name="title"], input#title, input[data-testid*="title"]');
            const descEl = document.querySelector('textarea[name="description"], textarea#description, textarea[data-testid*="description"]');
            const priceEl = document.querySelector('input[name="price"], input#price, input[data-testid*="price"]');
            const ok1 = setNativeValue(titleEl, "\(escapedTitle)");
            const ok2 = setNativeValue(descEl, "\(escapedDesc)");
            const ok3 = setNativeValue(priceEl, "\(priceStr)");
            const count = (ok1 ? 1 : 0) + (ok2 ? 1 : 0) + (ok3 ? 1 : 0);
            return count > 0 ? ("OK:" + count) : "NOT_FOUND";
        })();
        """
    }

    static let importVisibleSalesScript: String = """
    (function() {
        const items = [];
        document.querySelectorAll('a[href*="/transaction/"], [data-testid*="order"]').forEach(el => {
            const text = (el.innerText || '').trim();
            const priceMatch = text.match(/(\\d+[.,]\\d{2})\\s*€/);
            if (text.length > 3 && priceMatch) {
                items.push({
                    title: text.split('\\n')[0].slice(0, 80),
                    price: parseFloat(priceMatch[1].replace(',', '.'))
                });
            }
        });
        return JSON.stringify(items);
    })();
    """

    private static func escapeJS(_ s: String) -> String {
        s.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
            .replacingOccurrences(of: "\n", with: "\\n")
            .replacingOccurrences(of: "\r", with: "")
    }
}
