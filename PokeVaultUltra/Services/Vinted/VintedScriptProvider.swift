import Foundation

enum VintedScriptProvider {
    static func listingTitle(for item: StockItem) -> String {
        var parts: [String] = [item.name]
        if let num = item.cardNumber, !num.isEmpty { parts.append(num) }
        if !item.setName.isEmpty { parts.append(item.setName) }
        parts.append(item.language.shortCode)
        parts.append(item.condition.code)
        return parts.joined(separator: " - ")
    }

    static func listingDescription(for item: StockItem) -> String {
        """
        Carte Pokémon officielle : \(item.name)
        Extension : \(item.setName)\(item.cardNumber.map { " (#\($0))" } ?? "")
        Langue : \(item.language.label)
        État : \(item.condition.label)
        Variante : \(item.variant.label)

        Envoi rapide et ultra protégé (sleeve + toploader + enveloppe bulle).
        Lots possibles sur mon dressing !

        #pokemon #cartepokemon #tcgpokemon #\(item.setName.normalizedForSearch.replacingOccurrences(of: " ", with: ""))
        """
    }

    static func autoFillScript(title: String, description: String, priceEUR: Double) -> String {
        let escapedTitle = escapeJS(title)
        let escapedDesc = escapeJS(description)
        let priceStr = String(format: "%.2f", priceEUR).replacingOccurrences(of: ".", with: ",")
        return """
        (function() {
            function setNativeValue(el, value) {
                if (!el) return false;
                const proto = el.tagName === 'TEXTAREA' ? HTMLTextAreaElement.prototype : HTMLInputElement.prototype;
                const setter = Object.getOwnPropertyDescriptor(proto, 'value')?.set;
                if (setter) setter.call(el, value); else el.value = value;
                el.dispatchEvent(new Event('input', { bubbles: true }));
                el.dispatchEvent(new Event('change', { bubbles: true }));
                return true;
            }
            const titleEl = document.querySelector('input[name="title"], input#title');
            const descEl = document.querySelector('textarea[name="description"], textarea#description');
            const priceEl = document.querySelector('input[name="price"], input#price');
            const ok1 = setNativeValue(titleEl, "\(escapedTitle)");
            const ok2 = setNativeValue(descEl, "\(escapedDesc)");
            const ok3 = setNativeValue(priceEl, "\(priceStr)");
            return (ok1 || ok2 || ok3) ? "OK" : "NOT_FOUND";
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
