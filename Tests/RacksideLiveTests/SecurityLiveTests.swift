import Foundation
import RacksideCore
import Testing
@testable import Rackside

/// The firewall and certificate commands against a real server. Each test passes without
/// checking anything when the server lacks the tool it needs.
@Suite(.enabled(if: Live.enabled), .serialized) struct SecurityLiveTests {
    private func status(_ connection: SSHConnection) async throws -> FirewallStatus? {
        let result = try await connection.runPrivileged(RemoteCommands.firewallStatus)
        if result.exitCode == 127 { return nil }
        #expect(result.succeeded, "\(result.failureMessage)")
        return Parsers.firewall(result.stdout)
    }

    @Test func addsAndDeletesAFirewallRule() async throws {
        let connection = try await Live.connect("root", auth: .privateKey, keyPath: Live.key)
        defer { Task { await connection.close() } }
        guard let before = try await status(connection) else { return }

        var draft = FirewallRuleDraft()
        draft.action = .limit
        draft.port = "47001"
        draft.source = "203.0.113.0/24"
        draft.comment = "rackside test"
        #expect(draft.problem == nil)
        #expect(try await connection.runPrivileged(RemoteCommands.firewallAdd(draft)).succeeded)

        let added = try #require(try await status(connection))
        let rule = try #require(added.rules.first { $0.target == "47001/tcp" })
        #expect(rule.action == "LIMIT")
        #expect(rule.direction == "IN")
        #expect(rule.source == "203.0.113.0/24")
        #expect(rule.comment == "rackside test")
        #expect(!added.allowsIncoming(port: 47001))

        #expect(try await connection.runPrivileged(RemoteCommands.firewallDelete(rule: rule.number)).succeeded)
        let after = try #require(try await status(connection))
        #expect(after.rules == before.rules)
        #expect(after.active == before.active)
    }

    @Test func aNonRootUserReadsTheFirewallThroughSudo() async throws {
        let connection = try await Live.connect("dev", auth: .password, password: "rackside-dev")
        defer { Task { await connection.close() } }
        do {
            let result = try await connection.runPrivileged(RemoteCommands.firewallStatus)
            #expect(result.succeeded || result.exitCode == 127, "\(result.failureMessage)")
        } catch SSHConnectionError.sudoNeedsPassword {
            // This account has no sudo password saved for the test; the path is covered elsewhere.
        }
    }

    @Test func readsCertificates() async throws {
        let connection = try await Live.connect("root", auth: .privateKey, keyPath: Live.key)
        defer { Task { await connection.close() } }
        let result = try await connection.runPrivileged(RemoteCommands.certificates)
        #expect(result.succeeded, "\(result.failureMessage)")
        let listing = Parsers.certificates(result.stdout)
        guard !listing.opensslMissing else { return }

        for certificate in listing.certificates {
            #expect(!certificate.fingerprint.isEmpty)
            #expect(certificate.expires != nil, "\(certificate.paths)")
            #expect(!certificate.title.isEmpty)
        }
        // The test server keeps a sample certificate in the place Let's Encrypt uses.
        if let shop = listing.certificates.first(where: { $0.certbotName == "shop.example.test" }) {
            #expect(shop.names == ["shop.example.test", "www.shop.example.test"])
            #expect(shop.paths.count == 2)
            #expect(shop.isSelfSigned)
        }
    }
}
