import CryptoKit
import Foundation

enum FanTrust {
    // A separate, domain-specific message signed by the release key. Never
    // take the public key, the requirement syntax or a path from the caller.
    #if FAN_TRUST_TEST
    static let testKey = Curve25519.Signing.PrivateKey()
    static let publicKey = testKey.publicKey.rawRepresentation.base64EncodedString()
    #else
    static let publicKey = "g6iB8EtpuPKRrKDQO+1pLyu6beH1kyxjx6XVjegqBJ4="
    #endif
    static let policy = "fan-v1"

    static func validHash(_ hash: String) -> Bool {
        hash.utf8.count == 40 && hash.utf8.allSatisfy { (48...57).contains($0) || (97...102).contains($0) }
    }

    static func message(_ client: String) -> Data {
        Data("local.clareira.mac.fan/v1/arm64/\(client)".utf8)
    }

    static func verify(_ signature: Data, client: String) -> Bool {
        guard validHash(client), signature.count == 64,
              let raw = Data(base64Encoded: publicKey),
              let key = try? Curve25519.Signing.PublicKey(rawRepresentation: raw) else { return false }
        return key.isValidSignature(signature, for: message(client))
    }

    static func requirement(client: String, initial: String, signature: Data) -> String? {
        guard validHash(initial), validHash(client),
              client == initial || verify(signature, client: client) else { return nil }
        return "cdhash H\"\(client)\""
    }
}
