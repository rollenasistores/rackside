import Foundation
import RacksideCore
import Testing
@testable import Rackside

/// RSA and PuTTY keys against a real sshd. Needs `RACKSIDE_TEST_PPK_DIR`, a folder of keys authorised for
/// root. Those with `enc` or `argon2` in their name have the passphrase "secret pass".
@Suite(.enabled(if: Live.enabled && Live.environment["RACKSIDE_TEST_PPK_DIR"] != nil), .serialized)
struct KeyFileLiveTests {
    static let folder = Live.environment["RACKSIDE_TEST_PPK_DIR"] ?? ""
    static let files = ((try? FileManager.default.contentsOfDirectory(atPath: folder)) ?? [])
        .filter { $0.hasSuffix(".ppk") || ($0.hasPrefix("id_rsa") && !$0.hasSuffix(".pub")) }.sorted()

    @Test(arguments: files)
    func logsIn(file: String) async throws {
        let encrypted = file.contains("enc") || file.contains("argon2")
        let connection = try await Live.connect(
            "root", keyPath: "\(Self.folder)/\(file)", passphrase: encrypted ? "secret pass" : nil
        )
        #expect(try await connection.output("whoami") == "root\n")
        await connection.close()
    }

    @Test func asksForAMissingPassphrase() async throws {
        for file in Self.files where file.contains("enc") {
            do {
                _ = try await Live.connect("root", keyPath: "\(Self.folder)/\(file)")
                Issue.record("\(file) opened without its passphrase")
            } catch SSHConnectionError.needsPassphrase {
                // expected
            }
        }
    }

    @Test func rsaKeyInAnAgentLogsIn() async throws {
        let agent = try AgentLiveTests.Agent()
        // ssh-add refuses key files that others can read.
        let copy = agent.folder.appendingPathComponent("id_rsa").path
        try FileManager.default.copyItem(atPath: "\(Self.folder)/id_rsa", toPath: copy)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: copy)
        try agent.add(copy)
        let connection = try await Live.connect("root", auth: .agent, keyPath: "")
        #expect(try await connection.output("whoami") == "root\n")
        await connection.close()
    }
}
