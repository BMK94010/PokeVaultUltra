import Foundation
import CryptoKit

/// SOTA AES-256-GCM Encrypted Vault Backup Service (0 € native CryptoKit)
enum EncryptedBackupService {
    enum BackupError: LocalizedError {
        case emptyPassword
        case invalidCiphertext

        var errorDescription: String? {
            switch self {
            case .emptyPassword: return "Choisis un mot de passe de chiffrement."
            case .invalidCiphertext: return "Fichier chiffré invalide ou mot de passe incorrect."
            }
        }
    }

    /// Derives a 256-bit SymmetricKey using salted SHA-256 key stretching (10,000 rounds, fast on Apple Silicon)
    static func deriveKey(password: String, salt: Data) -> SymmetricKey {
        var material = Data(password.utf8) + salt
        var hash = SHA256.hash(data: material)
        for _ in 0..<10_000 {
            var next = Data(hash)
            next.append(salt)
            hash = SHA256.hash(data: next)
        }
        material = Data(hash)
        return SymmetricKey(data: material)
    }

    /// Encrypts plaintext JSON into `[16-byte salt] + [AES-256-GCM combined nonce|ciphertext|tag]`
    static func encrypt(plaintext: Data, password: String) throws -> Data {
        guard !password.isEmpty else { throw BackupError.emptyPassword }
        var saltBytes = [UInt8](repeating: 0, count: 16)
        for i in saltBytes.indices {
            saltBytes[i] = UInt8.random(in: 0...255)
        }
        let salt = Data(saltBytes)
        let key = deriveKey(password: password, salt: salt)
        let sealed = try AES.GCM.seal(plaintext, using: key)
        guard let combined = sealed.combined else { throw BackupError.invalidCiphertext }
        return salt + combined
    }

    /// Decrypts `[16-byte salt] + [AES-256-GCM combined]` back to plaintext Data
    static func decrypt(blob: Data, password: String) throws -> Data {
        guard !password.isEmpty else { throw BackupError.emptyPassword }
        guard blob.count > 16 + 28 else { throw BackupError.invalidCiphertext }
        let salt = blob.prefix(16)
        let combined = blob.dropFirst(16)
        let key = deriveKey(password: password, salt: Data(salt))
        let box = try AES.GCM.SealedBox(combined: combined)
        return try AES.GCM.open(box, using: key)
    }
}
