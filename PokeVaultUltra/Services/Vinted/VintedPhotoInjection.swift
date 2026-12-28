import Foundation

/// Photo injection into the marketplace « Vendre » form. Never clicks « Publier »: the user keeps the final click.
enum VintedPhotoInjection {
    enum Outcome: Equatable {
        case ready(Int)
        case partial(Int)
        case noInput
        case failed(String)
    }

    /// `filesJSON` is `[{"name": "...", "b64": "..."}]`. Returns `OK_<files in input>`, `NO_INPUT` or `ERR_<message>`.
    static func script(filesJSON: String, input: String = #"document.querySelector('input[type="file"][accept*="image"]')"#) -> String {
        """
        (function() {
            try {
                const items = \(filesJSON);
                const input = \(input);
                if (!input) return 'NO_INPUT';
                const dt = new DataTransfer();
                for (const item of items) {
                    const bin = atob(item.b64);
                    const bytes = new Uint8Array(bin.length);
                    for (let i = 0; i < bin.length; i++) bytes[i] = bin.charCodeAt(i);
                    dt.items.add(new File([bytes], item.name, { type: 'image/jpeg' }));
                }
                input.files = dt.files;
                input.dispatchEvent(new Event('input', { bubbles: true }));
                input.dispatchEvent(new Event('change', { bubbles: true }));
                return 'OK_' + (input.files ? input.files.length : 0);
            } catch (e) {
                return 'ERR_' + e.message;
            }
        })();
        """
    }

    /// « Prêt à publier » only when every photo reached the form input.
    static func outcome(from result: String?, expected: Int) -> Outcome {
        guard let result else { return .failed("pas de réponse de la page") }
        if result == "NO_INPUT" { return .noInput }
        if result.hasPrefix("ERR_") { return .failed(String(result.dropFirst(4))) }
        guard result.hasPrefix("OK_"), let count = Int(result.dropFirst(3)) else { return .failed(result) }
        return count >= expected && expected > 0 ? .ready(count) : .partial(count)
    }
}
