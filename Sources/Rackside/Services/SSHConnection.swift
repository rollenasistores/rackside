import RacksideCore
import Citadel
import CryptoKit
import Foundation
import NIOCore
import NIOSSH

struct CommandResult: Sendable {
    var stdout: String
    var stderr: String
    var exitCode: Int

    var succeeded: Bool { exitCode == 0 }
    /// What to show a person when the command failed.
    var failureMessage: String {
        let text = stderr.isEmpty ? stdout : stderr
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "The command exited with status \(exitCode)." : trimmed
    }
}

enum SSHConnectionError: LocalizedError {
    /// The server presented a key we have never seen. `hostKey` is its OpenSSH public key string.
    case unknownHost(hostKey: String)
    /// The server presented a different key than the one trusted earlier.
    case hostKeyChanged(hostKey: String)
    case noKeyFound
    case keyUnreadable(path: String)
    case unsupportedKey(String)
    case wrongPassphrase
    case agentKeysRejected(Int)
    case sudoNeedsPassword
    case sudoRejectedPassword
    case jumpHost(String)
    case commandFailed(String)

    var errorDescription: String? {
        switch self {
        case .unknownHost: "The server's host key has not been trusted yet."
        case .hostKeyChanged: "The server's host key has changed since you last connected."
        case .noKeyFound: "No private key was found. Choose a key file, or create one with ssh-keygen -t ed25519."
        case .keyUnreadable(let path): "The private key at \(path) could not be read."
        case .unsupportedKey(let detail): detail
        case .wrongPassphrase: "The private key could not be decrypted. Check the passphrase."
        case .agentKeysRejected(let count):
            count == 1
                ? "The server did not accept the key in your SSH agent."
                : "The server did not accept any of the \(count) keys tried from your SSH agent."
        case .sudoNeedsPassword:
            "This needs administrator rights, and sudo asked for a password. Connect as root, allow passwordless sudo for this user, or use password authentication so Rackside can answer sudo."
        case .sudoRejectedPassword: "sudo did not accept this account's password."
        case .jumpHost(let message): message
        case .commandFailed(let message): message
        }
    }
}

enum HostKeyFingerprint {
    /// The `SHA256:…` fingerprint that `ssh-keygen -lf` prints, from an OpenSSH public key string.
    static func sha256(_ openSSHKey: String) -> String {
        let parts = openSSHKey.split(separator: " ")
        guard parts.count >= 2, let blob = Data(base64Encoded: String(parts[1])) else { return openSSHKey }
        let digest = Data(SHA256.hash(data: blob)).base64EncodedString()
        return "SHA256:" + digest.trimmingCharacters(in: CharacterSet(charactersIn: "="))
    }
}

/// Accepts only the key trusted earlier, and remembers what the server presented.
private final class HostKeyChecker: NIOSSHClientServerAuthenticationDelegate, @unchecked Sendable {
    private let trusted: String?
    private let lock = NSLock()
    private var presentedKey: String?

    init(trusted: String?) { self.trusted = trusted }

    var presented: String? { lock.withLock { presentedKey } }

    func validateHostKey(hostKey: NIOSSHPublicKey, validationCompletePromise: EventLoopPromise<Void>) {
        let presented = String(openSSHPublicKey: hostKey)
        lock.withLock { presentedKey = presented }
        if let trusted, trusted == presented {
            validationCompletePromise.succeed(())
        } else {
            validationCompletePromise.fail(HostKeyRejected())
        }
    }
}

private struct HostKeyRejected: Error {}

enum TerminalInput: Sendable {
    case data([UInt8])
    case resize(cols: Int, rows: Int)
}

/// One authenticated SSH connection. Commands, SFTP and terminals all share it as separate channels.
final class SSHConnection: @unchecked Sendable {
    let server: Server
    private let client: SSHClient
    /// Used to answer `sudo` when the login user is not root. Only set for password authentication.
    private let sudoPassword: String?
    private let sftpLock = NSLock()
    private var sftpTask: Task<SFTPClient, Error>?

    /// The connection to the jump host this one is tunnelled through, kept open for as long as this one is.
    private let jump: SSHConnection?

    private init(server: Server, client: SSHClient, sudoPassword: String?, jump: SSHConnection?) {
        self.server = server
        self.client = client
        self.sudoPassword = sudoPassword
        self.jump = jump
    }

    // MARK: Connecting

    static func connect(
        to server: Server,
        password: String?,
        passphrase: String?,
        trustedHostKey: String?,
        through jump: SSHConnection? = nil
    ) async throws -> SSHConnection {
        // An agent can hold several keys. Each is tried on its own connection.
        let methods = server.auth == .agent
            ? try AgentAuthentication.methods(for: server)
            : [try authenticationMethod(for: server, password: password, passphrase: passphrase)]
        var checker = HostKeyChecker(trusted: trustedHostKey)
        do {
            var opened: SSHClient?
            for (index, authentication) in methods.enumerated() {
                checker = HostKeyChecker(trusted: trustedHostKey)
                do {
                    if let jump {
                        // The jump host opens a TCP channel to the target; the SSH session inside it is end to end.
                        opened = try await jump.client.jump(to: SSHClientSettings(
                            host: server.host,
                            port: server.port,
                            authenticationMethod: { authentication },
                            hostKeyValidator: .custom(checker)
                        ))
                    } else {
                        opened = try await SSHClient.connect(
                            host: server.host,
                            port: server.port,
                            authenticationMethod: authentication,
                            hostKeyValidator: .custom(checker),
                            reconnect: .never,
                            connectTimeout: .seconds(15)
                        )
                    }
                    break
                } catch SSHClientError.allAuthenticationOptionsFailed where server.auth == .agent {
                    // This key was refused; the next one may not be.
                    if index == methods.count - 1 { throw SSHConnectionError.agentKeysRejected(methods.count) }
                }
            }
            guard let client = opened else { throw SSHConnectionError.agentKeysRejected(methods.count) }
            return SSHConnection(
                server: server,
                client: client,
                sudoPassword: server.auth == .password ? password : nil,
                jump: jump
            )
        } catch {
            // Nothing else uses the tunnel if the target could not be reached.
            await jump?.close()
            // A rejected host key surfaces as a generic handshake failure; report what really happened.
            if let presented = checker.presented, presented != trustedHostKey {
                throw trustedHostKey == nil
                    ? SSHConnectionError.unknownHost(hostKey: presented)
                    : SSHConnectionError.hostKeyChanged(hostKey: presented)
            }
            throw error
        }
    }

    static let defaultKeyPaths = ["~/.ssh/id_ed25519", "~/.ssh/id_rsa"]

    private static func authenticationMethod(
        for server: Server,
        password: String?,
        passphrase: String?
    ) throws -> SSHAuthenticationMethod {
        switch server.auth {
        case .password:
            return .passwordBased(username: server.username, password: password ?? "")

        case .agent:
            // Handled before this is called: an agent offers several keys, not one.
            throw SSHAgentError.unavailable

        case .privateKey:
            let candidates = server.keyPath.isEmpty ? defaultKeyPaths : [server.keyPath]
            let expanded = candidates.map { NSString(string: $0).expandingTildeInPath }
            guard let path = expanded.first(where: { FileManager.default.fileExists(atPath: $0) }) else {
                if server.keyPath.isEmpty { throw SSHConnectionError.noKeyFound }
                throw SSHConnectionError.keyUnreadable(path: server.keyPath)
            }
            guard let text = try? String(contentsOfFile: path, encoding: .utf8) else {
                throw SSHConnectionError.keyUnreadable(path: path)
            }
            let keyType: SSHKeyType
            do {
                keyType = try SSHKeyDetection.detectPrivateKeyType(from: text)
            } catch {
                throw SSHConnectionError.unsupportedKey(
                    "This key is not in OpenSSH format. Convert it with: ssh-keygen -p -f \(path)"
                )
            }
            let decryptionKey = (passphrase?.isEmpty == false) ? Data(passphrase!.utf8) : nil
            do {
                if keyType == .ed25519 {
                    return .ed25519(
                        username: server.username,
                        privateKey: try .init(sshEd25519: text, decryptionKey: decryptionKey)
                    )
                }
                if keyType == .rsa {
                    return .rsa(
                        username: server.username,
                        privateKey: try .init(sshRsa: text, decryptionKey: decryptionKey)
                    )
                }
                switch try OpenSSHECDSAKey.parse(text, passphrase: passphrase) {
                case .p256(let key): return .p256(username: server.username, privateKey: key)
                case .p384(let key): return .p384(username: server.username, privateKey: key)
                case .p521(let key): return .p521(username: server.username, privateKey: key)
                }
            } catch OpenSSHECDSAKey.ParseError.unsupportedCipher(let cipher) {
                throw SSHConnectionError.unsupportedKey(
                    "This key is encrypted with \(cipher), which is not supported. Re-encrypt it with: ssh-keygen -p -f \(path)"
                )
            } catch OpenSSHECDSAKey.ParseError.malformed, OpenSSHECDSAKey.ParseError.notECDSA {
                throw SSHConnectionError.unsupportedKey("The private key at \(path) could not be understood.")
            } catch {
                throw SSHConnectionError.wrongPassphrase
            }
        }
    }

    var isConnected: Bool { client.isConnected }

    func onDisconnect(_ handler: @escaping @Sendable () -> Void) {
        client.onDisconnect(perform: handler)
    }

    func close() async {
        sftpLock.withLock { sftpTask }?.cancel()
        try? await client.close()
        await jump?.close()
    }

    // MARK: Commands

    /// Runs a POSIX shell script on the server and returns everything it printed.
    /// A non-zero exit status is reported in the result, not thrown.
    func run(_ script: String) async throws -> CommandResult {
        // sshd hands the command to the user's login shell, which may not be POSIX (fish, nushell).
        let command = "sh -c " + shellQuote(script)
        var stdout = ByteBuffer()
        var stderr = ByteBuffer()
        var exitCode = 0
        do {
            for try await chunk in try await client.executeCommandStream(command) {
                switch chunk {
                case .stdout(let buffer): stdout.writeImmutableBuffer(buffer)
                case .stderr(let buffer): stderr.writeImmutableBuffer(buffer)
                }
            }
        } catch let failure as SSHClient.CommandFailed {
            exitCode = failure.exitCode
        }
        return CommandResult(stdout: String(buffer: stdout), stderr: String(buffer: stderr), exitCode: exitCode)
    }

    /// Runs a script and returns its standard output, throwing when it fails.
    func output(_ script: String) async throws -> String {
        let result = try await run(script)
        guard result.succeeded else { throw SSHConnectionError.commandFailed(result.failureMessage) }
        return result.stdout
    }

    /// Runs a script as root: directly when logged in as root, otherwise through sudo.
    func runPrivileged(_ script: String) async throws -> CommandResult {
        if server.isRoot { return try await run(script) }

        let quoted = shellQuote(script)
        let result = try await run("sudo -n sh -c \(quoted)")
        let needsPassword = !result.succeeded
            && (result.stderr.contains("password is required") || result.stderr.contains("terminal is required"))
        guard needsPassword else { return result }
        guard let sudoPassword else { throw SSHConnectionError.sudoNeedsPassword }
        // LC_ALL=C keeps sudo's messages in English so a rejected password can be recognised.
        return try await run("LC_ALL=C sudo -S -p '' sh -c \(quoted)", standardInput: sudoPassword + "\n")
    }

    /// Like `run`, but writes `standardInput` to the command first. The password for sudo travels
    /// this way so it never appears in a process list.
    private func run(_ script: String, standardInput: String) async throws -> CommandResult {
        let command = "sh -c " + shellQuote(script)
        var stdout = ByteBuffer()
        var stderr = ByteBuffer()
        var exitCode = 0
        var finished = false
        do {
            try await client.withExec(command) { inbound, outbound in
                try await outbound.write(ByteBuffer(string: standardInput))
                do {
                    for try await chunk in inbound {
                        switch chunk {
                        case .stdout(let buffer):
                            stdout.writeImmutableBuffer(buffer)
                        case .stderr(let buffer):
                            stderr.writeImmutableBuffer(buffer)
                            // After a wrong password sudo asks again and would wait on input forever.
                            if String(buffer: buffer).contains("Sorry, try again") {
                                throw SSHConnectionError.sudoRejectedPassword
                            }
                        }
                    }
                } catch let failure as SSHClient.CommandFailed {
                    exitCode = failure.exitCode
                }
                finished = true
            }
        } catch {
            // Closing a channel the server already closed throws; the result is still complete.
            if !finished { throw error }
        }
        return CommandResult(stdout: String(buffer: stdout), stderr: String(buffer: stderr), exitCode: exitCode)
    }

    /// Runs as root when that is possible, and as the login user when sudo cannot be used.
    /// For reading things that show more to root (logs, socket owners) but still work without.
    func runElevatedIfPossible(_ script: String) async throws -> CommandResult {
        do {
            return try await runPrivileged(script)
        } catch SSHConnectionError.sudoNeedsPassword {
            return try await run(script)
        }
    }

    /// Runs a script as root and returns its standard output, throwing when it fails.
    func privilegedOutput(_ script: String) async throws -> String {
        let result = try await runPrivileged(script)
        guard result.succeeded else { throw SSHConnectionError.commandFailed(result.failureMessage) }
        return result.stdout
    }

    // MARK: Terminal

    /// Opens an interactive shell. Returns when the shell exits or `input` finishes.
    func runShell(
        cols: Int,
        rows: Int,
        input: AsyncStream<TerminalInput>,
        onOutput: @escaping @Sendable ([UInt8]) -> Void
    ) async throws {
        let request = SSHChannelRequestEvent.PseudoTerminalRequest(
            wantReply: true,
            term: "xterm-256color",
            terminalCharacterWidth: cols,
            terminalRowHeight: rows,
            terminalPixelWidth: 0,
            terminalPixelHeight: 0,
            terminalModes: SSHTerminalModes([:])
        )
        try await client.withPTY(request) { inbound, outbound in
            try await withThrowingTaskGroup(of: Void.self) { group in
                group.addTask {
                    for try await chunk in inbound {
                        switch chunk {
                        case .stdout(let buffer), .stderr(let buffer):
                            onOutput(Array(buffer.readableBytesView))
                        }
                    }
                }
                group.addTask {
                    for await event in input {
                        switch event {
                        case .data(let bytes):
                            try await outbound.write(ByteBuffer(bytes: bytes))
                        case .resize(let cols, let rows):
                            try await outbound.changeSize(cols: cols, rows: rows, pixelWidth: 0, pixelHeight: 0)
                        }
                    }
                }
                // Whichever side ends first (shell exit, or the tab closing) ends the session.
                defer { group.cancelAll() }
                try await group.next()
            }
        }
    }

    // MARK: SFTP

    private func sftp() async throws -> SFTPClient {
        let task = sftpLock.withLock {
            if let sftpTask { return sftpTask }
            let task = Task { [client] in try await client.openSFTP() }
            sftpTask = task
            return task
        }
        do {
            let sftp = try await task.value
            if sftp.isActive { return sftp }
        } catch {}
        // The channel failed to open or has died; open a fresh one.
        let replacement = Task { [client] in try await client.openSFTP() }
        sftpLock.withLock { sftpTask = replacement }
        return try await replacement.value
    }

    func homeDirectory() async throws -> String {
        try await sftp().getRealPath(atPath: ".")
    }

    func listDirectory(_ path: String) async throws -> [RemoteFile] {
        let listing = try await sftp().listDirectory(atPath: path)
        return listing.flatMap(\.components).compactMap { component in
            guard component.filename != ".", component.filename != ".." else { return nil }
            return RemoteFile(directory: path, component: component)
        }
    }

    func createDirectory(_ path: String) async throws {
        try await sftp().createDirectory(atPath: path)
    }

    func rename(_ path: String, to newPath: String) async throws {
        try await sftp().rename(at: path, to: newPath)
    }

    func delete(_ file: RemoteFile) async throws {
        if file.isDirectory {
            // SFTP can only remove empty directories; let the server do the recursion.
            _ = try await output("rm -rf -- \(shellQuote(file.path))")
        } else {
            try await sftp().remove(at: file.path)
        }
    }

    private static let chunkSize = 64_000

    func readFile(_ path: String, limit: Int) async throws -> Data {
        let file = try await sftp().openFile(filePath: path, flags: .read)
        defer { Task { try? await file.close() } }
        var data = Data()
        while data.count <= limit {
            let chunk = try await file.read(from: UInt64(data.count), length: UInt32(Self.chunkSize))
            if chunk.readableBytes == 0 { break }
            data.append(contentsOf: chunk.readableBytesView)
        }
        return data
    }

    /// Writes a whole file. `permissions` (e.g. 0o600) apply when the file is created.
    func writeFile(_ path: String, data: Data, permissions: UInt32? = nil) async throws {
        var attributes = SFTPFileAttributes.none
        attributes.permissions = permissions
        let file = try await sftp().openFile(filePath: path, flags: [.write, .create, .truncate], attributes: attributes)
        do {
            try await file.write(ByteBuffer(bytes: data))
            try await file.close()
        } catch {
            try? await file.close()
            throw error
        }
    }

    /// A path in the login user's home for a short-lived file only that user can read.
    func temporaryPath() async throws -> String {
        RemotePath.join(try await homeDirectory(), ".rackside-\(UUID().uuidString.prefix(12)).tmp")
    }

    func removeFile(_ path: String) async {
        try? await sftp().remove(at: path)
    }

    /// Downloads a file or a whole directory tree into `localDirectory`.
    func download(_ file: RemoteFile, into localDirectory: URL, progress: @escaping @Sendable (String) -> Void) async throws {
        let destination = localDirectory.appendingPathComponent(file.name)
        if file.isDirectory {
            try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
            for child in try await listDirectory(file.path) {
                try Task.checkCancellation()
                try await download(child, into: destination, progress: progress)
            }
            // Applied last: a read-only folder could not be filled otherwise.
            Self.applyPermissions(file.permissions, to: destination)
            return
        }

        progress(file.name)
        FileManager.default.createFile(atPath: destination.path, contents: nil)
        let handle = try FileHandle(forWritingTo: destination)
        defer { try? handle.close() }
        let remote = try await sftp().openFile(filePath: file.path, flags: .read)
        defer { Task { try? await remote.close() } }
        let totalSize = UInt64(max(0, file.size))
        let chunkLen = UInt64(Self.chunkSize)
        if totalSize > chunkLen {
            // Pipeline up to 12 concurrent SFTP read requests so high-RTT links saturate bandwidth.
            let fd = handle.fileDescriptor
            let maxInFlight = 12
            var nextOffset: UInt64 = 0
            var bytesDone: UInt64 = 0
            let startedAt = Date()
            var lastReport = Date.distantPast
            try await withThrowingTaskGroup(of: (UInt64, Data).self) { group in
                func enqueueNext() {
                    guard nextOffset < totalSize else { return }
                    let off = nextOffset
                    let len = UInt32(min(chunkLen, totalSize - off))
                    nextOffset += UInt64(len)
                    group.addTask {
                        try Task.checkCancellation()
                        let chunk = try await remote.read(from: off, length: len)
                        return (off, Data(chunk.readableBytesView))
                    }
                }
                for _ in 0..<maxInFlight { enqueueNext() }
                while let (off, data) = try await group.next() {
                    if !data.isEmpty {
                        try data.withUnsafeBytes { raw in
                            guard let base = raw.baseAddress else { return }
                            var written = 0
                            while written < data.count {
                                let n = pwrite(fd, base.advanced(by: written), data.count - written, off_t(off) + off_t(written))
                                if n < 0 { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
                                written += n
                            }
                        }
                        bytesDone += UInt64(data.count)
                        let now = Date()
                        if now.timeIntervalSince(lastReport) >= 0.15 {
                            lastReport = now
                            let pct = min(100, Int((Double(bytesDone) / Double(totalSize)) * 100))
                            let elapsed = max(0.05, now.timeIntervalSince(startedAt))
                            let mbps = (Double(bytesDone) / 1_048_576.0) / elapsed
                            progress(String(format: "%@ — %d%% (%.1f MB/s)", file.name, pct, mbps))
                        }
                    }
                    enqueueNext()
                }
            }
        } else {
            var offset: UInt64 = 0
            while true {
                try Task.checkCancellation()
                let chunk = try await remote.read(from: offset, length: UInt32(Self.chunkSize))
                if chunk.readableBytes == 0 { break }
                try handle.write(contentsOf: Data(chunk.readableBytesView))
                offset += UInt64(chunk.readableBytes)
            }
        }
        Self.applyPermissions(file.permissions, to: destination)
    }

    private static func applyPermissions(_ permissions: UInt32, to url: URL) {
        // Unknown permissions arrive as 0; leave the Mac's defaults rather than make the file unreadable.
        guard permissions != 0 else { return }
        try? FileManager.default.setAttributes([.posixPermissions: Int(permissions & 0o777)], ofItemAtPath: url.path)
    }

    private static func permissions(of url: URL) -> UInt32? {
        let attributes = try? FileManager.default.attributesOfItem(atPath: url.path)
        return (attributes?[.posixPermissions] as? NSNumber).map { UInt32(truncating: $0) & 0o777 }
    }

    /// Uploads a file or a whole directory tree into `remoteDirectory`.
    func upload(_ local: URL, into remoteDirectory: String, progress: @escaping @Sendable (String) -> Void) async throws {
        let destination = RemotePath.join(remoteDirectory, local.lastPathComponent)
        let values = try local.resourceValues(forKeys: [.isDirectoryKey])
        if values.isDirectory == true {
            // The directory may already exist; uploading into it is fine.
            var attributes = SFTPFileAttributes.none
            attributes.permissions = Self.permissions(of: local)
            try? await sftp().createDirectory(atPath: destination, attributes: attributes)
            let children = try FileManager.default.contentsOfDirectory(at: local, includingPropertiesForKeys: nil)
            for child in children {
                try Task.checkCancellation()
                try await upload(child, into: destination, progress: progress)
            }
            return
        }

        progress(local.lastPathComponent)
        let handle = try FileHandle(forReadingFrom: local)
        defer { try? handle.close() }
        var attributes = SFTPFileAttributes.none
        attributes.permissions = Self.permissions(of: local)
        let remote = try await sftp().openFile(
            filePath: destination, flags: [.write, .create, .truncate], attributes: attributes
        )
        let totalSize = UInt64(max(0, (try? local.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0))
        do {
            // Pipeline up to 8 concurrent 128 KB SFTP write requests so high-RTT links saturate bandwidth.
            let maxInFlight = 8
            let uploadChunk = 128 * 1024
            var offset: UInt64 = 0
            var bytesDone: UInt64 = 0
            let startedAt = Date()
            var lastReport = Date.distantPast
            try await withThrowingTaskGroup(of: Int.self) { group in
                func enqueueNext() throws -> Bool {
                    guard let data = try handle.read(upToCount: uploadChunk), !data.isEmpty else { return false }
                    let off = offset
                    let count = data.count
                    offset += UInt64(count)
                    let buffer = ByteBuffer(bytes: data)
                    group.addTask {
                        try Task.checkCancellation()
                        try await remote.write(buffer, at: off)
                        return count
                    }
                    return true
                }
                for _ in 0..<maxInFlight {
                    if !(try enqueueNext()) { break }
                }
                while let count = try await group.next() {
                    bytesDone += UInt64(count)
                    let now = Date()
                    if totalSize > 0, now.timeIntervalSince(lastReport) >= 0.15 {
                        lastReport = now
                        let pct = min(100, Int((Double(bytesDone) / Double(totalSize)) * 100))
                        let elapsed = max(0.05, now.timeIntervalSince(startedAt))
                        let mbps = (Double(bytesDone) / 1_048_576.0) / elapsed
                        progress(String(format: "%@ — %d%% (%.1f MB/s)", local.lastPathComponent, pct, mbps))
                    }
                    _ = try enqueueNext()
                }
            }
            // Creation permissions are cut down by the server's umask and ignored for existing files.
            if attributes.permissions != nil { try? await remote.setAttributes(to: attributes) }
            try await remote.close()
        } catch {
            try? await remote.close()
            throw error
        }
    }
}

// MARK: - Remote files

struct RemoteFile: Identifiable, Hashable, Sendable {
    var name: String
    var path: String
    var isDirectory: Bool
    var isSymlink: Bool
    var size: UInt64
    var permissions: UInt32
    var modified: Date?

    var id: String { path }

    init(directory: String, component: SFTPPathComponent) {
        let mode = component.attributes.permissions ?? 0
        let type = mode & 0o170000
        name = component.filename
        path = RemotePath.join(directory, component.filename)
        isSymlink = type == 0o120000
        isDirectory = type == 0o040000
        size = component.attributes.size ?? 0
        permissions = mode & 0o7777
        modified = component.attributes.accessModificationTime?.modificationTime
    }

    /// `rwxr-xr-x` style permission string.
    var permissionString: String {
        let flags: [(UInt32, Character)] = [
            (0o400, "r"), (0o200, "w"), (0o100, "x"),
            (0o040, "r"), (0o020, "w"), (0o010, "x"),
            (0o004, "r"), (0o002, "w"), (0o001, "x"),
        ]
        return String(flags.map { permissions & $0.0 != 0 ? $0.1 : "-" })
    }
}

/// Makes Citadel's SFTP status errors readable ("Permission denied" instead of an enum dump).
func describe(_ error: Error) -> String {
    if case SFTPError.errorStatus(let status) = error {
        return status.message.isEmpty ? "The server refused the file operation." : status.message
    }
    if let failure = error as? SSHClient.CommandFailed {
        return "The command exited with status \(failure.exitCode)."
    }
    if error is CancellationError { return "Cancelled." }
    if let localized = error as? LocalizedError, let text = localized.errorDescription { return text }
    return "\(error)"
}
