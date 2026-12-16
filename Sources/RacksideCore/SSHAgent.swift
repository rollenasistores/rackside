import Foundation

/// One key held by an SSH agent.
public struct SSHAgentIdentity: Equatable, Sendable {
    /// The public key in SSH wire format: the algorithm name, then the key itself.
    public let blob: Data
    public let comment: String

    public init(blob: Data, comment: String) {
        self.blob = blob
        self.comment = comment
    }

    /// For example `ssh-ed25519`.
    public var algorithm: String {
        var reader = SSHAgentWire.Reader(blob)
        return (try? reader.string()).map { String(decoding: $0, as: UTF8.self) } ?? ""
    }

    /// The key without its algorithm name.
    public var body: Data {
        var reader = SSHAgentWire.Reader(blob)
        _ = try? reader.string()
        return reader.rest
    }
}

/// A signature made by an agent: the algorithm name and what follows it on the wire.
public struct SSHAgentSignature: Equatable, Sendable {
    public let algorithm: String
    public let body: Data
}

public enum SSHAgentError: LocalizedError, Equatable {
    case unavailable
    case noIdentities
    case refused
    case malformed

    public var errorDescription: String? {
        switch self {
        case .unavailable:
            "No SSH agent could be reached. Start one, or name it with IdentityAgent in ~/.ssh/config."
        case .noIdentities:
            "The SSH agent has no keys. Add one with ssh-add, or unlock the app that provides the agent."
        case .refused:
            "The SSH agent refused to sign in. If it asked for approval, it was not given."
        case .malformed:
            "The SSH agent sent a reply that could not be understood."
        }
    }
}

/// The messages of the ssh-agent protocol (draft-miller-ssh-agent) that logging in needs.
public enum SSHAgentWire {
    static let requestIdentities: UInt8 = 11
    static let identitiesAnswer: UInt8 = 12
    static let signRequest: UInt8 = 13
    static let signResponse: UInt8 = 14

    /// A length-prefixed string.
    public static func string(_ data: Data) -> Data {
        var length = UInt32(data.count).bigEndian
        return Data(bytes: &length, count: 4) + data
    }

    /// A whole message: its length, then its payload.
    public static func frame(_ payload: Data) -> Data { string(payload) }

    public static func identitiesRequest() -> Data { Data([requestIdentities]) }

    /// - Parameter flags: 4 asks for an RSA signature with SHA-512 in place of SHA-1.
    public static func signRequest(blob: Data, data: Data, flags: UInt32 = 0) -> Data {
        var flags = flags.bigEndian
        return Data([signRequest]) + string(blob) + string(data) + Data(bytes: &flags, count: 4)
    }

    public static func parseIdentities(_ payload: Data) throws -> [SSHAgentIdentity] {
        var reader = Reader(payload)
        guard try reader.byte() == identitiesAnswer else { throw SSHAgentError.refused }
        let count = try reader.uint32()
        guard count <= 1024 else { throw SSHAgentError.malformed }
        return try (0..<count).map { _ in
            let blob = try reader.string()
            let comment = String(decoding: try reader.string(), as: UTF8.self)
            return SSHAgentIdentity(blob: blob, comment: comment)
        }
    }

    public static func parseSignature(_ payload: Data) throws -> SSHAgentSignature {
        var reader = Reader(payload)
        guard try reader.byte() == signResponse else { throw SSHAgentError.refused }
        var signature = Reader(try reader.string())
        let algorithm = String(decoding: try signature.string(), as: UTF8.self)
        return SSHAgentSignature(algorithm: algorithm, body: signature.rest)
    }

    public struct Reader {
        private let data: Data
        private var offset: Int

        public init(_ data: Data) {
            self.data = data
            self.offset = data.startIndex
        }

        public var rest: Data { data[offset...] }

        public mutating func byte() throws -> UInt8 {
            guard offset < data.endIndex else { throw SSHAgentError.malformed }
            defer { offset += 1 }
            return data[offset]
        }

        public mutating func uint32() throws -> UInt32 {
            guard data.endIndex - offset >= 4 else { throw SSHAgentError.malformed }
            defer { offset += 4 }
            return data[offset..<offset + 4].reduce(0) { $0 << 8 | UInt32($1) }
        }

        public mutating func string() throws -> Data {
            let length = Int(try uint32())
            guard data.endIndex - offset >= length else { throw SSHAgentError.malformed }
            defer { offset += length }
            return Data(data[offset..<offset + length])
        }
    }
}

/// Talks to an SSH agent over its socket: the system agent, or one an app such as 1Password provides.
/// The private keys never leave the agent; it is asked to sign, and may ask the person first.
public struct SSHAgent: Sendable {
    public let socketPath: String

    public init(socketPath: String) { self.socketPath = socketPath }

    /// The agent `ssh` would use: `IdentityAgent` from the SSH config when it names one,
    /// otherwise `SSH_AUTH_SOCK`. Host blocks are not considered; the first `IdentityAgent` wins.
    public static func socketPath(environment: [String: String], sshConfig: String?) -> String? {
        let fromEnvironment = environment["SSH_AUTH_SOCK"].flatMap { $0.isEmpty ? nil : $0 }
        for line in (sshConfig ?? "").split(whereSeparator: \.isNewline) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard trimmed.lowercased().hasPrefix("identityagent"),
                  let separator = trimmed.firstIndex(where: { $0 == " " || $0 == "\t" || $0 == "=" })
            else { continue }
            var value = trimmed[separator...].trimmingCharacters(in: CharacterSet(charactersIn: " \t=\""))
            if value.isEmpty { continue }
            if value.lowercased() == "none" { return nil }
            if value == "SSH_AUTH_SOCK" || value == "$SSH_AUTH_SOCK" { return fromEnvironment }
            if value.hasPrefix("~") {
                value = (environment["HOME"] ?? NSHomeDirectory()) + value.dropFirst()
            }
            return value
        }
        return fromEnvironment
    }

    public func identities() throws -> [SSHAgentIdentity] {
        try SSHAgentWire.parseIdentities(try exchange(SSHAgentWire.identitiesRequest()))
    }

    public func sign(_ data: Data, with identity: SSHAgentIdentity, flags: UInt32 = 0) throws -> SSHAgentSignature {
        try SSHAgentWire.parseSignature(try exchange(SSHAgentWire.signRequest(blob: identity.blob, data: data, flags: flags)))
    }

    /// Sends one message and waits for its answer. The wait is long because an agent may
    /// stop to ask for a fingerprint or a password.
    private func exchange(_ payload: Data) throws -> Data {
        let descriptor = socket(AF_UNIX, SOCK_STREAM, 0)
        guard descriptor >= 0 else { throw SSHAgentError.unavailable }
        defer { close(descriptor) }

        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        let path = Array(socketPath.utf8)
        let capacity = MemoryLayout.size(ofValue: address.sun_path)
        guard path.count < capacity else { throw SSHAgentError.unavailable }
        withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: path) }

        let connected = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                connect(descriptor, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        guard connected == 0 else { throw SSHAgentError.unavailable }

        var timeout = timeval(tv_sec: 120, tv_usec: 0)
        setsockopt(descriptor, SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))

        let message = [UInt8](SSHAgentWire.frame(payload))
        var sent = 0
        while sent < message.count {
            let count = message[sent...].withUnsafeBytes { write(descriptor, $0.baseAddress, $0.count) }
            guard count > 0 else { throw SSHAgentError.unavailable }
            sent += count
        }

        func receive(_ count: Int) throws -> Data {
            var buffer = [UInt8](repeating: 0, count: count)
            var received = 0
            while received < count {
                let got = buffer[received...].withUnsafeMutableBytes { read(descriptor, $0.baseAddress, $0.count) }
                guard got > 0 else { throw SSHAgentError.refused }
                received += got
            }
            return Data(buffer)
        }

        var header = SSHAgentWire.Reader(try receive(4))
        let length = Int(try header.uint32())
        guard length > 0, length <= 1 << 20 else { throw SSHAgentError.malformed }
        return try receive(length)
    }
}
