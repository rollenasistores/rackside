import Citadel
import Foundation
import NIOCore
import NIOSSH
import RacksideCore

/// Logging in with a key that stays inside an SSH agent.
///
/// The SSH library signs with a private key object. These types stand in for one: the public
/// half comes from the agent, and signing is passed on to it. The library needs a separate type
/// for each algorithm name, which is what `AgentAlgorithm` supplies.
protocol AgentAlgorithm {
    static var name: String { get }
}

enum AgentEd25519: AgentAlgorithm { static let name = "ssh-ed25519" }
enum AgentP256: AgentAlgorithm { static let name = "ecdsa-sha2-nistp256" }
enum AgentP384: AgentAlgorithm { static let name = "ecdsa-sha2-nistp384" }
enum AgentP521: AgentAlgorithm { static let name = "ecdsa-sha2-nistp521" }
/// RSA is signed with SHA-1, as with key files. Many servers no longer accept that.
enum AgentRSA: AgentAlgorithm { static let name = "ssh-rsa" }

/// These are only ever written to the server, never read back or checked.
private struct NotReadable: Error {}

struct AgentPublicKey<Algorithm: AgentAlgorithm>: NIOSSHPublicKeyProtocol {
    static var publicKeyPrefix: String { Algorithm.name }
    let rawRepresentation: Data

    func isValidSignature<D: DataProtocol>(_ signature: NIOSSHSignatureProtocol, for data: D) -> Bool { false }
    func write(to buffer: inout ByteBuffer) -> Int { buffer.writeBytes(rawRepresentation) }
    static func read(from buffer: inout ByteBuffer) throws -> Self { throw NotReadable() }
}

struct AgentSignature<Algorithm: AgentAlgorithm>: NIOSSHSignatureProtocol {
    static var signaturePrefix: String { Algorithm.name }
    let rawRepresentation: Data

    func write(to buffer: inout ByteBuffer) -> Int { buffer.writeBytes(rawRepresentation) }
    static func read(from buffer: inout ByteBuffer) throws -> Self { throw NotReadable() }
}

struct AgentPrivateKey<Algorithm: AgentAlgorithm>: NIOSSHPrivateKeyProtocol {
    static var keyPrefix: String { Algorithm.name }
    let agent: SSHAgent
    let identity: SSHAgentIdentity

    var publicKey: NIOSSHPublicKeyProtocol { AgentPublicKey<Algorithm>(rawRepresentation: identity.body) }

    func signature<D: DataProtocol>(for data: D) throws -> NIOSSHSignatureProtocol {
        let signature = try agent.sign(Data(data), with: identity)
        guard signature.algorithm == Algorithm.name else { throw SSHAgentError.malformed }
        return AgentSignature<Algorithm>(rawRepresentation: signature.body)
    }
}

/// Offers one agent key. Citadel asks a custom method only once, so each key gets its own attempt.
private final class AgentKeyOffer: NIOSSHClientUserAuthenticationDelegate, @unchecked Sendable {
    private let username: String
    private let key: NIOSSHPrivateKey

    init(username: String, key: NIOSSHPrivateKey) {
        self.username = username
        self.key = key
    }

    func nextAuthenticationType(
        availableMethods: NIOSSHAvailableUserAuthenticationMethods,
        nextChallengePromise: EventLoopPromise<NIOSSHUserAuthenticationOffer?>
    ) {
        guard availableMethods.contains(.publicKey) else {
            nextChallengePromise.fail(SSHClientError.unsupportedPrivateKeyAuthentication)
            return
        }
        nextChallengePromise.succeed(NIOSSHUserAuthenticationOffer(
            username: username, serviceName: "", offer: .privateKey(.init(privateKey: key))
        ))
    }
}

enum AgentAuthentication {
    /// How many keys are tried before giving up. Servers hang up after a handful of failures.
    static let limit = 5

    /// One way of logging in per usable key in the agent, best candidates first.
    static func methods(for server: Server) throws -> [SSHAuthenticationMethod] {
        let config = try? String(contentsOfFile: NSString(string: "~/.ssh/config").expandingTildeInPath, encoding: .utf8)
        guard let path = SSHAgent.socketPath(environment: ProcessInfo.processInfo.environment, sshConfig: config) else {
            throw SSHAgentError.unavailable
        }
        let agent = SSHAgent(socketPath: path)
        let methods = order(try agent.identities(), preferring: preferredBlob(for: server)).compactMap { identity in
            key(for: identity, in: agent).map { SSHAuthenticationMethod.custom(AgentKeyOffer(username: server.username, key: $0)) }
        }
        guard !methods.isEmpty else { throw SSHAgentError.noIdentities }
        return Array(methods.prefix(limit))
    }

    /// The key named for this server goes first, then the modern algorithms, then RSA.
    static func order(_ identities: [SSHAgentIdentity], preferring preferred: Data?) -> [SSHAgentIdentity] {
        func rank(_ identity: SSHAgentIdentity) -> Int {
            if identity.blob == preferred { return 0 }
            return identity.algorithm == AgentRSA.name ? 2 : 1
        }
        return identities.enumerated().sorted { (rank($0.element), $0.offset) < (rank($1.element), $1.offset) }.map(\.element)
    }

    /// When the server names a key file, its public half says which agent key to try first.
    private static func preferredBlob(for server: Server) -> Data? {
        guard !server.keyPath.isEmpty else { return nil }
        let path = NSString(string: server.keyPath).expandingTildeInPath
        let publicPath = path.hasSuffix(".pub") ? path : path + ".pub"
        guard let text = try? String(contentsOfFile: publicPath, encoding: .utf8) else { return nil }
        let parts = text.split(separator: " ")
        return parts.count >= 2 ? Data(base64Encoded: String(parts[1])) : nil
    }

    private static func key(for identity: SSHAgentIdentity, in agent: SSHAgent) -> NIOSSHPrivateKey? {
        switch identity.algorithm {
        case AgentEd25519.name: NIOSSHPrivateKey(custom: AgentPrivateKey<AgentEd25519>(agent: agent, identity: identity))
        case AgentP256.name: NIOSSHPrivateKey(custom: AgentPrivateKey<AgentP256>(agent: agent, identity: identity))
        case AgentP384.name: NIOSSHPrivateKey(custom: AgentPrivateKey<AgentP384>(agent: agent, identity: identity))
        case AgentP521.name: NIOSSHPrivateKey(custom: AgentPrivateKey<AgentP521>(agent: agent, identity: identity))
        case AgentRSA.name: NIOSSHPrivateKey(custom: AgentPrivateKey<AgentRSA>(agent: agent, identity: identity))
        default: nil
        }
    }
}
