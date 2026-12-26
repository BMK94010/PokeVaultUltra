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

/// Action Button shortcut tailored for iPhone 18 Pro rapid burst scanning.
struct OpenBurstScannerIntent: AppIntent {
    static var title: LocalizedStringResource = "Scanner Rafale (Bouton Action)"
    static var description = IntentDescription("Lance KARDS directement sur le scanner rapide 18 Pro.")
    static var openAppWhenRun: Bool = true

    func perform() async throws -> some IntentResult {
        .result()
    }
}

struct OpenThermalCropperIntent: AppIntent {
    static var title: LocalizedStringResource = "Découper un bordereau thermique"
    static var description = IntentDescription("Ouvre KARDS pour découper et imprimer un bordereau Vinted 100×150 mm.")
    static var openAppWhenRun: Bool = true

    func perform() async throws -> some IntentResult {
        .result()
    }
}

struct PrintLabelQueueIntent: AppIntent {
    static var title: LocalizedStringResource = "Imprimer les étiquettes en attente"
    static var description = IntentDescription("Connecte l'imprimante Bluetooth et imprime la file d'étiquettes KARDS 100×150 mm.")
    static var openAppWhenRun: Bool = false

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let count = await KardsPrintQueue.shared.printPendingWhenReady()
        if count == 0 {
            return .result(dialog: "Rien imprimé : aucune étiquette en attente ou imprimante introuvable.")
        }
        return .result(dialog: "\(count) étiquette\(count > 1 ? "s" : "") envoyée\(count > 1 ? "s" : "") à l'imprimante.")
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

struct OpenVintedSuiteIntent: AppIntent {
    static var title: LocalizedStringResource = "Ouvrir KARDS Vinted & Cardmarket"
    static var description = IntentDescription("Ouvre directement l'onglet Vinted et Cardmarket dans KARDS.")
    static var openAppWhenRun: Bool = true

    func perform() async throws -> some IntentResult {
        .result()
    }
}

struct CheckVintedFloorIntent: AppIntent {
    static var title: LocalizedStringResource = "Calculer mon prix plancher Vinted"
    static var description = IntentDescription("Calcule le prix minimum acceptable sans vendre à perte.")

    @Parameter(title: "Prix d'achat (€)")
    var purchasePriceEUR: Double

    @Parameter(title: "Prix affiché (€)")
    var listPriceEUR: Double

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let v = VintedOfferAdvisor.evaluate(
            offerEUR: listPriceEUR,
            listPriceEUR: listPriceEUR,
            purchaseEUR: purchasePriceEUR,
            urssafRatePercent: 12.3,
            isPersonal: false
        )
        return .result(dialog: "Prix plancher conseillé : \(v.floorEUR.formattedEUR()).")
    }
}

struct PokeVaultShortcutsProvider: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: OpenBurstScannerIntent(),
            phrases: [
                "Scanner en rafale avec \(.applicationName)",
                "Scanner une carte avec \(.applicationName)"
            ],
            shortTitle: "Scanner Rafale 18 Pro",
            systemImageName: "camera.viewfinder"
        )
        AppShortcut(
            intent: OpenVintedSuiteIntent(),
            phrases: [
                "Ouvrir Vinted dans \(.applicationName)",
                "Gérer mon Vinted avec \(.applicationName)"
            ],
            shortTitle: "KARDS Vinted",
            systemImageName: "tag.fill"
        )
        AppShortcut(
            intent: OpenThermalCropperIntent(),
            phrases: ["Imprimer un bordereau thermique avec \(.applicationName)"],
            shortTitle: "Bordereau 100×150",
            systemImageName: "printer.fill"
        )
        AppShortcut(
            intent: PrintLabelQueueIntent(),
            phrases: ["Imprimer mes étiquettes avec \(.applicationName)"],
            shortTitle: "Imprimer la file",
            systemImageName: "printer.dotmatrix"
        )
    }
}
