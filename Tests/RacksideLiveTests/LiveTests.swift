import RacksideCore
import Foundation
import Testing
@testable import Rackside

/// These run against dev/test-server:
///
///     ./dev/test-server/run.sh path/to/authorized_keys
///     RACKSIDE_LIVE=1 RACKSIDE_TEST_KEY=path/to/key RACKSIDE_TEST_ENCRYPTED_KEY=path/to/key swift test
enum Live {
    static let environment = ProcessInfo.processInfo.environment
    static let enabled = environment["RACKSIDE_LIVE"] == "1"
    static let host = environment["RACKSIDE_TEST_HOST"] ?? "127.0.0.1"
    static let port = Int(environment["RACKSIDE_TEST_PORT"] ?? "") ?? 2222
    static let key = environment["RACKSIDE_TEST_KEY"] ?? ""
    static let encryptedKey = environment["RACKSIDE_TEST_ENCRYPTED_KEY"] ?? ""
    static let encryptedKeyPassphrase = environment["RACKSIDE_TEST_PASSPHRASE"] ?? "secret pass"

    static func server(_ user: String, auth: AuthMethod, keyPath: String = "") -> Server {
        Server(name: "test", host: host, port: port, username: user, auth: auth, keyPath: keyPath)
    }

    /// The server's host key, learned the way the app does: from the first rejected connection.
    /// Fetched once: a rejected attempt stays open on the server until its login grace time ends,
    /// and sshd refuses new connections when too many are pending.
    static let hostKeyTask = Task { () throws -> String in
        do {
            let connection = try await SSHConnection.connect(
                to: server("root", auth: .privateKey, keyPath: key), password: nil, passphrase: nil, trustedHostKey: nil
            )
            await connection.close()
            throw SSHConnectionError.commandFailed("An unknown host key was accepted")
        } catch SSHConnectionError.unknownHost(let hostKey) {
            return hostKey
        }
    }

    static func hostKey() async throws -> String { try await hostKeyTask.value }

    static func connect(
        _ user: String, auth: AuthMethod = .privateKey, keyPath: String? = nil,
        password: String? = nil, passphrase: String? = nil
    ) async throws -> SSHConnection {
        try await SSHConnection.connect(
            to: server(user, auth: auth, keyPath: keyPath ?? key),
            password: password,
            passphrase: passphrase,
            trustedHostKey: try await hostKey()
        )
    }
}

@Suite(.enabled(if: Live.enabled), .serialized)
struct LiveTests {

    // MARK: Host keys and authentication

    @Test func unknownHostIsRejectedWithItsFingerprint() async throws {
        let hostKey = try await Live.hostKey()
        #expect(hostKey.hasPrefix("ssh-") || hostKey.hasPrefix("ecdsa-"))
        #expect(HostKeyFingerprint.sha256(hostKey).hasPrefix("SHA256:"))
    }

    @Test func changedHostKeyIsRejected() async throws {
        let other = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIGbmLbfRkYPUbZ3W6cR2OeC1Y6t4o0YqZk0c9bY8Rk3d"
        do {
            _ = try await SSHConnection.connect(
                to: Live.server("root", auth: .privateKey, keyPath: Live.key),
                password: nil, passphrase: nil, trustedHostKey: other
            )
        } catch SSHConnectionError.hostKeyChanged {
            // expected
        } catch {
            Issue.record("Expected hostKeyChanged, got \(error)")
        }
    }

    @Test func passwordLogin() async throws {
        let connection = try await Live.connect("dev", auth: .password, password: "rackside-dev")
        #expect(try await connection.output("whoami") == "dev\n")
        await connection.close()
    }

    @Test func wrongPasswordFails() async throws {
        await #expect(throws: (any Error).self) {
            _ = try await Live.connect("dev", auth: .password, password: "nope")
        }
    }

    @Test func encryptedKeyLogin() async throws {
        let connection = try await Live.connect(
            "root", keyPath: Live.encryptedKey, passphrase: Live.encryptedKeyPassphrase
        )
        #expect(try await connection.output("whoami") == "root\n")
        await connection.close()

        do {
            _ = try await Live.connect("root", keyPath: Live.encryptedKey, passphrase: "wrong")
            Issue.record("A wrong passphrase was accepted")
        } catch SSHConnectionError.wrongPassphrase {
            // expected
        }
    }

    // MARK: Commands

    @Test func commandResultCarriesOutputAndExitCode() async throws {
        let connection = try await Live.connect("root")
        let result = try await connection.run("echo out; echo err >&2; exit 3")
        #expect(result.stdout == "out\n")
        #expect(result.stderr == "err\n")
        #expect(result.exitCode == 3)
        #expect(result.failureMessage == "err")
        // Quoting survives the trip through the login shell.
        #expect(try await connection.output("printf '%s' \"it's \\\"fine\\\" $((1+1))\"") == "it's \"fine\" 2")
        await connection.close()
    }

    @Test func statsProcessesAndServicesParse() async throws {
        let connection = try await Live.connect("root")
        let sample = Parsers.stats(try await connection.output(RemoteCommands.stats))
        #expect(!sample.hostname.isEmpty)
        #expect(sample.os.contains("Ubuntu"))
        #expect(sample.cpuCount >= 1)
        #expect(sample.cpu.total > 0)
        #expect(sample.memoryTotalBytes > 0)
        #expect(sample.memoryUsedFraction > 0 && sample.memoryUsedFraction < 1)
        #expect(sample.load.count == 3)
        #expect(sample.uptimeSeconds > 0)

        let processes = Parsers.processes(try await connection.output(RemoteCommands.processes))
        #expect(processes.contains { $0.pid == 1 })
        #expect(processes.contains { $0.name == "sshd" || $0.command.contains("sshd") })

        let services = Parsers.services(try await connection.output(RemoteCommands.services))
        let ssh = try #require(services.first { $0.unit == "ssh.service" })
        #expect(ssh.isRunning)
        #expect(ssh.enablement == "enabled")

        let journal = try await connection.output(RemoteCommands.serviceLog(unit: "ssh.service"))
        #expect(journal.contains("sshd"))
        await connection.close()
    }

    @Test func serviceActionsChangeState() async throws {
        let connection = try await Live.connect("root")
        func cron() async throws -> SystemService {
            let services = Parsers.services(try await connection.output(RemoteCommands.services))
            return try #require(services.first { $0.unit == "cron.service" })
        }
        #expect(try await connection.runPrivileged(RemoteCommands.service(.stop, unit: "cron.service")).succeeded)
        #expect(try await !cron().isRunning)
        #expect(try await connection.runPrivileged(RemoteCommands.service(.start, unit: "cron.service")).succeeded)
        #expect(try await cron().isRunning)
        let missing = try await connection.runPrivileged(RemoteCommands.service(.start, unit: "no-such.service"))
        #expect(!missing.succeeded)
        #expect(missing.failureMessage.contains("not found"))
        await connection.close()
    }

    @Test func killStopsAProcess() async throws {
        let connection = try await Live.connect("root")
        let pid = try #require(Int(try await connection.output("sleep 600 >/dev/null 2>&1 & echo $!").trimmingCharacters(in: .whitespacesAndNewlines)))
        #expect(try await connection.run(RemoteCommands.kill(pid: pid, force: false)).succeeded)
        try await Task.sleep(for: .milliseconds(300))
        #expect(try await !connection.run("kill -0 \(pid)").succeeded)
        await connection.close()
    }

    // MARK: sudo

    @Test func sudoIsAnsweredWithTheLoginPassword() async throws {
        let connection = try await Live.connect("dev", auth: .password, password: "rackside-dev")
        let result = try await connection.runPrivileged("id -u; echo \"it's quoted\"")
        #expect(result.stdout == "0\nit's quoted\n")
        #expect(result.succeeded)
        // The exit status of the privileged command is passed through.
        #expect(try await connection.runPrivileged("exit 4").exitCode == 4)
        await connection.close()
    }

    @Test func sudoWithoutAPasswordIsReported() async throws {
        let connection = try await Live.connect("dev")
        do {
            _ = try await connection.runPrivileged("id -u")
            Issue.record("sudo should have needed a password")
        } catch SSHConnectionError.sudoNeedsPassword {
            // expected
        }
        await connection.close()
    }

    // MARK: Docker

    @Test func dockerListsThroughSudoWhenNeeded() async throws {
        let connection = try await Live.connect("dev", auth: .password, password: "rackside-dev")
        let direct = try await connection.run(RemoteCommands.dockerContainers)
        #expect(!direct.succeeded)
        #expect(direct.stderr.localizedCaseInsensitiveContains("permission denied"))

        let listed = try await connection.runPrivileged(RemoteCommands.dockerContainers)
        let containers = Parsers.containers(listed.stdout)
        let this = try #require(containers.first { $0.name == "rackside-test-server" })
        #expect(this.isRunning)

        let stats = Parsers.dockerStats(try await connection.runPrivileged(RemoteCommands.dockerStats).stdout)
        #expect(stats["rackside-test-server"]?.cpu.hasSuffix("%") == true)
        #expect(!Parsers.images(try await connection.runPrivileged(RemoteCommands.dockerImages).stdout).isEmpty)
        #expect(Parsers.networks(try await connection.runPrivileged(RemoteCommands.dockerNetworks).stdout).contains { $0.name == "bridge" })
        _ = Parsers.volumes(try await connection.runPrivileged(RemoteCommands.dockerVolumes).stdout)
        await connection.close()
    }

    // MARK: Files

    @Test func filesRoundTrip() async throws {
        let connection = try await Live.connect("dev")
        let home = try await connection.homeDirectory()
        #expect(home == "/home/dev")

        let folder = RemotePath.join(home, "rackside test \(UUID().uuidString.prefix(8))")
        try await connection.createDirectory(folder)
        let notes = RemotePath.join(folder, "notes.txt")
        let text = String(repeating: "héllo wörld\n", count: 9000) // > 100 KB, several SFTP packets
        try await connection.writeFile(notes, data: Data(text.utf8))

        var listing = try await connection.listDirectory(folder)
        #expect(listing.map(\.name) == ["notes.txt"])
        #expect(listing[0].size == UInt64(text.utf8.count))
        #expect(!listing[0].isDirectory)
        #expect(listing[0].permissionString.hasPrefix("rw-"))
        #expect(String(decoding: try await connection.readFile(notes, limit: 1_000_000), as: UTF8.self) == text)

        // Overwriting with shorter content truncates.
        try await connection.writeFile(notes, data: Data("short".utf8))
        #expect(try await connection.readFile(notes, limit: 1000) == Data("short".utf8))

        try await connection.rename(notes, to: RemotePath.join(folder, "renamed.txt"))

        // Upload a local tree, download it again, compare.
        let scratch = FileManager.default.temporaryDirectory.appendingPathComponent("rackside-\(UUID().uuidString)")
        let source = scratch.appendingPathComponent("tree")
        try FileManager.default.createDirectory(at: source.appendingPathComponent("sub"), withIntermediateDirectories: true)
        let blob = Data((0..<700_000).map { UInt8(truncatingIfNeeded: $0 &* 31) })
        try blob.write(to: source.appendingPathComponent("blob.bin"))
        try Data("nested".utf8).write(to: source.appendingPathComponent("sub/inner.txt"))
        try Data().write(to: source.appendingPathComponent("empty"))
        defer { try? FileManager.default.removeItem(at: scratch) }

        try await connection.upload(source, into: folder) { _ in }
        listing = try await connection.listDirectory(folder)
        #expect(Set(listing.map(\.name)) == ["renamed.txt", "tree"])
        let tree = try #require(listing.first { $0.name == "tree" })
        #expect(tree.isDirectory)

        let downloads = scratch.appendingPathComponent("down")
        try FileManager.default.createDirectory(at: downloads, withIntermediateDirectories: true)
        try await connection.download(tree, into: downloads) { _ in }
        #expect(try Data(contentsOf: downloads.appendingPathComponent("tree/blob.bin")) == blob)
        #expect(try Data(contentsOf: downloads.appendingPathComponent("tree/sub/inner.txt")) == Data("nested".utf8))
        #expect(try Data(contentsOf: downloads.appendingPathComponent("tree/empty")).isEmpty)

        // Deleting a folder removes everything inside it.
        let parent = try await connection.listDirectory(home)
        try await connection.delete(try #require(parent.first { $0.path == folder }))
        #expect(try await !connection.listDirectory(home).contains { $0.path == folder })

        // Errors from the server are readable.
        do {
            _ = try await connection.listDirectory("/root")
            Issue.record("Listing /root as dev should fail")
        } catch {
            #expect(describe(error).localizedCaseInsensitiveContains("permission denied"))
        }
        await connection.close()
    }

    // MARK: Terminal

    @Test func shellRunsCommandsAndExits() async throws {
        let connection = try await Live.connect("dev")
        let (input, continuation) = AsyncStream<TerminalInput>.makeStream()
        let collected = Collected()
        let shell = Task {
            try? await connection.runShell(cols: 100, rows: 30, input: input) { bytes in
                collected.append(bytes)
            }
        }
        try await Task.sleep(for: .seconds(1))
        continuation.yield(.resize(cols: 132, rows: 40))
        continuation.yield(.data(Array("echo marker-$((6*7)); stty size\n".utf8)))
        try await Task.sleep(for: .seconds(1))
        continuation.yield(.data(Array("exit\n".utf8)))

        // The shell exiting must end the session on its own.
        let finished = await withTaskGroup(of: Bool.self) { group in
            group.addTask { await shell.value; return true }
            group.addTask { try? await Task.sleep(for: .seconds(5)); return false }
            let first = await group.next()!
            group.cancelAll()
            return first
        }
        #expect(finished)
        shell.cancel()
        let text = collected.text
        #expect(text.contains("marker-42"))
        #expect(text.contains("40 132"))
        await connection.close()
    }
}

final class Collected: @unchecked Sendable {
    private let lock = NSLock()
    private var bytes: [UInt8] = []
    func append(_ new: [UInt8]) { lock.withLock { bytes += new } }
    var text: String { lock.withLock { String(decoding: bytes, as: UTF8.self) } }
}

/// The app-level flow: first connection asks to trust the host, then stats start flowing.
/// Needs RACKSIDE_DATA_DIR so the trusted host key is written to a throwaway folder.
@Suite(.enabled(if: Live.enabled && Live.environment["RACKSIDE_DATA_DIR"] != nil), .serialized)
@MainActor
struct SessionTests {
    @Test func trustThenConnectThenMonitor() async throws {
        try? FileManager.default.removeItem(at: AppPaths.knownHosts)
        let session = ServerSession(server: Live.server("root", auth: .privateKey, keyPath: Live.key))
        #expect(session.state == .disconnected)

        await session.connect()
        guard case .untrustedHost(let hostKey, let changed) = session.state else {
            Issue.record("Expected a host key prompt, got \(session.state)")
            return
        }
        #expect(!changed)

        await session.trustHostAndConnect(hostKey: hostKey)
        #expect(session.state == .connected)
        #expect(KnownHosts.hostKey(for: session.server) == hostKey)

        // Two samples are needed before CPU usage and network rates exist.
        for _ in 0..<40 where session.history.isEmpty {
            try await Task.sleep(for: .milliseconds(250))
        }
        let point = try #require(session.history.last)
        #expect((0...100).contains(point.cpuPercent))
        #expect(point.memoryPercent > 0)
        #expect(session.latest?.hostname.isEmpty == false)
        #expect(session.statsError == nil)

        session.disconnect()
        #expect(session.state == .disconnected)
        #expect(session.history.isEmpty)

        // A second connection goes straight through, and a different key is flagged as changed.
        await session.connect()
        #expect(session.state == .connected)
        session.disconnect()

        KnownHosts.trust("ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIGbmLbfRkYPUbZ3W6cR2OeC1Y6t4o0YqZk0c9bY8Rk3d", for: session.server)
        await session.connect()
        guard case .untrustedHost(_, true) = session.state else {
            Issue.record("Expected a changed-host-key warning, got \(session.state)")
            return
        }
    }

    @Test func failuresAreExplained() async throws {
        let unreachable = ServerSession(server: Server(host: "127.0.0.1", port: 1, username: "root", auth: .password))
        await unreachable.connect()
        guard case .failed(let message) = unreachable.state else {
            Issue.record("Expected a failure, got \(unreachable.state)")
            return
        }
        #expect(message.contains("refused"))

        let noKey = ServerSession(server: Live.server("root", auth: .privateKey, keyPath: "/nonexistent/key"))
        await noKey.connect()
        #expect(noKey.state == .failed("The private key at /nonexistent/key could not be read."))
    }
}

/// The administration screens' commands, run for real: ports, logs, cron, users, packages, containers.
@Suite(.enabled(if: Live.enabled), .serialized)
struct AdminLiveTests {
    @Test func portsAndConnections() async throws {
        let connection = try await Live.connect("root")
        let listening = Parsers.sockets(try await connection.output(RemoteCommands.listeningPorts))
        let ssh = try #require(listening.first { $0.localPort == "22" && $0.proto == "tcp" })
        #expect(ssh.process == "sshd")
        #expect(ssh.pid != nil)
        #expect(ssh.isPublic)

        let open = Parsers.sockets(try await connection.output(RemoteCommands.connections))
        #expect(open.contains { $0.localPort == "22" && $0.state == "ESTAB" })
        await connection.close()

        // Without root the list still loads; other users' process names are just hidden.
        let dev = try await Live.connect("dev")
        let result = try await dev.runElevatedIfPossible(RemoteCommands.listeningPorts)
        #expect(Parsers.sockets(result.stdout).contains { $0.localPort == "22" })
        await dev.close()
    }

    @Test func journalAndLogFiles() async throws {
        let connection = try await Live.connect("root")
        _ = try await connection.output("logger -t rackside-test -p user.err 'marker entry'")
        let entries = Parsers.journal(try await connection.output(RemoteCommands.journal(lines: 200, priority: .all, unit: nil)))
        let marker = try #require(entries.last { $0.source == "rackside-test" })
        #expect(marker.message == "marker entry")
        #expect(marker.priority == 3)
        let date = try #require(marker.date)
        #expect(abs(date.timeIntervalSinceNow) < 120)

        let errors = Parsers.journal(try await connection.output(RemoteCommands.journal(lines: 200, priority: .error, unit: nil)))
        #expect(errors.contains { $0.source == "rackside-test" })
        #expect(errors.allSatisfy { $0.priority <= 3 })

        let files = try await connection.output(RemoteCommands.logFiles).split(separator: "\n").map(String.init)
        let file = try #require(files.first)
        #expect(file.hasPrefix("/var/log/"))
        _ = Parsers.plainLog(try await connection.output(RemoteCommands.tail(file: file, lines: 20)))
        await connection.close()
    }

    @Test func cronJobsRoundTrip() async throws {
        let connection = try await Live.connect("dev", auth: .password, password: "rackside-dev")
        func install(_ crontab: Crontab, user: String?) async throws {
            let file = try await connection.temporaryPath()
            try await connection.writeFile(file, data: Data(crontab.text.utf8), permissions: 0o600)
            let command = RemoteCommands.installCrontab(file: file, user: user)
            let result = user == nil ? try await connection.run(command) : try await connection.runPrivileged(command)
            await connection.removeFile(file)
            #expect(result.succeeded, "\(result.failureMessage)")
        }
        func read(user: String?) async throws -> Crontab {
            let command = RemoteCommands.readCrontab(user: user)
            return Crontab(text: user == nil ? try await connection.output(command) : try await connection.privilegedOutput(command))
        }

        // The login user's own crontab: starts empty, survives add / disable / remove.
        #expect(try await read(user: nil).jobs.isEmpty)
        var crontab = Crontab(text: "# managed by hand\nMAILTO=\"\"\n")
        crontab.add(schedule: "*/10 * * * *", command: "echo \"it's $HOME\" > /dev/null 2>&1")
        crontab.add(schedule: "@reboot", command: "/bin/true")
        try await install(crontab, user: nil)

        var loaded = try await read(user: nil)
        #expect(loaded == crontab)
        #expect(loaded.jobs.map(\.schedule) == ["*/10 * * * *", "@reboot"])
        let first = loaded.jobs[0]
        loaded.update(first.id, schedule: first.schedule, command: first.command, enabled: false)
        try await install(loaded, user: nil)
        #expect(try await read(user: nil).jobs.map(\.enabled) == [false, true])
        // cron itself must see only the enabled job.
        #expect(try await connection.output("crontab -l | grep -vc '^#'").trimmingCharacters(in: .whitespacesAndNewlines) == "2")

        // The temporary file is private and gone afterwards.
        #expect(try await connection.output("ls -A ~ | grep -c rackside || true").trimmingCharacters(in: .whitespacesAndNewlines) == "0")

        // root's crontab through sudo.
        var root = try await read(user: "root")
        root.add(schedule: "0 4 * * *", command: "/bin/true")
        try await install(root, user: "root")
        #expect(try await read(user: "root").jobs.contains { $0.schedule == "0 4 * * *" })

        try await install(Crontab(text: ""), user: nil)
        try await install(Crontab(text: ""), user: "root")
        #expect(try await read(user: nil).jobs.isEmpty)
        await connection.close()
    }

    @Test func usersAndGroupsLifecycle() async throws {
        let connection = try await Live.connect("root")
        let name = "rk\(UUID().uuidString.prefix(6).lowercased())"
        func accounts() async throws -> Accounts {
            var accounts = Parsers.accounts(try await connection.output(RemoteCommands.accounts))
            let locked = Parsers.passwordStatus(try await connection.privilegedOutput(RemoteCommands.passwordStatus))
            for index in accounts.users.indices { accounts.users[index].locked = locked[accounts.users[index].name] }
            return accounts
        }
        func setPassword(_ password: String) async throws {
            let file = try await connection.temporaryPath()
            try await connection.writeFile(file, data: Data("\(name):\(password)\n".utf8), permissions: 0o600)
            #expect(try await connection.output("stat -c %a \(shellQuote(file))") == "600\n")
            _ = try await connection.privilegedOutput(RemoteCommands.setPassword(file: file))
            #expect(try await !connection.run("test -e \(shellQuote(file))").succeeded)
        }

        let before = try await accounts()
        #expect(before.users.contains { $0.name == "dev" && $0.isAdmin })
        #expect(before.shells.contains("/bin/bash"))

        _ = try await connection.privilegedOutput(RemoteCommands.createGroup(name: "\(name)grp"))
        _ = try await connection.privilegedOutput(RemoteCommands.createUser(
            name: name, fullName: "Rack O'Side", shell: "/bin/bash", createHome: true, admin: true
        ))
        try await setPassword("first pass'word\"$x")

        var user = try #require(try await accounts().users.first { $0.name == name })
        #expect(user.fullName == "Rack O'Side")
        #expect(user.isAdmin)
        #expect(user.locked == false)
        #expect(user.home == "/home/\(name)")

        // The password really works: log in with it and use it for sudo.
        let asUser = try await SSHConnection.connect(
            to: Live.server(name, auth: .password), password: "first pass'word\"$x", passphrase: nil,
            trustedHostKey: try await Live.hostKey()
        )
        #expect(try await asUser.runPrivileged("id -u").stdout == "0\n")
        await asUser.close()

        _ = try await connection.privilegedOutput(RemoteCommands.updateUser(
            name: name, fullName: "Renamed", shell: "/bin/sh", groups: ["\(name)grp"]
        ))
        _ = try await connection.privilegedOutput(RemoteCommands.setLocked(true, user: name))
        user = try #require(try await accounts().users.first { $0.name == name })
        #expect(user.fullName == "Renamed")
        #expect(user.shell == "/bin/sh")
        #expect(user.groups == [name, "\(name)grp"])
        #expect(!user.isAdmin)
        #expect(user.locked == true)

        _ = try await connection.privilegedOutput(RemoteCommands.deleteUser(name: name, removeHome: true))
        _ = try await connection.privilegedOutput(RemoteCommands.deleteGroup(name: "\(name)grp"))
        let after = try await accounts()
        #expect(!after.users.contains { $0.name == name })
        #expect(!after.groups.contains { $0.name == "\(name)grp" })
        #expect(try await !connection.run("test -e /home/\(name)").succeeded)
        await connection.close()
    }

    @Test func wrongSudoPasswordDoesNotHang() async throws {
        // Log in with a key so the stored "sudo password" can differ from the account's real one.
        let connection = try await SSHConnection.connect(
            to: Live.server("dev", auth: .password), password: "rackside-dev", passphrase: nil,
            trustedHostKey: try await Live.hostKey()
        )
        // Change the account password behind the connection's back, then put it back.
        let root = try await Live.connect("root")
        _ = try await root.output("echo 'dev:changed-pass' | chpasswd")
        do {
            _ = try await connection.runPrivileged("id -u")
            Issue.record("sudo accepted a stale password")
        } catch SSHConnectionError.sudoRejectedPassword {
            // expected, and promptly
        }
        _ = try await root.output("echo 'dev:rackside-dev' | chpasswd; faillock --user dev --reset 2>/dev/null || true")
        await root.close()
        await connection.close()
    }

    @Test func packagesListInstallAndRemove() async throws {
        let connection = try await Live.connect("root")
        #expect(try await connection.run(PackageManager.detect).succeeded)
        let installed = Parsers.packages(try await connection.output(PackageManager.apt.list))
        #expect(installed.count > 100)
        let ssh = try #require(installed.first { $0.name == "openssh-server" })
        #expect(!ssh.version.isEmpty)
        #expect(!ssh.summary.isEmpty)

        #expect(try await connection.runPrivileged(PackageManager.apt.refresh).succeeded)
        let found = Parsers.packageSearch(try await connection.output(PackageManager.apt.search("tree")), query: "tree")
        #expect(found.first?.name == "tree")
        #expect(found.count <= 100)

        let install = try await connection.runPrivileged(PackageManager.apt.install("tree"))
        #expect(install.succeeded, "\(install.failureMessage)")
        #expect(Parsers.packages(try await connection.output(PackageManager.apt.list)).contains { $0.name == "tree" })
        #expect(try await connection.runPrivileged(PackageManager.apt.remove("tree")).succeeded)
        #expect(!Parsers.packages(try await connection.output(PackageManager.apt.list)).contains { $0.name == "tree" })

        let missing = try await connection.runPrivileged(PackageManager.apt.install("no-such-package-xyz"))
        #expect(!missing.succeeded)
        #expect(missing.failureMessage.contains("Unable to locate package"))
        await connection.close()
    }

    @Test func containerIsCreatedFromASpec() async throws {
        let connection = try await Live.connect("root")
        let name = "rackside-probe-\(UUID().uuidString.prefix(6).lowercased())"
        var spec = ContainerSpec()
        spec.image = "ubuntu:24.04"
        spec.name = name
        spec.environment = ["GREETING=it's fine"]
        spec.restartPolicy = "no"
        spec.command = "sh -c 'echo \"$GREETING\"; sleep 30'"
        let started = try await connection.run(spec.runCommand + " 2>&1")
        #expect(started.succeeded, "\(started.stdout)")

        let container = try #require(Parsers.containers(try await connection.output(RemoteCommands.dockerContainers)).first { $0.name == name })
        #expect(container.isRunning)
        #expect(try await connection.output(RemoteCommands.containerLogs(id: container.id)).contains("it's fine"))
        #expect(try await connection.run(RemoteCommands.container(.stop, id: container.id) + " -t 1").succeeded)
        #expect(try await connection.run(RemoteCommands.container(.remove, id: container.id)).succeeded)
        #expect(!Parsers.containers(try await connection.output(RemoteCommands.dockerContainers)).contains { $0.name == name })
        await connection.close()
    }

    @Test func permissionsSurviveATransfer() async throws {
        let connection = try await Live.connect("dev")
        let scratch = FileManager.default.temporaryDirectory.appendingPathComponent("rackside-\(UUID().uuidString)")
        let tree = scratch.appendingPathComponent("perm tree")
        try FileManager.default.createDirectory(at: tree, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: scratch) }
        let script = tree.appendingPathComponent("run.sh")
        let secret = tree.appendingPathComponent("secret")
        try Data("#!/bin/sh\n".utf8).write(to: script)
        try Data("x".utf8).write(to: secret)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: script.path)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: secret.path)

        let home = try await connection.homeDirectory()
        try await connection.upload(tree, into: home) { _ in }
        let remote = RemotePath.join(home, "perm tree")
        #expect(try await connection.output("stat -c '%a %n' \(shellQuote(remote))/* | sort")
            == "600 \(remote)/secret\n755 \(remote)/run.sh\n")

        let down = scratch.appendingPathComponent("down")
        try FileManager.default.createDirectory(at: down, withIntermediateDirectories: true)
        let listing = try await connection.listDirectory(home)
        try await connection.download(try #require(listing.first { $0.name == "perm tree" }), into: down) { _ in }
        func mode(_ path: String) throws -> Int {
            (try FileManager.default.attributesOfItem(atPath: down.appendingPathComponent(path).path)[.posixPermissions] as? NSNumber)?.intValue ?? 0
        }
        #expect(try mode("perm tree/run.sh") == 0o755)
        #expect(try mode("perm tree/secret") == 0o600)
        try await connection.delete(try #require(listing.first { $0.name == "perm tree" }))
        await connection.close()
    }
}
