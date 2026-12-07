import Foundation
import RacksideCore
import Testing
@testable import Rackside

/// ECDSA keys and jump hosts. Needs `RACKSIDE_TEST_KEYS_DIR` with id_ecdsa256, id_ecdsa384, id_ecdsa521
/// and id_ecdsa_enc (passphrase "secret pass"), all authorised for root on the test server.
@Suite(.enabled(if: Live.enabled && Live.environment["RACKSIDE_TEST_KEYS_DIR"] != nil), .serialized)
struct ConnectionLiveTests {
    static let keys = Live.environment["RACKSIDE_TEST_KEYS_DIR"] ?? ""

    @Test(arguments: ["id_ecdsa256", "id_ecdsa384", "id_ecdsa521"])
    func ecdsaKeyLogsIn(name: String) async throws {
        let connection = try await Live.connect("root", keyPath: "\(Self.keys)/\(name)")
        #expect(try await connection.output("whoami") == "root\n")
        await connection.close()
    }

    @Test func encryptedECDSAKeyNeedsItsPassphrase() async throws {
        let path = "\(Self.keys)/id_ecdsa_enc"
        let connection = try await Live.connect("root", keyPath: path, passphrase: "secret pass")
        #expect(try await connection.output("whoami") == "root\n")
        await connection.close()

        await #expect(throws: SSHConnectionError.self) {
            _ = try await Live.connect("root", keyPath: path, passphrase: "wrong")
        }
    }

    @Test func connectsThroughAJumpHost() async throws {
        let jump = try await Live.connect("root")
        // From the jump host, the same machine is reachable on its own loopback, port 22.
        let target = Server(name: "inner", host: "127.0.0.1", port: 22, username: "dev", auth: .privateKey, keyPath: Live.key)
        let connection = try await SSHConnection.connect(
            to: target, password: nil, passphrase: nil, trustedHostKey: try await Live.hostKey(), through: jump
        )
        #expect(try await connection.output("whoami") == "dev\n")
        // sshd saw the connection arrive from the jump host itself, not from this Mac.
        #expect(try await connection.output("echo $SSH_CLIENT").hasPrefix("127.0.0.1 "))
        // SFTP works through the tunnel too.
        #expect(try await connection.homeDirectory() == "/home/dev")
        await connection.close()
    }

    @Test func jumpTargetWithUnknownHostKeyIsRejected() async throws {
        let jump = try await Live.connect("root")
        let target = Server(name: "inner", host: "127.0.0.1", port: 22, username: "dev", auth: .privateKey, keyPath: Live.key)
        do {
            _ = try await SSHConnection.connect(to: target, password: nil, passphrase: nil, trustedHostKey: nil, through: jump)
            Issue.record("An unknown host key was accepted through a jump host")
        } catch SSHConnectionError.unknownHost(let key) {
            #expect(key == (try await Live.hostKey()))
        }
    }
}

/// DNF, against a Red Hat style server. Needs `RACKSIDE_TEST_DNF_PORT`.
@Suite(.enabled(if: Live.enabled && Live.environment["RACKSIDE_TEST_DNF_PORT"] != nil), .serialized)
struct DNFLiveTests {
    static func connect() async throws -> SSHConnection {
        let server = Server(
            name: "dnf", host: Live.host, port: Int(Live.environment["RACKSIDE_TEST_DNF_PORT"] ?? "") ?? 2223,
            username: "root", auth: .privateKey, keyPath: Live.key
        )
        do {
            _ = try await SSHConnection.connect(to: server, password: nil, passphrase: nil, trustedHostKey: nil)
        } catch SSHConnectionError.unknownHost(let key) {
            return try await SSHConnection.connect(to: server, password: nil, passphrase: nil, trustedHostKey: key)
        }
        throw SSHConnectionError.commandFailed("An unknown host key was accepted")
    }

    @Test func detectsListsSearchesInstallsAndRemoves() async throws {
        let connection = try await Self.connect()
        let name = try await connection.output(PackageManager.detect).trimmingCharacters(in: .whitespacesAndNewlines)
        #expect(PackageManager(rawValue: name) == .dnf)
        let dnf = PackageManager.dnf

        let packages = Parsers.packages(try await connection.output(dnf.list))
        #expect(packages.contains { $0.name == "bash" && !$0.version.isEmpty && !$0.summary.isEmpty })
        #expect(!packages.contains { $0.name == "tree" })

        let found = Parsers.packageSearch(try await connection.output(dnf.search("tree")), query: "tree", limit: 50)
        #expect(found.first?.name == "tree")

        _ = try await connection.privilegedOutput(dnf.install("tree"))
        #expect(Parsers.packages(try await connection.output(dnf.list)).contains { $0.name == "tree" })
        _ = try await connection.privilegedOutput(dnf.remove("tree"))
        #expect(!Parsers.packages(try await connection.output(dnf.list)).contains { $0.name == "tree" })

        // The other sections work on this distribution as well.
        #expect(!Parsers.sockets(try await connection.output(RemoteCommands.listeningPorts)).isEmpty)
        await connection.close()
    }
}
