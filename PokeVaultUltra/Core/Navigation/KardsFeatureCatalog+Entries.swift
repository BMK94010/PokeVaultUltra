import Foundation

/// Actions run straight from the search, without opening a tool first.
enum KardsQuickAction: String, CaseIterable, Identifiable {
    case scanCard = "action_scan"
    case importVintedPDF = "action_import_pdf"
    case printQueue = "action_print_queue"
    case openSales = "action_sales"
    case togglePrivacy = "action_privacy"
    case backupNow = "action_backup"
    case changeTheme = "action_theme"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .scanCard: return "Scanner une carte"
        case .importVintedPDF: return "Importer des PDF Vinted"
        case .printQueue: return "Imprimer les étiquettes en attente"
        case .openSales: return "Ouvrir Ventes et colis"
        case .togglePrivacy: return "Masquer ou afficher les montants"
        case .backupNow: return "Lancer une sauvegarde"
        case .changeTheme: return "Changer de thème"
        }
    }

    var subtitle: String {
        switch self {
        case .scanCard: return "Ouvre la caméra"
        case .importVintedPDF: return "Découpe en 100×150 et met en file"
        case .printQueue: return "File d'impression de l'imprimante Bluetooth"
        case .openSales: return "Recettes, colis, clients"
        case .togglePrivacy: return "Mode discrétion"
        case .backupNow: return "Réglages, section Sauvegardes"
        case .changeTheme: return "Réglages, section Apparence"
        }
    }

    var icon: String {
        switch self {
        case .scanCard: return "camera.viewfinder"
        case .importVintedPDF: return "doc.badge.plus"
        case .printQueue: return "printer.fill"
        case .openSales: return "shippingbox.fill"
        case .togglePrivacy: return "eye.slash"
        case .backupNow: return "externaldrive.badge.icloud"
        case .changeTheme: return "paintpalette.fill"
        }
    }

    var keywords: [String] {
        switch self {
        case .scanCard: return ["scan", "caméra", "ajouter", "nouvelle carte"]
        case .importVintedPDF: return ["bordereau", "pdf", "vinted", "importer"]
        case .printQueue: return ["imprimer", "étiquettes", "file", "impression"]
        case .openSales: return ["ventes", "colis", "recettes", "ca"]
        case .togglePrivacy: return ["discrétion", "cacher", "confidentialité", "flou"]
        case .backupNow: return ["sauvegarde", "backup", "sauvegarder", "export"]
        case .changeTheme: return ["thème", "couleurs", "apparence", "aurore", "givre", "onyx"]
        }
    }
}

/// Sections of the settings screen, searchable and opened at the right place.
enum KardsSettingsSection: String, CaseIterable, Identifiable {
    case devin = "Devin"
    case security = "Sécurité"
    case appearance = "Apparence"
    case fiscal = "Fiscalité"
    case comfort = "Confort"
    case catalog = "Base cartes, scellés et cotes"
    case backups = "Sauvegardes"
    case calendar = "Agenda iPhone"
    case feedback = "Retours"
    case storage = "Stockage"

    var id: String { "settings_" + rawValue.normalizedForSearch.replacingOccurrences(of: " ", with: "_") }
    var title: String { rawValue }

    var subtitle: String {
        switch self {
        case .devin: return "Connexion à Devin"
        case .security: return "Face ID et verrouillage"
        case .appearance: return "Thème, surfaces, taille du texte"
        case .fiscal: return "Régime, seuils et TVA"
        case .comfort: return "Sons, vibrations, mode gaucher"
        case .catalog: return "Mise à jour des cartes FR et JP"
        case .backups: return "Sauvegarder et restaurer tes données"
        case .calendar: return "Rappels dans ton agenda"
        case .feedback: return "Signaler un problème"
        case .storage: return "Place utilisée par les photos"
        }
    }

    var icon: String {
        switch self {
        case .devin: return "bolt.horizontal.circle.fill"
        case .security: return "lock.fill"
        case .appearance: return "paintpalette.fill"
        case .fiscal: return "building.columns.fill"
        case .comfort: return "hand.tap.fill"
        case .catalog: return "cylinder.split.1x2.fill"
        case .backups: return "externaldrive.fill"
        case .calendar: return "calendar"
        case .feedback: return "envelope.fill"
        case .storage: return "internaldrive.fill"
        }
    }

    var keywords: [String] {
        switch self {
        case .devin: return ["devin", "clé", "connexion", "ia"]
        case .security: return ["face id", "code", "verrou", "mot de passe"]
        case .appearance: return ["thème", "couleurs", "aurore", "givre", "onyx", "sombre", "clair"]
        case .fiscal: return ["impôts", "tva", "micro", "seuil", "urssaf"]
        case .comfort: return ["sons", "vibrations", "haptique", "gaucher"]
        case .catalog: return ["base", "catalogue", "cotes", "japonais", "mise à jour"]
        case .backups: return ["sauvegarde", "backup", "restaurer", "export", "icloud"]
        case .calendar: return ["agenda", "calendrier", "rappel", "événement"]
        case .feedback: return ["retour", "bug", "problème", "contact"]
        case .storage: return ["stockage", "place", "photos", "cache", "mémoire"]
        }
    }
}
