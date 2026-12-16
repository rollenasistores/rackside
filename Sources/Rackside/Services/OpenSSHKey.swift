import CCitadelBcrypt
import CommonCrypto
import CryptoKit
import Foundation
import RacksideCore

/// Reads ECDSA and RSA private keys in OpenSSH's own format ("-----BEGIN OPENSSH PRIVATE KEY-----").
/// The SSH library parses Ed25519 keys itself. It does not parse ECDSA ones, and keeps the numbers of
/// an RSA key to itself, which are needed to sign with SHA-2.
enum OpenSSHKey {
    case rsa(RSAPrivateNumbers)
    case p256(P256.Signing.PrivateKey)
    case p384(P384.Signing.PrivateKey)
    case p521(P521.Signing.PrivateKey)

    static func parse(_ text: String, passphrase: String?) throws -> OpenSSHKey {
        let base64 = text
            .split(whereSeparator: \.isNewline)
            .filter { !$0.hasPrefix("-----") }
            .joined()
        guard let data = Data(base64Encoded: base64) else { throw PrivateKeyError.malformed }

        var reader = Reader(data: data)
        guard try reader.bytes(15) == Data("openssh-key-v1\0".utf8) else { throw PrivateKeyError.malformed }
        let cipher = String(decoding: try reader.string(), as: UTF8.self)
        let kdf = String(decoding: try reader.string(), as: UTF8.self)
        let kdfOptions = try reader.string()
        guard try reader.uint32() == 1 else { throw PrivateKeyError.malformed }
        _ = try reader.string() // public key
        var body = try reader.string()

        if cipher != "none" {
            guard let passphrase, !passphrase.isEmpty else { throw PrivateKeyError.needsPassphrase }
            guard kdf == "bcrypt" else { throw PrivateKeyError.unsupportedCipher(kdf) }
            var options = Reader(data: kdfOptions)
            let salt = try options.string()
            let rounds = try options.uint32()
            body = try decrypt(body, cipher: cipher, passphrase: passphrase, salt: salt, rounds: rounds)
        }

        var secret = Reader(data: body)
        // Two copies of a random number: they only match when the key was decrypted correctly.
        guard try secret.uint32() == secret.uint32() else { throw PrivateKeyError.wrongPassphrase }
        let type = String(decoding: try secret.string(), as: UTF8.self)
        if type == "ssh-rsa" {
            let n = try secret.string(), e = try secret.string(), d = try secret.string()
            let coefficient = try secret.string()
            return .rsa(RSAPrivateNumbers(
                modulus: n, publicExponent: e, privateExponent: d,
                prime1: try secret.string(), prime2: try secret.string(), coefficient: coefficient
            ))
        }
        guard type.hasPrefix("ecdsa-sha2-") else { throw PrivateKeyError.unsupportedType(type) }
        let curve = String(decoding: try secret.string(), as: UTF8.self)
        _ = try secret.string() // public point
        let scalar = try secret.string()

        /// The private scalar is stored as a signed big integer: drop its sign byte, restore the fixed width.
        func fixedWidth(_ size: Int) throws -> Data {
            let trimmed = scalar.drop { $0 == 0 }
            guard trimmed.count <= size else { throw PrivateKeyError.malformed }
            return Data(repeating: 0, count: size - trimmed.count) + trimmed
        }
        switch curve {
        case "nistp256": return .p256(try P256.Signing.PrivateKey(rawRepresentation: try fixedWidth(32)))
        case "nistp384": return .p384(try P384.Signing.PrivateKey(rawRepresentation: try fixedWidth(48)))
        case "nistp521": return .p521(try P521.Signing.PrivateKey(rawRepresentation: try fixedWidth(66)))
        default: throw PrivateKeyError.unsupportedType(type)
        }
    }

    // MARK: Decryption

    private static let installSHA512: Void = {
        // bcrypt_pbkdf is built on SHA-512, which the C code takes as a function pointer.
        citadel_set_crypto_hash_sha512 { output, input, length in
            guard let output, let input else { return }
            let digest = SHA512.hash(data: UnsafeBufferPointer(start: input, count: Int(length)))
            digest.withUnsafeBytes { bytes in
                output.update(from: bytes.bindMemory(to: UInt8.self).baseAddress!, count: bytes.count)
            }
        }
    }()

    private static func decrypt(_ data: Data, cipher: String, passphrase: String, salt: Data, rounds: UInt32) throws -> Data {
        let mode: CCMode
        let keySize: Int
        switch cipher {
        case "aes256-ctr": (mode, keySize) = (CCMode(kCCModeCTR), 32)
        case "aes128-ctr": (mode, keySize) = (CCMode(kCCModeCTR), 16)
        case "aes256-cbc": (mode, keySize) = (CCMode(kCCModeCBC), 32)
        default: throw PrivateKeyError.unsupportedCipher(cipher)
        }
        _ = installSHA512

        let password = Array(passphrase.utf8)
        var derived = [UInt8](repeating: 0, count: keySize + 16)
        let status = salt.withUnsafeBytes { saltBytes in
            citadel_bcrypt_pbkdf(
                password, password.count,
                saltBytes.bindMemory(to: UInt8.self).baseAddress, salt.count,
                &derived, derived.count, rounds
            )
        }
        guard status == 0 else { throw PrivateKeyError.malformed }

        var cryptor: CCCryptorRef?
        guard CCCryptorCreateWithMode(
            CCOperation(kCCDecrypt), mode, CCAlgorithm(kCCAlgorithmAES), CCPadding(ccNoPadding),
            Array(derived[keySize...]), Array(derived[..<keySize]), keySize, nil, 0, 0, CCModeOptions(kCCModeOptionCTR_BE), &cryptor
        ) == kCCSuccess, let cryptor else { throw PrivateKeyError.malformed }
        defer { CCCryptorRelease(cryptor) }

        var output = [UInt8](repeating: 0, count: data.count + 16)
        var moved = 0
        let result = data.withUnsafeBytes { input in
            CCCryptorUpdate(cryptor, input.baseAddress, data.count, &output, output.count, &moved)
        }
        guard result == kCCSuccess else { throw PrivateKeyError.malformed }
        return Data(output[..<moved])
    }

    // MARK: Wire format

    /// Reads SSH's length-prefixed fields.
    private struct Reader {
        let data: Data
        var offset = 0

        init(data: Data) {
            // Re-base so offsets start at zero whatever slice was passed in.
            self.data = Data(data)
        }

        mutating func bytes(_ count: Int) throws -> Data {
            guard count >= 0, offset + count <= data.count else { throw PrivateKeyError.malformed }
            defer { offset += count }
            return data.subdata(in: offset..<(offset + count))
        }

        mutating func uint32() throws -> UInt32 {
            try bytes(4).reduce(UInt32(0)) { $0 << 8 | UInt32($1) }
        }

        mutating func string() throws -> Data {
            try bytes(Int(try uint32()))
        }
    }
}
