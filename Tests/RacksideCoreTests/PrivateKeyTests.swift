import Foundation
import Testing
@testable import RacksideCore

@Suite struct PrivateKeyTests {
    // The test vectors of RFC 9106, section 5.
    @Test(arguments: [
        (Argon2.Variant.d, "512b391b6f1162975371d30919734294f868e3be3984f3c1a13a4db9fabe4acb"),
        (.i, "c814d9d1dc7f37aa13f0d77f2494bda1c8de6b016dd388d29952a4c4672b6ce8"),
        (.id, "0d640df58d78766c08c037a34a8b53c9d01ef0452d75b65eb52520e96b01e659"),
    ])
    func argon2(variant: Argon2.Variant, expected: String) {
        let tag = Argon2.hash(
            variant, password: Data(repeating: 1, count: 32), salt: Data(repeating: 2, count: 16),
            secret: Data(repeating: 3, count: 8), associated: Data(repeating: 4, count: 12),
            memory: 32, passes: 3, parallelism: 4, length: 32
        )
        #expect(tag.map { String(format: "%02x", $0) }.joined() == expected)
    }

    @Test func remainders() {
        #expect(RSAPrivateNumbers.remainder(Data([0x01, 0x00, 0x00]), by: Data([0xfb])) == Data([0x19]))
        #expect(RSAPrivateNumbers.remainder(Data([5]), by: Data([5])) == Data())
        #expect(RSAPrivateNumbers.remainder(Data([4]), by: Data([1, 0])) == Data([4]))
    }

    @Test func readsAnEncryptedKey() throws {
        let key = try PuTTYKey(Data(Self.encrypted.utf8), passphrase: "secret pass")
        #expect(key.comment == "ed25519 key")
        guard case .ed25519(let seed) = key.material else { Issue.record("Wrong kind of key"); return }
        #expect(seed.count == 32)
        // The same key saved in the older format, with Windows line endings.
        let old = Self.version2.replacingOccurrences(of: "\n", with: "\r\n")
        #expect(try PuTTYKey(Data(old.utf8), passphrase: "secret pass").material == key.material)
    }

    @Test func passphraseProblemsAreToldApart() {
        for text in [Self.encrypted, Self.version2] {
            let file = Data(text.utf8)
            #expect(throws: PrivateKeyError.needsPassphrase) { try PuTTYKey(file, passphrase: nil) }
            #expect(throws: PrivateKeyError.needsPassphrase) { try PuTTYKey(file, passphrase: "") }
            #expect(throws: PrivateKeyError.wrongPassphrase) { try PuTTYKey(file, passphrase: "wrong") }
        }
    }

    @Test func damagedFilesAreRefused() {
        let changed = Self.plain.replacingOccurrences(of: "ed25519 key", with: "another key")
        #expect(throws: PrivateKeyError.malformed) { try PuTTYKey(Data(changed.utf8), passphrase: nil) }
        #expect(throws: PrivateKeyError.malformed) { try PuTTYKey(Data(Self.plain.prefix(200).utf8), passphrase: nil) }
        let greedy = Self.encrypted.replacingOccurrences(of: "Argon2-Memory: 8192", with: "Argon2-Memory: 99999999")
        #expect(throws: PrivateKeyError.malformed) { try PuTTYKey(Data(greedy.utf8), passphrase: "secret pass") }
    }

    @Test func readsAKeyWithoutAPassphrase() throws {
        #expect(PuTTYKey.isPuTTYKey(Data(Self.plain.utf8)))
        #expect(try PuTTYKey(Data(Self.plain.utf8), passphrase: nil).material
            == PuTTYKey(Data(Self.encrypted.utf8), passphrase: "secret pass").material)
    }

    // Made by PuTTYgen 0.81 for these tests and used nowhere else.
    private static let encrypted = """
        PuTTY-User-Key-File-3: ssh-ed25519
        Encryption: aes256-cbc
        Comment: ed25519 key
        Public-Lines: 2
        AAAAC3NzaC1lZDI1NTE5AAAAICkuuRpLmKTJJPrVY16ZoFNrsZyB91uEIFk7w/Ev
        7O71
        Key-Derivation: Argon2id
        Argon2-Memory: 8192
        Argon2-Passes: 34
        Argon2-Parallelism: 1
        Argon2-Salt: bcc6af7faa88cae6be3aebe0e23a03c6
        Private-Lines: 1
        4MaG23n+CYRu3fUAv4QukRp2T/Lx+9F3Dl+bSU3VfNSB0xsmgGg/s5cpA/6yTdQw
        Private-MAC: c3161e8ad52f5b26695d462b24e106ddb59e550efe22cd3838c6467f4ffab7e1
        """
    private static let version2 = """
        PuTTY-User-Key-File-2: ssh-ed25519
        Encryption: aes256-cbc
        Comment: ed25519 key
        Public-Lines: 2
        AAAAC3NzaC1lZDI1NTE5AAAAICkuuRpLmKTJJPrVY16ZoFNrsZyB91uEIFk7w/Ev
        7O71
        Private-Lines: 1
        zLq+XYNGp6LC21V663rPD52dz5DtLjIg3E/vkUSwulnfEeTLh+wzrotAugBuS8DP
        Private-MAC: 28004e54cbc31aaa17489ede8f26a0612e77e18d
        """
    private static let plain = """
        PuTTY-User-Key-File-3: ssh-ed25519
        Encryption: none
        Comment: ed25519 key
        Public-Lines: 2
        AAAAC3NzaC1lZDI1NTE5AAAAICkuuRpLmKTJJPrVY16ZoFNrsZyB91uEIFk7w/Ev
        7O71
        Private-Lines: 1
        AAAAIMIkkh8gDGT9i7ITRG9OFQ28g7MXPiu59AGE2lTFoO8v
        Private-MAC: ec412eb8f187f191338fe6da4b184704392133f46a8c07dd178b505a64413d34
        """
}
