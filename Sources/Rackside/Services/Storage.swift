import RacksideCore
import Foundation
import Security

enum AppPaths {
    static let supportDirectory: URL = {
        // RACKSIDE_DATA_DIR keeps development and test runs away from your real server list.
        let directory: URL
        if let override = ProcessInfo.processInfo.environment["RACKSIDE_DATA_DIR"], !override.isEmpty {
            directory = URL(fileURLWithPath: override, isDirectory: true)
        } else {
            let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            directory = base.appendingPathComponent("Rackside", isDirectory: true)
        }
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }()

    static let servers = supportDirectory.appendingPathComponent("servers.json")
    static let knownHosts = supportDirectory.appendingPathComponent("known_hosts.json")
    static let lastSelection = supportDirectory.appendingPathComponent("last_selection")
}

// MARK: - Keychain

/// Passwords and key passphrases, one generic-password item per server and kind.
enum Keychain {
    enum Kind: String {
        case password
        case passphrase
    }

    private static let service = "app.rackside.credentials"

    private static func query(_ serverID: UUID, _ kind: Kind) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: "\(serverID.uuidString).\(kind.rawValue)",
        ]
    }

    static func get(_ kind: Kind, for serverID: UUID) -> String? {
        var query = query(serverID, kind)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess, let data = item as? Data else {
            return nil
        }
        return String(data: data, encoding: .utf8)
    }

    /// Stores the secret, or removes the item when `value` is nil or empty.
    static func set(_ value: String?, _ kind: Kind, for serverID: UUID) {
        let query = query(serverID, kind)
        SecItemDelete(query as CFDictionary)
        guard let value, !value.isEmpty else { return }
        var attributes = query
        attributes[kSecValueData as String] = Data(value.utf8)
        attributes[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlocked
        SecItemAdd(attributes as CFDictionary, nil)
    }

    static func removeAll(for serverID: UUID) {
        set(nil, .password, for: serverID)
        set(nil, .passphrase, for: serverID)
    }
}

// MARK: - Known hosts

/// Trust-on-first-use host keys, stored as OpenSSH public key strings keyed by `host:port`.
enum KnownHosts {
    private static func load() -> [String: String] {
        guard let data = try? Data(contentsOf: AppPaths.knownHosts),
              let hosts = try? JSONDecoder().decode([String: String].self, from: data)
        else { return [:] }
        return hosts
    }

    /// An address reached through a jump host is only meaningful from there: 10.0.0.5 behind one
    /// bastion is a different machine from 10.0.0.5 behind another.
    private static func key(_ server: Server) -> String {
        let address = "\(server.host):\(server.port)"
        return server.jumpServerID.map { "\(address) via \($0.uuidString)" } ?? address
    }

    static func hostKey(for server: Server) -> String? { load()[key(server)] }

    static func trust(_ hostKey: String, for server: Server) {
        var hosts = load()
        hosts[key(server)] = hostKey
        if let data = try? JSONEncoder().encode(hosts) {
            try? data.write(to: AppPaths.knownHosts, options: .atomic)
        }
    }
}

// MARK: - Server list

enum ServerFile {
    static func load() -> [Server] {
        guard let data = try? Data(contentsOf: AppPaths.servers),
              let servers = try? JSONDecoder().decode([Server].self, from: data)
        else { return [] }
        return servers
    }

    static func save(_ servers: [Server]) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? encoder.encode(servers) {
            try? data.write(to: AppPaths.servers, options: .atomic)
        }
    }
}

enum LastSelection {
    static func load() -> UUID? {
        (try? String(contentsOf: AppPaths.lastSelection, encoding: .utf8))
            .flatMap { UUID(uuidString: $0.trimmingCharacters(in: .whitespacesAndNewlines)) }
    }

    static func save(_ id: UUID?) {
        if let id {
            try? id.uuidString.write(to: AppPaths.lastSelection, atomically: true, encoding: .utf8)
        } else {
            try? FileManager.default.removeItem(at: AppPaths.lastSelection)
        }
    }
}
