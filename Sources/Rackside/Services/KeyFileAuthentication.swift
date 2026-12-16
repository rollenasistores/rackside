import Citadel
import CryptoKit
import Foundation
import NIOCore
import NIOSSH
import RacksideCore
import Security

/// Logging in with a private key read from a file, in OpenSSH's or PuTTY's format.
enum KeyFileAuthentication {
    /// The ways to log in with the key, best first. Only RSA has more than one.
    static func methods(_ file: Data, username: String, passphrase: String?) throws -> [SSHAuthenticationMethod] {
        if PuTTYKey.isPuTTYKey(file) {
            switch try PuTTYKey(file, passphrase: passphrase).material {
            case .rsa(let numbers):
                return try rsa(numbers, username: username)
            case .ed25519(let seed):
                return [.ed25519(username: username, privateKey: try .init(rawRepresentation: seed))]
            case .ecdsa("nistp256", let scalar):
                return [.p256(username: username, privateKey: try .init(rawRepresentation: scalar))]
            case .ecdsa("nistp384", let scalar):
                return [.p384(username: username, privateKey: try .init(rawRepresentation: scalar))]
            case .ecdsa(_, let scalar):
                return [.p521(username: username, privateKey: try .init(rawRepresentation: scalar))]
            }
        }

        guard let text = String(data: file, encoding: .utf8) else { throw PrivateKeyError.malformed }
        guard let type = try? SSHKeyDetection.detectPrivateKeyType(from: text) else {
            if text.contains("PRIVATE KEY-----") {
                throw PrivateKeyError.unsupportedType("an older PEM file, which ssh-keygen -p -f can convert")
            }
            throw PrivateKeyError.malformed
        }
        if type == .ed25519 {
            let secret = (passphrase?.isEmpty == false) ? Data(passphrase!.utf8) : nil
            do {
                return [.ed25519(username: username, privateKey: try .init(sshEd25519: text, decryptionKey: secret))]
            } catch {
                throw secret == nil ? PrivateKeyError.needsPassphrase : PrivateKeyError.wrongPassphrase
            }
        }
        switch try OpenSSHKey.parse(text, passphrase: passphrase) {
        case .rsa(let numbers): return try rsa(numbers, username: username)
        case .p256(let key): return [.p256(username: username, privateKey: key)]
        case .p384(let key): return [.p384(username: username, privateKey: key)]
        case .p521(let key): return [.p521(username: username, privateKey: key)]
        }
    }

    private static func rsa(_ numbers: RSAPrivateNumbers, username: String) throws -> [SSHAuthenticationMethod] {
        let attributes = [kSecAttrKeyType: kSecAttrKeyTypeRSA, kSecAttrKeyClass: kSecAttrKeyClassPrivate] as CFDictionary
        guard let key = SecKeyCreateWithData(try numbers.pkcs1() as CFData, attributes, nil) else {
            throw PrivateKeyError.malformed
        }
        let modern = FileRSAKey<AgentRSA>(key: key, publicBody: numbers.publicBody, hash: .rsaSignatureMessagePKCS1v15SHA512)
        let legacy = FileRSAKey<AgentLegacyRSA>(key: key, publicBody: numbers.publicBody, hash: .rsaSignatureMessagePKCS1v15SHA1)
        return [NIOSSHPrivateKey(custom: modern), NIOSSHPrivateKey(custom: legacy)].map {
            .custom(AgentKeyOffer(username: username, key: $0))
        }
    }
}

/// An RSA key that signs under the name `Algorithm` gives it. The SSH library's own only knows SHA-1.
private struct FileRSAKey<Algorithm: AgentAlgorithm>: NIOSSHPrivateKeyProtocol {
    static var keyPrefix: String { Algorithm.name }
    let key: SecKey
    let publicBody: Data
    let hash: SecKeyAlgorithm

    var publicKey: NIOSSHPublicKeyProtocol { AgentPublicKey<Algorithm>(rawRepresentation: publicBody) }

    func signature<D: DataProtocol>(for data: D) throws -> NIOSSHSignatureProtocol {
        var error: Unmanaged<CFError>?
        guard let signature = SecKeyCreateSignature(key, hash, Data(data) as CFData, &error) else {
            throw error?.takeRetainedValue() ?? PrivateKeyError.malformed as Error
        }
        return AgentSignature<Algorithm>(rawRepresentation: SSHAgentWire.string(signature as Data))
    }
}
