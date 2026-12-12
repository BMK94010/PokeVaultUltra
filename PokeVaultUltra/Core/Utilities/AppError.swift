import Foundation

enum AppError: LocalizedError, Sendable, Equatable {
    case networkUnavailable
    case invalidURL(String)
    case httpError(statusCode: Int, message: String)
    case decodingFailed(String)
    case keychainError(OSStatus)
    case cameraPermissionDenied
    case cameraSetupFailed(String)
    case ocrFailed(String)
    case exportFailed(String)
    case importFailed(String)
    case authenticationFailed(String)
    case notFound(String)
    case validationFailed(String)

    var errorDescription: String? {
        switch self {
        case .networkUnavailable:
            return "Connexion réseau indisponible. Mode hors-ligne actif."
        case .invalidURL(let url):
            return "URL invalide : \(url)"
        case .httpError(let code, let message):
            return "Erreur serveur (\(code)) : \(message)"
        case .decodingFailed(let detail):
            return "Impossible de lire la réponse du serveur : \(detail)"
        case .keychainError(let status):
            return "Erreur de sécurité Keychain (code \(status))."
        case .cameraPermissionDenied:
            return "Accès caméra refusé. Activez-le dans Réglages > PokéVault Ultra."
        case .cameraSetupFailed(let detail):
            return "Impossible d'initialiser la caméra : \(detail)"
        case .ocrFailed(let detail):
            return "Reconnaissance texte échouée : \(detail)"
        case .exportFailed(let detail):
            return "Échec de l'export : \(detail)"
        case .importFailed(let detail):
            return "Échec de l'import : \(detail)"
        case .authenticationFailed(let detail):
            return "Authentification échouée : \(detail)"
        case .notFound(let detail):
            return "Élément introuvable : \(detail)"
        case .validationFailed(let detail):
            return detail
        }
    }
}

enum LoadState<T> {
    case idle
    case loading
    case loaded(T)
    case error(String)

    var isLoading: Bool {
        if case .loading = self { return true }
        return false
    }

    var value: T? {
        if case .loaded(let val) = self { return val }
        return nil
    }

    var errorMessage: String? {
        if case .error(let msg) = self { return msg }
        return nil
    }
}
