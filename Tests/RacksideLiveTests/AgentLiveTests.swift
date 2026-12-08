import Foundation
import RacksideCore
import Testing
@testable import Rackside

/// Signing in with keys held by a real `ssh-agent`, started for the test on its own socket.
@Suite(.enabled(if: Live.enabled), .serialized) struct AgentLiveTests {
    /// A private agent. `SSH_AUTH_SOCK` points this process at it for as long as it lives.
    final class Agent {
        let folder: URL
        let socket: String
        private let process = Process()

        init() throws {
            folder = URL(fileURLWithPath: "/tmp/rs-agent-\(UUID().uuidString.prefix(8))")
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            socket = folder.appendingPathComponent("s").path
            process.executableURL = URL(fileURLWithPath: "/usr/bin/ssh-agent")
            process.arguments = ["-D", "-a", socket]
            process.standardOutput = FileHandle.nullDevice
            try process.run()
            for _ in 0..<50 where !FileManager.default.fileExists(atPath: socket) { usleep(100_000) }
            setenv("SSH_AUTH_SOCK", socket, 1)
        }

        func run(_ tool: String, _ arguments: [String]) throws {
            let command = Process()
            command.executableURL = URL(fileURLWithPath: tool)
            command.arguments = arguments
            command.environment = ["SSH_AUTH_SOCK": socket]
            command.standardOutput = FileHandle.nullDevice
            command.standardError = FileHandle.nullDevice
            try command.run()
            command.waitUntilExit()
            guard command.terminationStatus == 0 else { throw SSHConnectionError.commandFailed("\(tool) failed") }
        }

        func add(_ key: String) throws { try run("/usr/bin/ssh-add", [key]) }

        /// A key the server has never heard of.
        func addStranger(_ name: String = "stranger") throws -> String {
            let path = folder.appendingPathComponent(name).path
            try run("/usr/bin/ssh-keygen", ["-q", "-t", "ed25519", "-N", "", "-f", path])
            try add(path)
            return path
        }

        deinit {
            process.terminate()
            try? FileManager.default.removeItem(at: folder)
        }
    }

    private func connect(_ user: String = "root", keyPath: String = "") async throws -> SSHConnection {
        try await SSHConnection.connect(
            to: Live.server(user, auth: .agent, keyPath: keyPath), password: nil, passphrase: nil,
            trustedHostKey: try await Live.hostKey()
        )
    }

    @Test func signsInWithAnEd25519Key() async throws {
        let agent = try Agent()
        try agent.add(Live.key)
        let connection = try await connect()
        #expect(try await connection.output("whoami") == "root\n")
        await connection.close()
    }

    @Test func signsInWithEachECDSAKey() async throws {
        let folder = URL(fileURLWithPath: Live.key).deletingLastPathComponent()
        for name in ["id_ecdsa256", "id_ecdsa384", "id_ecdsa521"] {
            let key = folder.appendingPathComponent(name).path
            guard FileManager.default.fileExists(atPath: key) else { continue }
            let agent = try Agent()
            try agent.add(key)
            let connection = try await connect()
            #expect(try await connection.output("whoami") == "root\n", "\(name)")
            await connection.close()
        }
    }

    @Test func triesTheNextKeyWhenOneIsRefused() async throws {
        let agent = try Agent()
        _ = try agent.addStranger()
        try agent.add(Live.key)
        let connection = try await connect()
        #expect(try await connection.output("whoami") == "root\n")
        await connection.close()
    }

    @Test func theNamedKeyGoesFirst() throws {
        let agent = try Agent()
        _ = try agent.addStranger()
        try agent.add(Live.key)
        let identities = try SSHAgent(socketPath: agent.socket).identities()
        #expect(identities.count == 2)
        let wanted = identities[1]
        #expect(AgentAuthentication.order(identities, preferring: wanted.blob).first == wanted)
        #expect(AgentAuthentication.order(identities, preferring: nil) == identities)
    }

    @Test func reportsWhenNoKeyIsAccepted() async throws {
        let agent = try Agent()
        _ = try agent.addStranger("one")
        _ = try agent.addStranger("two")
        do {
            let connection = try await connect()
            await connection.close()
            Issue.record("A key the server does not know was accepted")
        } catch SSHConnectionError.agentKeysRejected(let count) {
            #expect(count == 2)
        }
    }

    @Test func reportsAnEmptyAgent() async throws {
        let agent = try Agent()
        await #expect(throws: SSHAgentError.noIdentities) { _ = try await connect() }
        withExtendedLifetime(agent) {}
    }

    @Test func unknownHostIsStillReported() async throws {
        let agent = try Agent()
        try agent.add(Live.key)
        do {
            let connection = try await SSHConnection.connect(
                to: Live.server("root", auth: .agent), password: nil, passphrase: nil, trustedHostKey: nil
            )
            await connection.close()
            Issue.record("An unknown host key was accepted")
        } catch SSHConnectionError.unknownHost {
            // expected
        }
    }
}
