import Foundation

// MARK: - Server profile

public enum AuthMethod: String, Codable, CaseIterable, Sendable {
    case password
    case privateKey
    /// A key held by an SSH agent, such as the system's or 1Password's.
    case agent
}

/// A saved connection profile. Secrets (password, key passphrase) are never stored here;
/// they live in the Keychain, keyed by `id`.
public struct Server: Identifiable, Codable, Hashable, Sendable {
    public var id: UUID
    public var name: String
    public var host: String
    public var port: Int
    public var username: String
    public var auth: AuthMethod
    /// Path to an OpenSSH private key, e.g. `~/.ssh/id_ed25519`. With `auth == .agent` it only
    /// says which of the agent's keys to try first.
    public var keyPath: String
    public var tags: [String]
    /// Sidebar section the server is listed under. Empty for none.
    public var group: String
    /// Another saved server to connect through (a bastion or jump host).
    public var jumpServerID: UUID?

    public init(
        id: UUID = UUID(),
        name: String = "",
        host: String = "",
        port: Int = 22,
        username: String = "root",
        auth: AuthMethod = .privateKey,
        keyPath: String = "",
        tags: [String] = [],
        group: String = "",
        jumpServerID: UUID? = nil
    ) {
        self.id = id
        self.name = name
        self.host = host
        self.port = port
        self.username = username
        self.auth = auth
        self.keyPath = keyPath
        self.tags = tags
        self.group = group
        self.jumpServerID = jumpServerID
    }

    // Written out so server lists saved before `group` existed still load.
    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(UUID.self, forKey: .id)
        name = try values.decodeIfPresent(String.self, forKey: .name) ?? ""
        host = try values.decode(String.self, forKey: .host)
        port = try values.decodeIfPresent(Int.self, forKey: .port) ?? 22
        username = try values.decode(String.self, forKey: .username)
        auth = try values.decodeIfPresent(AuthMethod.self, forKey: .auth) ?? .privateKey
        keyPath = try values.decodeIfPresent(String.self, forKey: .keyPath) ?? ""
        tags = try values.decodeIfPresent([String].self, forKey: .tags) ?? []
        group = try values.decodeIfPresent(String.self, forKey: .group) ?? ""
        jumpServerID = try values.decodeIfPresent(UUID.self, forKey: .jumpServerID)
    }

    public var displayName: String { name.isEmpty ? host : name }
    public var address: String { port == 22 ? "\(username)@\(host)" : "\(username)@\(host):\(port)" }
    public var isRoot: Bool { username == "root" }
}

// MARK: - Stats

public struct CPUTimes: Equatable, Sendable {
    public var idle: UInt64
    public var total: UInt64
    public init(idle: UInt64, total: UInt64) {
        self.idle = idle
        self.total = total
    }

    /// CPU usage in percent between an earlier sample and this one.
    public func usage(since previous: CPUTimes) -> Double? {
        guard total > previous.total, idle >= previous.idle else { return nil }
        let totalDelta = Double(total - previous.total)
        let idleDelta = Double(idle - previous.idle)
        return max(0, min(100, (1 - idleDelta / totalDelta) * 100))
    }
}

public struct DiskUsage: Identifiable, Equatable, Sendable {
    public var filesystem: String
    public var totalBytes: UInt64
    public var usedBytes: UInt64
    public var availableBytes: UInt64
    public var mountPoint: String
    public var id: String { mountPoint }
    public var usedFraction: Double {
        let denominator = usedBytes + availableBytes
        return denominator == 0 ? 0 : Double(usedBytes) / Double(denominator)
    }
}

public struct NetworkCounters: Equatable, Sendable {
    public var receivedBytes: UInt64
    public var sentBytes: UInt64
    public init(receivedBytes: UInt64 = 0, sentBytes: UInt64 = 0) {
        self.receivedBytes = receivedBytes
        self.sentBytes = sentBytes
    }
}

/// One raw sample of a server's state. Rates (CPU %, network bytes/s) need two samples.
public struct StatsSample: Equatable, Sendable {
    public var hostname = ""
    public var os = ""
    public var kernel = ""
    public var uptimeSeconds: Double = 0
    public var load: [Double] = []
    public var cpuCount = 1
    public var cpu = CPUTimes(idle: 0, total: 0)
    public var memoryTotalBytes: UInt64 = 0
    public var memoryAvailableBytes: UInt64 = 0
    public var swapTotalBytes: UInt64 = 0
    public var swapFreeBytes: UInt64 = 0
    public var disks: [DiskUsage] = []
    public var network = NetworkCounters()

    public init() {}

    public var memoryUsedBytes: UInt64 { memoryTotalBytes > memoryAvailableBytes ? memoryTotalBytes - memoryAvailableBytes : 0 }
    public var memoryUsedFraction: Double {
        memoryTotalBytes == 0 ? 0 : Double(memoryUsedBytes) / Double(memoryTotalBytes)
    }
    public var swapUsedBytes: UInt64 { swapTotalBytes > swapFreeBytes ? swapTotalBytes - swapFreeBytes : 0 }
}

// MARK: - Processes

public struct RemoteProcess: Identifiable, Equatable, Sendable {
    public var pid: Int
    public var user: String
    public var cpuPercent: Double
    public var memoryPercent: Double
    public var residentBytes: UInt64
    public var command: String
    public var id: Int { pid }

    /// Short name: the executable's basename, without arguments.
    public var name: String {
        let first = command.split(separator: " ", maxSplits: 1).first.map(String.init) ?? command
        if first.hasPrefix("[") { return first }
        let base = first.split(separator: "/").last.map(String.init) ?? first
        // Daemons that retitle themselves show up as "sshd: user@pts/0" or "nginx: worker process".
        return base.hasSuffix(":") ? String(base.dropLast()) : base
    }
}

// MARK: - systemd services

public struct SystemService: Identifiable, Equatable, Sendable {
    public var unit: String
    public var load: String
    public var active: String
    public var sub: String
    public var description: String
    /// `enabled`, `disabled`, `static`, ... Empty when unknown.
    public var enablement: String
    public var id: String { unit }
    public var name: String { unit.hasSuffix(".service") ? String(unit.dropLast(8)) : unit }
    public var isRunning: Bool { active == "active" && sub == "running" }
    public var isFailed: Bool { active == "failed" }
}

// MARK: - Docker

public struct DockerContainer: Identifiable, Equatable, Sendable {
    public var id: String
    public var name: String
    public var image: String
    public var state: String
    public var status: String
    public var ports: String
    public var isRunning: Bool { state == "running" }
    public var shortID: String { String(id.prefix(12)) }
}

public struct DockerImage: Identifiable, Equatable, Sendable {
    public var id: String
    public var repository: String
    public var tag: String
    public var size: String
    public var created: String
    public var reference: String { tag.isEmpty || tag == "<none>" ? repository : "\(repository):\(tag)" }
}

public struct DockerVolume: Identifiable, Equatable, Sendable {
    public var name: String
    public var driver: String
    public var id: String { name }
}

public struct DockerNetwork: Identifiable, Equatable, Sendable {
    public var id: String
    public var name: String
    public var driver: String
    public var scope: String
}

public struct DockerStats: Equatable, Sendable {
    public var cpu: String
    public var memoryUsage: String
    public var memoryPercent: String
}
