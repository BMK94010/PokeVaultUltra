import Foundation
import LocalAuthentication
import Observation

enum AuthMode: String, Codable, Sendable {
    case unauthenticated
    case localOnly
    case pokepokaConnected
}

@Observable
@MainActor
final class AuthManager {
    var mode: AuthMode = .unauthenticated
    var isFaceIDEnabled: Bool {
        didSet { UserDefaults.standard.set(isFaceIDEnabled, forKey: "pv.faceIdEnabled") }
    }
    var isUnlocked: Bool = false
    var connectedEmail: String?
    var lastError: String?

    init() {
        self.isFaceIDEnabled = UserDefaults.standard.bool(forKey: "pv.faceIdEnabled")
        if let savedRaw = UserDefaults.standard.string(forKey: "pv.authMode"),
           let savedMode = AuthMode(rawValue: savedRaw) {
            self.mode = savedMode
        }
        self.isUnlocked = !self.isFaceIDEnabled
    }

    func restoreSession() async {
        connectedEmail = await KeychainManager.shared.readString(for: .pokepokaEmail)
        if mode == .unauthenticated, connectedEmail != nil {
            mode = .pokepokaConnected
        }
    }

    func continueLocally() async {
        let localId = UUID().uuidString
        try? await KeychainManager.shared.save(localId, for: .localUserId)
        mode = .localOnly
        isUnlocked = true
        UserDefaults.standard.set(mode.rawValue, forKey: "pv.authMode")
        Haptics.notification(.success)
    }

    func markPokepokaConnected(email: String, sessionToken: String?) async {
        try? await KeychainManager.shared.save(email, for: .pokepokaEmail)
        if let sessionToken {
            try? await KeychainManager.shared.save(sessionToken, for: .pokepokaSessionCookie)
        }
        connectedEmail = email
        mode = .pokepokaConnected
        isUnlocked = true
        UserDefaults.standard.set(mode.rawValue, forKey: "pv.authMode")
        Haptics.notification(.success)
    }

    func authenticateBiometrics() async -> Bool {
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            isUnlocked = true
            return true
        }
        do {
            let success = try await context.evaluatePolicy(
                .deviceOwnerAuthentication,
                localizedReason: "Déverrouiller PokéVault Ultra"
            )
            isUnlocked = success
            if success { Haptics.notification(.success) }
            return success
        } catch {
            lastError = error.localizedDescription
            Haptics.notification(.error)
            return false
        }
    }

    func lockIfNeeded() {
        if isFaceIDEnabled {
            isUnlocked = false
        }
    }

    func signOut() async {
        await KeychainManager.shared.delete(for: .pokepokaSessionCookie)
        await KeychainManager.shared.delete(for: .pokepokaEmail)
        connectedEmail = nil
        mode = .unauthenticated
        UserDefaults.standard.removeObject(forKey: "pv.authMode")
    }
}
