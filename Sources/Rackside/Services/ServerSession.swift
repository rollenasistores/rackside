import RacksideCore
import Foundation
import Observation

enum ConnectionState: Equatable {
    case disconnected
    case connecting
    case connected
    case failed(String)
    /// The server's key is unknown (`changed == false`) or differs from the trusted one.
    case untrustedHost(hostKey: String, changed: Bool)
}

/// One point of the dashboard's history.
struct StatsPoint: Identifiable {
    let id: Int
    let date: Date
    let cpuPercent: Double
    let memoryPercent: Double
    let receivedPerSecond: Double
    let sentPerSecond: Double
}

/// The live state of one server: its connection and the stats polled from it.
@MainActor
@Observable
final class ServerSession: Identifiable {
    private(set) var server: Server
    private(set) var state: ConnectionState = .disconnected
    private(set) var connection: SSHConnection?

    private(set) var latest: StatsSample?
    private(set) var history: [StatsPoint] = []
    private(set) var statsError: String?

    let terminals = TerminalStore()

    /// The screen this server is showing. Kept here so the menu bar can change it, and so each
    /// server comes back to the screen you left it on.
    var tab = DetailTab.overview

    private var monitor: Task<Void, Never>?
    private var previousSample: (sample: StatsSample, date: Date)?
    private var nextPointID = 0
    /// Bumped on every connect/disconnect so callbacks from an old connection are ignored.
    private var generation = 0

    nonisolated var id: UUID { serverID }
    private nonisolated let serverID: UUID

    /// Looks up a saved server by id, to find the jump host this one connects through.
    private let lookup: (UUID) -> Server?

    /// Whether the account's server limit keeps this server from connecting.
    private let isLocked: () -> Bool

    /// Decides when a reading is worth a notification.
    private var alerts = AlertTracker()
    private let alertSettings: () -> AlertSettings
    private let onAlert: (AlertEvent) -> Void
    private let onConnected: () -> Void

    init(
        server: Server,
        lookup: @escaping (UUID) -> Server? = { _ in nil },
        isLocked: @escaping () -> Bool = { false },
        alertSettings: @escaping () -> AlertSettings = { AlertSettings() },
        onAlert: @escaping (AlertEvent) -> Void = { _ in },
        onConnected: @escaping () -> Void = {}
    ) {
        self.onConnected = onConnected
        self.server = server
        self.serverID = server.id
        self.lookup = lookup
        self.isLocked = isLocked
        self.alertSettings = alertSettings
        self.onAlert = onAlert
    }

    /// True while something about this server has been reported and has not recovered.
    var hasAlert: Bool { !alerts.active.isEmpty }

    /// What is wrong, in words, for a tooltip.
    var alertSummary: String { alerts.active.map(\.label).sorted().joined(separator: ", ") }

    var isConnected: Bool { state == .connected }
    var cpuPercent: Double? { history.last?.cpuPercent }

    func update(server: Server) {
        self.server = server
    }

    // MARK: Connection

    func connect() async {
        guard state != .connecting, state != .connected else { return }
        guard !isLocked() else {
            state = .failed(AppModel.lockedMessage)
            return
        }
        generation += 1
        let generation = generation
        state = .connecting
        do {
            let jump = try await openJump(for: server, visited: [server.id])
            let connection = try await SSHConnection.connect(
                to: server,
                password: Keychain.get(.password, for: server.id),
                passphrase: Keychain.get(.passphrase, for: server.id),
                trustedHostKey: KnownHosts.hostKey(for: server),
                through: jump
            )
            guard generation == self.generation else {
                await connection.close()
                return
            }
            self.connection = connection
            state = .connected
            alerts.connection(lost: false, server: server.displayName, settings: alertSettings()).forEach(onAlert)
            onConnected()
            connection.onDisconnect { [weak self] in
                Task { @MainActor in self?.connectionLost(generation: generation) }
            }
            startMonitoring(connection, generation: generation)
        } catch {
            guard generation == self.generation else { return }
            switch error {
            case SSHConnectionError.unknownHost(let hostKey):
                state = .untrustedHost(hostKey: hostKey, changed: false)
            case SSHConnectionError.hostKeyChanged(let hostKey):
                state = .untrustedHost(hostKey: hostKey, changed: true)
            default:
                state = .failed(Self.connectionFailureMessage(error))
            }
        }
    }

    /// Connects to the jump host `server` goes through, if it has one. Jump hosts can chain.
    private func openJump(for server: Server, visited: Set<UUID>) async throws -> SSHConnection? {
        guard let id = server.jumpServerID else { return nil }
        guard let jumpServer = lookup(id) else {
            throw SSHConnectionError.jumpHost("The jump host for \(server.displayName) no longer exists. Edit the server and choose another.")
        }
        guard !visited.contains(id) else {
            throw SSHConnectionError.jumpHost("\(jumpServer.displayName) and \(server.displayName) are set to connect through each other.")
        }
        // The jump host's key is never accepted silently on the way to somewhere else.
        guard let hostKey = KnownHosts.hostKey(for: jumpServer) else {
            throw SSHConnectionError.jumpHost("Connect to the jump host \(jumpServer.displayName) on its own once, to check and trust its host key.")
        }
        let parent = try await openJump(for: jumpServer, visited: visited.union([id]))
        do {
            return try await SSHConnection.connect(
                to: jumpServer,
                password: Keychain.get(.password, for: jumpServer.id),
                passphrase: Keychain.get(.passphrase, for: jumpServer.id),
                trustedHostKey: hostKey,
                through: parent
            )
        } catch SSHConnectionError.hostKeyChanged {
            throw SSHConnectionError.jumpHost("The host key of the jump host \(jumpServer.displayName) has changed. Connect to it on its own to review the new key.")
        } catch {
            throw SSHConnectionError.jumpHost("Could not connect to the jump host \(jumpServer.displayName): \(Self.connectionFailureMessage(error))")
        }
    }

    /// Records the presented host key as trusted and connects again.
    func trustHostAndConnect(hostKey: String) async {
        KnownHosts.trust(hostKey, for: server)
        state = .disconnected
        await connect()
    }

    func disconnect() {
        generation += 1
        monitor?.cancel()
        monitor = nil
        terminals.closeAll()
        let connection = connection
        self.connection = nil
        state = .disconnected
        latest = nil
        history = []
        previousSample = nil
        // Disconnecting on purpose is not a problem to report, and ends any that were.
        alerts.reset()
        Task { await connection?.close() }
    }

    /// Delays between automatic reconnection attempts, in seconds.
    private static let reconnectDelays: [Double] = [2, 5, 10, 20, 30]

    private func connectionLost(generation: Int) {
        guard generation == self.generation, state == .connected else { return }
        monitor?.cancel()
        terminals.closeAll()
        connection = nil
        previousSample = nil
        let lost = "The connection to \(server.displayName) was lost."
        state = .failed(lost)
        alerts.connection(lost: true, server: server.displayName, settings: alertSettings()).forEach(onAlert)
        Task {
            // `connect()` bumps the generation itself, so track the one this loop last produced.
            var expected = generation
            for delay in Self.reconnectDelays {
                try? await Task.sleep(for: .seconds(delay))
                // Stop if the person connected, disconnected or edited the server meanwhile.
                guard expected == self.generation, case .failed = state else { return }
                state = .disconnected
                await connect()
                if state == .connected { return }
                // A host key question needs a person; anything else is worth another try.
                guard case .failed = state else { return }
                expected = self.generation
                state = .failed(lost + " Reconnecting…")
            }
            if expected == self.generation, case .failed = state {
                state = .failed(lost + " Rackside could not reconnect.")
            }
        }
    }

    private static func connectionFailureMessage(_ error: Error) -> String {
        if error is SSHConnectionError { return describe(error) }
        let text = "\(error)"
        if text.contains("allAuthenticationOptionsFailed") || text.contains("AuthenticationFailed") {
            return "Authentication failed. Check the username and the password or key."
        }
        if text.contains("connectTimeout") { return "The server did not respond. Check the host and port." }
        if text.contains("Connection refused") || text.contains("errno: 61") {
            return "The connection was refused. Check that SSH is running on that port."
        }
        if text.contains("unknown(host:") || text.contains("nodename nor servname") {
            return "The host name could not be resolved."
        }
        return "Could not connect: \(describe(error))"
    }

    // MARK: Stats

    private func startMonitoring(_ connection: SSHConnection, generation: Int) {
        monitor?.cancel()
        monitor = Task { [weak self] in
            while !Task.isCancelled {
                do {
                    let output = try await connection.output(RemoteCommands.stats)
                    self?.record(Parsers.stats(output), generation: generation)
                } catch {
                    if Task.isCancelled { return }
                    self?.statsError = describe(error)
                }
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    private func record(_ sample: StatsSample, generation: Int) {
        guard generation == self.generation else { return }
        let now = Date()
        statsError = nil
        latest = sample
        defer { previousSample = (sample, now) }
        guard let previous = previousSample, let cpu = sample.cpu.usage(since: previous.sample.cpu) else { return }

        let elapsed = max(0.001, now.timeIntervalSince(previous.date))
        func rate(_ current: UInt64, _ earlier: UInt64) -> Double {
            current >= earlier ? Double(current - earlier) / elapsed : 0
        }
        history.append(StatsPoint(
            id: nextPointID,
            date: now,
            cpuPercent: cpu,
            memoryPercent: sample.memoryUsedFraction * 100,
            receivedPerSecond: rate(sample.network.receivedBytes, previous.sample.network.receivedBytes),
            sentPerSecond: rate(sample.network.sentBytes, previous.sample.network.sentBytes)
        ))
        nextPointID += 1
        if history.count > 90 { history.removeFirst(history.count - 90) }

        alerts.observe(
            server: server.displayName, cpu: cpu, memory: sample.memoryUsedFraction * 100,
            disks: sample.disks, at: now, settings: alertSettings()
        ).forEach(onAlert)
    }
}

// MARK: - App model

@MainActor
@Observable
final class AppModel {
    private(set) var servers: [Server] = ServerFile.load()
    private var sessions: [UUID: ServerSession] = [:]
    let account = AccountStore()
    let updates = Updater()
    let alerts = AlertCenter()

    /// True while any server has a problem that has been reported and has not recovered.
    var hasAlert: Bool { sessions.values.contains { $0.hasAlert } }

    /// Whether another server fits within the account's limit.
    var canAddServer: Bool {
        guard let limit = account.serverLimit else { return true }
        return servers.count < limit
    }

    /// Servers past the limit stay in the list but cannot be connected to until the person signs in.
    func isLocked(_ server: Server) -> Bool {
        guard let limit = account.serverLimit, let index = servers.firstIndex(where: { $0.id == server.id }) else { return false }
        return index >= limit
    }

    /// Closes connections the limit no longer covers, after signing out.
    func enforceServerLimit() {
        for server in servers where isLocked(server) { sessions[server.id]?.disconnect() }
    }

    static let lockedMessage =
        "Rackside connects to \(AccountService.guestServerLimit) servers without an account. Sign in to use the rest."
    /// The selected server, remembered between launches.
    var selection: UUID? = LastSelection.load() {
        didSet { if selection != oldValue { LastSelection.save(selection) } }
    }

    /// Group names in use, for the editor's suggestions.
    var groups: [String] {
        Array(Set(servers.map(\.group).filter { !$0.isEmpty })).sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }

    func session(for server: Server) -> ServerSession {
        if let session = sessions[server.id] { return session }
        let session = ServerSession(server: server) { [weak self] id in
            self?.servers.first { $0.id == id }
        } isLocked: { [weak self] in
            self?.isLocked(server) ?? false
        } alertSettings: { [weak self] in
            self?.alerts.settings ?? AlertSettings()
        } onAlert: { [weak self] event in
            self?.alerts.post(event, for: server)
        } onConnected: { [weak self] in
            // The first connection is when watching starts, so that is when macOS is asked.
            guard let alerts = self?.alerts, alerts.settings.enabled, alerts.permitted == nil else { return }
            alerts.askPermission()
        }
        sessions[server.id] = session
        return session
    }

    var selectedSession: ServerSession? {
        guard let selection, let server = servers.first(where: { $0.id == selection }) else { return nil }
        return session(for: server)
    }

    /// Adds the server, or replaces the one with the same id.
    func save(_ server: Server) {
        if let index = servers.firstIndex(where: { $0.id == server.id }) {
            let addressChanged = servers[index].host != server.host
                || servers[index].port != server.port
                || servers[index].username != server.username
                || servers[index].auth != server.auth
                || servers[index].keyPath != server.keyPath
                || servers[index].jumpServerID != server.jumpServerID
            servers[index] = server
            if let session = sessions[server.id] {
                if addressChanged { session.disconnect() }
                session.update(server: server)
            }
        } else {
            servers.append(server)
        }
        ServerFile.save(servers)
        selection = server.id
    }

    func delete(_ server: Server) {
        sessions[server.id]?.disconnect()
        sessions[server.id] = nil
        servers.removeAll { $0.id == server.id }
        // Servers that went through the deleted one would otherwise point at nothing.
        for index in servers.indices where servers[index].jumpServerID == server.id {
            servers[index].jumpServerID = nil
            sessions[servers[index].id]?.update(server: servers[index])
        }
        Keychain.removeAll(for: server.id)
        ServerFile.save(servers)
        if selection == server.id { selection = nil }
    }

    func disconnectAll() {
        sessions.values.forEach { $0.disconnect() }
    }
}
