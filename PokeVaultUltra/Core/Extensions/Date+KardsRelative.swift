import Foundation

extension Date {
    /// Relative date in French (Japanese when the app runs in Japanese), whatever the device language.
    var kardsRelative: String {
        let language = Bundle.main.preferredLocalizations.first ?? "fr"
        let locale = Locale(identifier: language.hasPrefix("ja") ? "ja_JP" : "fr_FR")
        return formatted(.relative(presentation: .named).locale(locale))
    }
}
