import CommonCrypto
import CryptoKit
import Foundation

public enum PrivateKeyError: Error, Equatable {
    case malformed
    case needsPassphrase
    case wrongPassphrase
    case unsupportedCipher(String)
    case unsupportedType(String)
}

/// The numbers that make up an RSA private key, as big-endian integers.
public struct RSAPrivateNumbers: Equatable, Sendable {
    public let modulus, publicExponent, privateExponent, prime1, prime2, coefficient: Data

    public init(modulus: Data, publicExponent: Data, privateExponent: Data, prime1: Data, prime2: Data, coefficient: Data) {
        func trim(_ data: Data) -> Data { Data(data.drop { $0 == 0 }) }
        self.modulus = trim(modulus)
        self.publicExponent = trim(publicExponent)
        self.privateExponent = trim(privateExponent)
        self.prime1 = trim(prime1)
        self.prime2 = trim(prime2)
        self.coefficient = trim(coefficient)
    }

    /// What follows the algorithm name in the SSH form of the public key.
    public var publicBody: Data {
        SSHAgentWire.string(Self.signed(publicExponent)) + SSHAgentWire.string(Self.signed(modulus))
    }

    /// The key as PKCS#1, which is what macOS's Security framework reads.
    public func pkcs1() throws -> Data {
        // Both are odd, so taking one away only clears the last bit.
        guard let last1 = prime1.last, let last2 = prime2.last, last1 & 1 == 1, last2 & 1 == 1,
              prime1.count > 1, prime2.count > 1
        else { throw PrivateKeyError.malformed }
        let exponent1 = Self.remainder(privateExponent, by: prime1.dropLast() + [last1 - 1])
        let exponent2 = Self.remainder(privateExponent, by: prime2.dropLast() + [last2 - 1])
        let numbers = [
            Data(), modulus, publicExponent, privateExponent, prime1, prime2, exponent1, exponent2, coefficient,
        ]
        return Self.der(0x30, numbers.reduce(Data()) { $0 + Self.der(0x02, $1.isEmpty ? Data([0]) : Self.signed($1)) })
    }

    /// Adds the zero byte that keeps a number with its top bit set from reading as negative.
    private static func signed(_ number: Data) -> Data {
        (number.first ?? 0) & 0x80 == 0 ? number : Data([0]) + number
    }

    private static func der(_ tag: UInt8, _ content: Data) -> Data {
        if content.count < 128 { return Data([tag, UInt8(content.count)]) + content }
        let length = withUnsafeBytes(of: UInt32(content.count).bigEndian) { Data($0.drop { $0 == 0 }) }
        return Data([tag, 0x80 | UInt8(length.count)]) + length + content
    }

    /// Long division, one bit at a time.
    static func remainder(_ value: Data, by divisor: Data) -> Data {
        let divisor = [0] + [UInt8](divisor)
        var rest = [UInt8](repeating: 0, count: divisor.count)
        for byte in value {
            for bit in (0..<8).reversed() {
                var carry = byte >> UInt8(bit) & 1
                for i in rest.indices.reversed() {
                    let next = rest[i] >> 7
                    rest[i] = rest[i] << 1 | carry
                    carry = next
                }
                guard !rest.lexicographicallyPrecedes(divisor) else { continue }
                var borrow = 0
                for i in rest.indices.reversed() {
                    let difference = Int(rest[i]) - Int(divisor[i]) - borrow
                    borrow = difference < 0 ? 1 : 0
                    rest[i] = UInt8(truncatingIfNeeded: difference)
                }
            }
        }
        return Data(rest.drop { $0 == 0 })
    }
}

/// A private key saved by PuTTY or PuTTYgen (`.ppk`), versions 2 and 3.
public struct PuTTYKey: Sendable {
    public enum Material: Equatable, Sendable {
        case rsa(RSAPrivateNumbers)
        /// The 32-byte seed.
        case ed25519(Data)
        /// The private number, with the width the curve needs.
        case ecdsa(curve: String, scalar: Data)
    }

    public let comment: String
    public let material: Material

    public static func isPuTTYKey(_ file: Data) -> Bool {
        file.starts(with: Data("PuTTY-User-Key-File-".utf8))
    }

    public init(_ file: Data, passphrase: String?) throws {
        // A comment can be in any encoding and is covered by the checksum, so its bytes must survive.
        // Splitting on both characters copes with Windows line endings.
        let lines = file.split(omittingEmptySubsequences: true) { $0 == 0x0a || $0 == 0x0d }
        var fields: [String: Data] = [:]
        var index = 0
        while index < lines.count {
            let line = lines[index]
            index += 1
            guard let colon = line.firstIndex(of: 0x3a) else { throw PrivateKeyError.malformed }
            let name = String(decoding: line[..<colon], as: UTF8.self)
            var value = Data(line[line.index(after: colon)...])
            if value.first == 0x20 { value = Data(value.dropFirst()) }
            if name.hasSuffix("-Lines") {
                guard let count = Int(String(decoding: value, as: UTF8.self)), count >= 0, count <= lines.count - index,
                      let decoded = Data(base64Encoded: Data(lines[index..<index + count].joined()))
                else { throw PrivateKeyError.malformed }
                value = decoded
                index += count
            }
            fields[name] = value
        }
        func text(_ name: String) throws -> String {
            guard let value = fields[name] else { throw PrivateKeyError.malformed }
            return String(decoding: value, as: UTF8.self)
        }

        let version: Int
        let algorithm: String
        if fields["PuTTY-User-Key-File-3"] != nil {
            version = 3
            algorithm = try text("PuTTY-User-Key-File-3")
        } else if fields["PuTTY-User-Key-File-2"] != nil {
            version = 2
            algorithm = try text("PuTTY-User-Key-File-2")
        } else {
            throw PrivateKeyError.unsupportedType("this version of PuTTY's format")
        }
        let cipher = try text("Encryption")
        guard let commentBytes = fields["Comment"], let publicBlob = fields["Public-Lines"],
              var secret = fields["Private-Lines"],
              let expected = Self.hex(try text("Private-MAC"))
        else { throw PrivateKeyError.malformed }

        let encrypted = cipher != "none"
        guard !encrypted || cipher == "aes256-cbc" else { throw PrivateKeyError.unsupportedCipher(cipher) }
        let password = encrypted ? Data((passphrase ?? "").utf8) : Data()
        if encrypted && password.isEmpty { throw PrivateKeyError.needsPassphrase }

        var macKey = Data()
        var aes: (key: Data, iv: Data)?
        if version == 2 {
            macKey = Data(Insecure.SHA1.hash(data: Data("putty-private-key-file-mac-key".utf8) + password))
            let key = [UInt8(0), 1].reduce(Data()) {
                $0 + Data(Insecure.SHA1.hash(data: Data([0, 0, 0, $1]) + password))
            }
            aes = (key.prefix(32), Data(count: 16))
        } else if encrypted {
            let variants: [String: Argon2.Variant] = ["Argon2d": .d, "Argon2i": .i, "Argon2id": .id]
            let derivation = try text("Key-Derivation")
            guard let variant = variants[derivation] else { throw PrivateKeyError.unsupportedCipher(derivation) }
            // The limits keep a damaged or hostile file from tying up the Mac.
            guard let memory = Int(try text("Argon2-Memory")), let passes = Int(try text("Argon2-Passes")),
                  let lanes = Int(try text("Argon2-Parallelism")), let salt = Self.hex(try text("Argon2-Salt")),
                  (1...64).contains(lanes), (8 * lanes...1 << 20).contains(memory),
                  (1...1 << 20).contains(passes), memory * passes <= 1 << 26
            else { throw PrivateKeyError.malformed }
            let derived = Argon2.hash(
                variant, password: password, salt: salt,
                memory: memory, passes: passes, parallelism: lanes, length: 80
            )
            aes = (derived.prefix(32), Data(derived[32..<48]))
            macKey = Data(derived[48...])
        }
        if encrypted, let aes { secret = try Self.decrypt(secret, key: aes.key, iv: aes.iv) }

        let covered = [Data(algorithm.utf8), Data(cipher.utf8), commentBytes, publicBlob, secret]
            .reduce(Data()) { $0 + SSHAgentWire.string($1) }
        let key = SymmetricKey(data: macKey)
        let matches = version == 2
            ? HMAC<Insecure.SHA1>.isValidAuthenticationCode(expected, authenticating: covered, using: key)
            : HMAC<SHA256>.isValidAuthenticationCode(expected, authenticating: covered, using: key)
        guard matches else { throw encrypted ? PrivateKeyError.wrongPassphrase : PrivateKeyError.malformed }

        comment = String(decoding: commentBytes, as: UTF8.self)
        do {
            material = try Self.material(algorithm, publicBlob: publicBlob, secret: secret)
        } catch is SSHAgentError {
            throw PrivateKeyError.malformed
        }
    }

    private static func material(_ algorithm: String, publicBlob: Data, secret: Data) throws -> Material {
        var open = SSHAgentWire.Reader(publicBlob)
        var hidden = SSHAgentWire.Reader(secret)
        guard try open.string() == Data(algorithm.utf8) else { throw PrivateKeyError.malformed }
        switch algorithm {
        case "ssh-rsa":
            let exponent = try open.string(), modulus = try open.string()
            let d = try hidden.string(), p = try hidden.string(), q = try hidden.string()
            return .rsa(RSAPrivateNumbers(
                modulus: modulus, publicExponent: exponent, privateExponent: d,
                prime1: p, prime2: q, coefficient: try hidden.string()
            ))
        case "ssh-ed25519":
            // Some versions leave out zero bytes at the end of this little-endian number, or add one.
            let number = try hidden.string()
            let seed = Data(number.prefix(32)) + Data(count: max(0, 32 - number.count))
            guard number.dropFirst(32).allSatisfy({ $0 == 0 }),
                  let key = try? Curve25519.Signing.PrivateKey(rawRepresentation: seed),
                  key.publicKey.rawRepresentation == (try open.string())
            else { throw PrivateKeyError.malformed }
            return .ed25519(seed)
        case "ecdsa-sha2-nistp256", "ecdsa-sha2-nistp384", "ecdsa-sha2-nistp521":
            let curve = String(algorithm.dropFirst("ecdsa-sha2-".count))
            let width = ["nistp256": 32, "nistp384": 48][curve] ?? 66
            let number = Data(try hidden.string().drop { $0 == 0 })
            guard number.count <= width else { throw PrivateKeyError.malformed }
            return .ecdsa(curve: curve, scalar: Data(count: width - number.count) + number)
        default:
            throw PrivateKeyError.unsupportedType(algorithm)
        }
    }

    private static func hex(_ text: String) -> Data? {
        let digits = text.compactMap(\.hexDigitValue)
        guard digits.count == text.count, digits.count.isMultiple(of: 2) else { return nil }
        return Data(stride(from: 0, to: digits.count, by: 2).map { UInt8(digits[$0] << 4 | digits[$0 + 1]) })
    }

    private static func decrypt(_ data: Data, key: Data, iv: Data) throws -> Data {
        guard data.count.isMultiple(of: kCCBlockSizeAES128) else { throw PrivateKeyError.malformed }
        var output = [UInt8](repeating: 0, count: data.count)
        var moved = 0
        // No padding option: PuTTY fills the last block itself.
        let status = CCCrypt(
            CCOperation(kCCDecrypt), CCAlgorithm(kCCAlgorithmAES), 0,
            [UInt8](key), key.count, [UInt8](iv), [UInt8](data), data.count, &output, output.count, &moved
        )
        guard status == kCCSuccess, moved == data.count else { throw PrivateKeyError.malformed }
        return Data(output)
    }
}
