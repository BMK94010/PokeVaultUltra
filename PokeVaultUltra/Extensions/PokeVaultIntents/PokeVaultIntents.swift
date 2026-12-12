import Foundation
import AppIntents

struct OpenScannerIntent: AppIntent {
    static var title: LocalizedStringResource = "Ouvrir le Scanner PokéVault"
    static var description = IntentDescription("Lance directement le scanner de cartes Pokémon.")
    static var openAppWhenRun: Bool = true

    func perform() async throws -> some IntentResult {
        .result()
    }
}

struct ImportSaleFromEmailIntent: AppIntent {
    static var title: LocalizedStringResource = "Importer une vente depuis un e-mail"
    static var description = IntentDescription("Analyse un e-mail Vinted ou Cardmarket et retourne le résumé de la vente.")

    @Parameter(title: "Texte de l'e-mail")
    var emailText: String

    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let parsed = EmailSaleParserService.parse(emailText: emailText) else {
            return .result(dialog: "Aucune vente détectée dans cet e-mail.")
        }
        return .result(dialog: "Vente détectée : \(parsed.itemName) pour \(parsed.amountEUR.formattedEUR()) sur \(parsed.channel.label).")
    }
}

struct PokeVaultShortcutsProvider: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: OpenScannerIntent(),
            phrases: ["Scanner une carte avec \(.applicationName)"],
            shortTitle: "Scanner PokéVault",
            systemImageName: "camera.viewfinder"
        )
    }
}
