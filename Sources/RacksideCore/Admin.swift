import Foundation

// Models, commands and parsers for ports, cron, logs, users and packages.

// MARK: - Ports

public struct SocketEntry: Identifiable, Equatable, Sendable {
    public var proto: String
    public var state: String
    public var localAddress: String
    public var localPort: String
    public var peer: String
    public var process: String
    public var pid: Int?

    public var id: String { "\(proto)|\(localAddress)|\(localPort)|\(peer)|\(pid ?? 0)" }
    public var portNumber: Int { Int(localPort) ?? 0 }
    /// True when the socket accepts connections from other machines, not only from the server itself.
    public var isPublic: Bool {
        !(localAddress.hasPrefix("127.") || localAddress == "[::1]" || localAddress == "::1")
    }
}

extension RemoteCommands {
    /// Sockets waiting for connections.
    public static let listeningPorts = "ss -tulnpH"
    /// Open connections (everything that is not a listening socket).
    public static let connections = "ss -tunpH"
}

extension Parsers {
    /// Parses `ss -H` output: Netid State Recv-Q Send-Q Local Peer [Process].
    public static func sockets(_ output: String) -> [SocketEntry] {
        var seen = Set<String>()
        return output.split(separator: "\n").compactMap { line -> SocketEntry? in
            let parts = line.split(whereSeparator: { $0 == " " || $0 == "\t" }).map(String.init)
            guard parts.count >= 6, let colon = parts[4].lastIndex(of: ":") else { return nil }
            var process = ""
            var pid: Int?
            let rest = parts.dropFirst(6).joined(separator: " ")
            // users:(("sshd",pid=71,fd=3),("sshd",pid=72,fd=3))
            if let open = rest.range(of: "((\""), let close = rest.range(of: "\"", range: open.upperBound..<rest.endIndex) {
                process = String(rest[open.upperBound..<close.lowerBound])
                if let marker = rest.range(of: "pid=", range: close.upperBound..<rest.endIndex) {
                    pid = Int(rest[marker.upperBound...].prefix { $0.isNumber })
                }
            }
            var address = String(parts[4][..<colon])
            if let percent = address.firstIndex(of: "%") { address = String(address[..<percent]) }
            let entry = SocketEntry(
                proto: parts[0],
                state: parts[1],
                localAddress: address == "*" ? "0.0.0.0" : address,
                localPort: String(parts[4][parts[4].index(after: colon)...]),
                peer: parts[5],
                process: process,
                pid: pid
            )
            return seen.insert(entry.id).inserted ? entry : nil
        }
    }
}

// MARK: - Cron

public struct CronJob: Identifiable, Equatable, Sendable {
    /// Index of the job's line in the crontab.
    public var id: Int
    public var schedule: String
    public var command: String
    public var enabled: Bool
}

/// A crontab kept as its original lines, so comments and variables survive an edit untouched.
public struct Crontab: Equatable, Sendable {
    /// A disabled job is kept in the file as a comment with this prefix.
    public static let disabledMarker = "#rackside-off "

    public var lines: [String]

    public init(text: String) {
        var lines = text.components(separatedBy: "\n")
        while lines.last == "" { lines.removeLast() }
        self.lines = lines
    }

    public var text: String { lines.isEmpty ? "" : lines.joined(separator: "\n") + "\n" }

    public var jobs: [CronJob] {
        lines.enumerated().compactMap { index, line in Self.job(from: line, id: index) }
    }

    static func job(from line: String, id: Int) -> CronJob? {
        var text = line.trimmingCharacters(in: .whitespaces)
        var enabled = true
        if text.hasPrefix(disabledMarker) {
            enabled = false
            text = String(text.dropFirst(disabledMarker.count)).trimmingCharacters(in: .whitespaces)
        }
        guard !text.isEmpty, !text.hasPrefix("#") else { return nil }
        // NAME=value lines set the environment for the jobs below them.
        if text.range(of: #"^[A-Za-z_][A-Za-z0-9_]*\s*="#, options: .regularExpression) != nil { return nil }

        let fieldCount = text.hasPrefix("@") ? 1 : 5
        var fields: [Substring] = []
        var rest = Substring(text)
        for _ in 0..<fieldCount {
            rest = rest.drop { $0 == " " || $0 == "\t" }
            let field = rest.prefix { $0 != " " && $0 != "\t" }
            guard !field.isEmpty else { return nil }
            fields.append(field)
            rest = rest.dropFirst(field.count)
        }
        let command = rest.trimmingCharacters(in: .whitespaces)
        guard !command.isEmpty else { return nil }
        return CronJob(id: id, schedule: fields.joined(separator: " "), command: command, enabled: enabled)
    }

    private static func line(schedule: String, command: String, enabled: Bool) -> String {
        (enabled ? "" : disabledMarker) + schedule + " " + command
    }

    public mutating func add(schedule: String, command: String) {
        lines.append(Self.line(schedule: schedule, command: command, enabled: true))
    }

    public mutating func update(_ id: Int, schedule: String, command: String, enabled: Bool) {
        guard lines.indices.contains(id) else { return }
        lines[id] = Self.line(schedule: schedule, command: command, enabled: enabled)
    }

    public mutating func remove(_ id: Int) {
        guard lines.indices.contains(id) else { return }
        lines.remove(at: id)
    }
}

public enum CronSchedule {
    public static let macros: [String: String] = [
        "@reboot": "When the server starts",
        "@hourly": "Every hour",
        "@daily": "Every day at 00:00",
        "@midnight": "Every day at 00:00",
        "@weekly": "Every Sunday at 00:00",
        "@monthly": "On the 1st of every month at 00:00",
        "@yearly": "Every January 1st at 00:00",
        "@annually": "Every January 1st at 00:00",
    ]

    /// Whether cron would accept this schedule: a known @macro, or five fields of cron syntax.
    public static func isValid(_ schedule: String) -> Bool {
        let text = schedule.trimmingCharacters(in: .whitespaces)
        if text.hasPrefix("@") { return macros[text] != nil }
        let fields = text.split(separator: " ", omittingEmptySubsequences: true)
        guard fields.count == 5 else { return false }
        return fields.allSatisfy { field in
            field.range(of: #"^[0-9A-Za-z*/,\-]+$"#, options: .regularExpression) != nil
        }
    }

    private static let weekdays = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]

    /// Plain words for the common shapes of schedule; nil when the expression is less ordinary.
    public static func describe(_ schedule: String) -> String? {
        let text = schedule.trimmingCharacters(in: .whitespaces)
        if let macro = macros[text] { return macro }
        let f = text.split(separator: " ", omittingEmptySubsequences: true).map(String.init)
        guard f.count == 5 else { return nil }
        let (minute, hour, day, month, weekday) = (f[0], f[1], f[2], f[3], f[4])
        func time() -> String? {
            guard let h = Int(hour), let m = Int(minute), (0...23).contains(h), (0...59).contains(m) else { return nil }
            return String(format: "%02d:%02d", h, m)
        }
        let anyDay = day == "*" && month == "*" && weekday == "*"

        if minute == "*", hour == "*", anyDay { return "Every minute" }
        if minute.hasPrefix("*/"), let n = Int(minute.dropFirst(2)), hour == "*", anyDay { return "Every \(n) minutes" }
        if let m = Int(minute), hour == "*", anyDay { return "Every hour at minute \(m)" }
        if let m = Int(minute), hour.hasPrefix("*/"), let n = Int(hour.dropFirst(2)), anyDay {
            return "Every \(n) hours at minute \(m)"
        }
        guard let time = time() else { return nil }
        if anyDay { return "Every day at \(time)" }
        if day == "*", month == "*", let w = Int(weekday), (0...7).contains(w) { return "Every \(weekdays[w]) at \(time)" }
        if day == "*", month == "*", weekday == "1-5" { return "Weekdays at \(time)" }
        if let d = Int(day), month == "*", weekday == "*" { return "On day \(d) of every month at \(time)" }
        return nil
    }
}

/// A job from /etc/crontab or /etc/cron.d, which name the user to run as. Shown read-only.
public struct SystemCronJob: Identifiable, Equatable, Sendable {
    public var file: String
    public var schedule: String
    public var user: String
    public var command: String
    public var id: String { "\(file)|\(schedule)|\(user)|\(command)" }
}

extension Parsers {
    /// Parses the output of `RemoteCommands.systemCrontabs`: `##FILE <path>` followed by that file's lines.
    public static func systemCron(_ output: String) -> [SystemCronJob] {
        var jobs: [SystemCronJob] = []
        var file = ""
        for line in output.split(separator: "\n", omittingEmptySubsequences: false) {
            if line.hasPrefix("##FILE ") {
                file = String(line.dropFirst(7))
                continue
            }
            // Same shape as a user crontab line, with the user name between schedule and command.
            guard let job = Crontab.job(from: String(line), id: 0), job.enabled else { continue }
            let parts = job.command.split(maxSplits: 1, whereSeparator: { $0 == " " || $0 == "\t" })
            guard parts.count == 2 else { continue }
            jobs.append(SystemCronJob(
                file: file, schedule: job.schedule, user: String(parts[0]),
                command: parts[1].trimmingCharacters(in: .whitespaces)
            ))
        }
        return jobs
    }
}

extension RemoteCommands {
    public static let systemCrontabs =
        ###"for f in /etc/crontab /etc/cron.d/*; do [ -f "$f" ] && { echo "##FILE $f"; cat "$f"; echo; }; done; true"###

    /// Prints the crontab; an account without one is not an error.
    public static func readCrontab(user: String?) -> String {
        let target = user.map { " -u \(shellQuote($0))" } ?? ""
        return "crontab -l\(target) 2>/dev/null || true"
    }

    public static func installCrontab(file: String, user: String?) -> String {
        let target = user.map { " -u \(shellQuote($0))" } ?? ""
        return "crontab\(target) \(shellQuote(file))"
    }
}

// MARK: - Logs

public struct LogEntry: Identifiable, Equatable, Sendable {
    public var id: Int
    public var date: Date?
    /// syslog priority: 0 emergency … 3 error, 4 warning, 5 notice, 6 info, 7 debug.
    public var priority: Int
    public var source: String
    public var message: String

    public var level: String {
        switch priority {
        case ...2: "Critical"
        case 3: "Error"
        case 4: "Warning"
        case 5: "Notice"
        case 6: "Info"
        default: "Debug"
        }
    }
}

public enum LogPriority: String, CaseIterable, Identifiable, Sendable {
    case all = "All levels", warning = "Warnings and worse", error = "Errors only"
    public var id: String { rawValue }
    var flag: String {
        switch self {
        case .all: ""
        case .warning: " -p warning"
        case .error: " -p err"
        }
    }
}

extension RemoteCommands {
    public static func journal(lines: Int, priority: LogPriority, unit: String?) -> String {
        let unitFlag = unit.map { " -u \(shellQuote($0))" } ?? ""
        return "journalctl -n \(lines) --no-pager -o json\(priority.flag)\(unitFlag)"
    }

    /// Text log files under /var/log, two levels deep.
    public static let logFiles =
        #"find /var/log -maxdepth 2 -type f \( -name '*.log' -o -name syslog -o -name messages \) 2>/dev/null | sort | head -n 200"#

    public static func tail(file: String, lines: Int) -> String {
        "tail -n \(lines) -- \(shellQuote(file))"
    }
}

extension Parsers {
    /// Parses `journalctl -o json`: one object per line.
    public static func journal(_ output: String) -> [LogEntry] {
        var entries: [LogEntry] = []
        for line in output.split(separator: "\n") {
            guard let data = line.data(using: .utf8),
                  let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
            else { continue }

            let message: String
            switch object["MESSAGE"] {
            case let text as String:
                message = text
            case let bytes as [Int]:
                // journald encodes messages that are not valid UTF-8 as an array of byte values.
                message = String(decoding: bytes.map { UInt8(truncatingIfNeeded: $0) }, as: UTF8.self)
            default:
                message = ""
            }
            var date: Date?
            if let micros = (object["__REALTIME_TIMESTAMP"] as? String).flatMap(Double.init) {
                date = Date(timeIntervalSince1970: micros / 1_000_000)
            }
            let source = (object["SYSLOG_IDENTIFIER"] as? String)
                ?? (object["_SYSTEMD_UNIT"] as? String)
                ?? (object["_COMM"] as? String)
                ?? ""
            entries.append(LogEntry(
                id: entries.count,
                date: date,
                priority: (object["PRIORITY"] as? String).flatMap(Int.init) ?? 6,
                source: source,
                message: message
            ))
        }
        return entries
    }

    /// Plain log file lines, each as an entry without structure.
    public static func plainLog(_ output: String) -> [LogEntry] {
        output.split(separator: "\n", omittingEmptySubsequences: true).enumerated().map { index, line in
            LogEntry(id: index, date: nil, priority: 6, source: "", message: String(line))
        }
    }
}

// MARK: - Users and groups

public struct SystemUser: Identifiable, Equatable, Sendable {
    public var name: String
    public var uid: Int
    public var gid: Int
    public var fullName: String
    public var home: String
    public var shell: String
    /// Names of every group the user is in, primary group first.
    public var groups: [String] = []
    /// From `passwd -S`: true when the password is locked. Nil when unknown.
    public var locked: Bool?

    public var id: String { name }
    /// Accounts created for services rather than people.
    public var isSystem: Bool { uid != 0 && (uid < 1000 || uid == 65534) }
    public var canLogin: Bool { !(shell.hasSuffix("/nologin") || shell.hasSuffix("/false") || shell.isEmpty) }
    public var isAdmin: Bool { uid == 0 || groups.contains("sudo") || groups.contains("wheel") }
}

public struct SystemGroup: Identifiable, Equatable, Sendable {
    public var name: String
    public var gid: Int
    public var members: [String]
    public var id: String { name }
    public var isSystem: Bool { gid < 1000 || gid == 65534 }
}

public struct Accounts: Equatable, Sendable {
    public var users: [SystemUser] = []
    public var groups: [SystemGroup] = []
    public var shells: [String] = []
    public init() {}
}

public enum Validate {
    /// The conservative shape Debian's adduser accepts for user and group names.
    public static func accountName(_ name: String) -> Bool {
        name.count <= 32 && name.range(of: #"^[a-z_][a-z0-9_-]*$"#, options: .regularExpression) != nil
    }

    public static func packageName(_ name: String) -> Bool {
        name.range(of: #"^[a-z0-9][a-z0-9+.\-]*(:[a-z0-9]+)?$"#, options: .regularExpression) != nil
    }
}

extension RemoteCommands {
    public static let accounts = """
    echo '##PASSWD'; getent passwd
    echo '##GROUP'; getent group
    echo '##SHELLS'; grep -v '^#' /etc/shells 2>/dev/null
    """

    /// Password state of every account. Needs root.
    public static let passwordStatus = "passwd -S -a"

    public static func createUser(name: String, fullName: String, shell: String, createHome: Bool, admin: Bool) -> String {
        var command = "useradd"
        command += createHome ? " -m" : " -M"
        if !shell.isEmpty { command += " -s \(shellQuote(shell))" }
        if !fullName.isEmpty { command += " -c \(shellQuote(fullName))" }
        command += " \(shellQuote(name))"
        if admin {
            // Debian and Ubuntu call the administrators group sudo; Red Hat style systems call it wheel.
            command += " && { getent group sudo >/dev/null && usermod -aG sudo \(shellQuote(name)) || usermod -aG wheel \(shellQuote(name)); }"
        }
        return command
    }

    public static func updateUser(name: String, fullName: String, shell: String, groups: [String]) -> String {
        "usermod -c \(shellQuote(fullName)) -s \(shellQuote(shell)) -G \(shellQuote(groups.joined(separator: ","))) \(shellQuote(name))"
    }

    public static func setLocked(_ locked: Bool, user: String) -> String {
        "usermod \(locked ? "-L" : "-U") \(shellQuote(user))"
    }

    /// Reads `name:password` lines from a file, then removes the file whether or not it worked.
    public static func setPassword(file: String) -> String {
        "chpasswd < \(shellQuote(file)); status=$?; rm -f -- \(shellQuote(file)); exit $status"
    }

    public static func deleteUser(name: String, removeHome: Bool) -> String {
        "userdel\(removeHome ? " -r" : "") \(shellQuote(name))"
    }

    public static func createGroup(name: String) -> String { "groupadd \(shellQuote(name))" }
    public static func deleteGroup(name: String) -> String { "groupdel \(shellQuote(name))" }
}

extension Parsers {
    public static func accounts(_ output: String) -> Accounts {
        let s = sections(output)
        var accounts = Accounts()

        for line in s["GROUP"] ?? [] {
            let parts = line.split(separator: ":", omittingEmptySubsequences: false).map(String.init)
            guard parts.count >= 4, let gid = Int(parts[2]) else { continue }
            accounts.groups.append(SystemGroup(
                name: parts[0], gid: gid, members: parts[3].split(separator: ",").map(String.init)
            ))
        }
        let groupNames = Dictionary(accounts.groups.map { ($0.gid, $0.name) }, uniquingKeysWith: { first, _ in first })

        for line in s["PASSWD"] ?? [] {
            let parts = line.split(separator: ":", omittingEmptySubsequences: false).map(String.init)
            guard parts.count >= 7, let uid = Int(parts[2]), let gid = Int(parts[3]) else { continue }
            var user = SystemUser(
                name: parts[0], uid: uid, gid: gid,
                // The GECOS field can carry room and phone numbers after commas; the first part is the name.
                fullName: parts[4].split(separator: ",", omittingEmptySubsequences: false).first.map(String.init) ?? "",
                home: parts[5], shell: parts[6]
            )
            var groups = groupNames[gid].map { [$0] } ?? []
            for group in accounts.groups where group.members.contains(user.name) && !groups.contains(group.name) {
                groups.append(group.name)
            }
            user.groups = groups
            accounts.users.append(user)
        }
        accounts.users.sort { $0.uid < $1.uid }
        accounts.groups.sort { $0.name < $1.name }
        accounts.shells = (s["SHELLS"] ?? []).map { $0.trimmingCharacters(in: .whitespaces) }.filter { $0.hasPrefix("/") }
        return accounts
    }

    /// Parses `passwd -S -a` into user name → locked.
    public static func passwordStatus(_ output: String) -> [String: Bool] {
        var result: [String: Bool] = [:]
        for line in output.split(separator: "\n") {
            let parts = line.split(separator: " ")
            guard parts.count >= 2 else { continue }
            // P: usable password, L: locked, NP: no password.
            result[String(parts[0])] = parts[1] == "L"
        }
        return result
    }
}

// MARK: - Packages

public struct Package: Identifiable, Equatable, Sendable {
    public var name: String
    public var version: String
    public var summary: String
    /// The version an upgrade would install, when one is available.
    public var newVersion: String?
    public var id: String { name }
}

public struct PackageSearchResult: Identifiable, Equatable, Sendable {
    public var name: String
    public var summary: String
    public var id: String { name }
}

/// The package tool a server uses. Debian and Ubuntu have APT; Red Hat style systems have DNF.
public enum PackageManager: String, Sendable {
    case apt
    case dnf

    /// Prints `apt` or `dnf`, or nothing when neither is installed.
    public static let detect =
        "if command -v apt-get >/dev/null && command -v dpkg-query >/dev/null; then echo apt; elif command -v dnf >/dev/null; then echo dnf; fi"

    public var displayName: String { self == .apt ? "APT" : "DNF" }

    /// Installed packages after `##INSTALLED`, available upgrades after `##UPGRADABLE`,
    /// both in the layout `Parsers.packages` reads.
    public var list: String {
        switch self {
        case .apt:
            return #"""
            echo '##INSTALLED'; dpkg-query -W -f='${db:Status-Abbrev}\t${Package}\t${Version}\t${binary:Summary}\n'
            echo '##UPGRADABLE'; LC_ALL=C apt list --upgradable 2>/dev/null
            """#
        case .dnf:
            // check-update prints "name.arch version repo" and exits 100 when there are updates.
            return #"""
            echo '##INSTALLED'; rpm -qa --qf 'ii\t%{NAME}\t%{VERSION}-%{RELEASE}\t%{SUMMARY}\n'
            echo '##UPGRADABLE'; LC_ALL=C dnf -q check-update 2>/dev/null | awk 'NF==3 { sub(/\.[^.]+$/, "", $1); print $1 "/updates " $2 }'; true
            """#
        }
    }

    private var tool: String {
        self == .apt ? "DEBIAN_FRONTEND=noninteractive LC_ALL=C apt-get" : "LC_ALL=C dnf"
    }

    public var refresh: String { self == .apt ? "\(tool) update" : "\(tool) -y makecache" }
    public var upgradeAll: String { "\(tool) -y upgrade" }
    public func install(_ name: String) -> String { "\(tool) -y install \(shellQuote(name))" }
    public func remove(_ name: String) -> String { "\(tool) -y remove \(shellQuote(name))" }

    /// Prints "name - summary" lines for packages whose name contains the query.
    public func search(_ query: String) -> String {
        switch self {
        case .apt:
            return "LC_ALL=C apt-cache search --names-only -- \(shellQuote(query)) | head -n 2000"
        case .dnf:
            return "LC_ALL=C dnf -q repoquery --qf '%{name} - %{summary}' \(shellQuote("*\(query)*")) 2>/dev/null | sort -u | head -n 2000"
        }
    }
}

extension Parsers {
    public static func packages(_ output: String) -> [Package] {
        let s = sections(output)
        var upgrades: [String: String] = [:]
        // "nginx/noble-updates 1.24.0-2ubuntu7.5 amd64 [upgradable from: 1.24.0-2ubuntu7.1]"
        for line in s["UPGRADABLE"] ?? [] {
            let parts = line.split(separator: " ")
            guard parts.count >= 2, let slash = parts[0].firstIndex(of: "/") else { continue }
            upgrades[String(parts[0][..<slash])] = String(parts[1])
        }
        return (s["INSTALLED"] ?? []).compactMap { line in
            let parts = line.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
            // "ii " means installed and configured; removed packages can linger as "rc ".
            guard parts.count >= 3, parts[0].hasPrefix("ii") else { return nil }
            return Package(
                name: parts[1], version: parts[2], summary: parts.count > 3 ? parts[3] : "", newVersion: upgrades[parts[1]]
            )
        }
    }

    /// Parses `apt-cache search` ("name - summary"), best matches for `query` first.
    public static func packageSearch(_ output: String, query: String = "", limit: Int = 100) -> [PackageSearchResult] {
        let results: [PackageSearchResult] = output.split(separator: "\n").compactMap { line in
            guard let separator = line.range(of: " - ") else { return nil }
            return PackageSearchResult(
                name: String(line[..<separator.lowerBound]), summary: String(line[separator.upperBound...])
            )
        }
        let query = query.lowercased()
        // An exact name, then names that start with the query, then the rest; shorter names first within each.
        func rank(_ name: String) -> Int { name == query ? 0 : name.hasPrefix(query) ? 1 : 2 }
        let ranked = results.sorted {
            let (left, right) = (rank($0.name), rank($1.name))
            if left != right { return left < right }
            if $0.name.count != $1.name.count { return $0.name.count < $1.name.count }
            return $0.name < $1.name
        }
        return Array(ranked.prefix(limit))
    }
}

// MARK: - Docker run

public struct ContainerSpec: Equatable, Sendable {
    public var image = ""
    public var name = ""
    /// `host:container` pairs, e.g. `8080:80`.
    public var ports: [String] = []
    /// `NAME=value` pairs.
    public var environment: [String] = []
    /// `source:target` pairs; the source is a volume name or a path on the server.
    public var volumes: [String] = []
    public var restartPolicy = "unless-stopped"
    public var command = ""

    public init() {}

    public var runCommand: String {
        var parts = ["docker run -d"]
        if !name.isEmpty { parts.append("--name \(shellQuote(name))") }
        if !restartPolicy.isEmpty, restartPolicy != "no" { parts.append("--restart \(shellQuote(restartPolicy))") }
        parts += ports.map { "-p \(shellQuote($0))" }
        parts += environment.map { "-e \(shellQuote($0))" }
        parts += volumes.map { "-v \(shellQuote($0))" }
        parts.append(shellQuote(image))
        // The command is the person's own shell words (e.g. `redis-server --appendonly yes`), passed as typed.
        if !command.isEmpty { parts.append(command) }
        return parts.joined(separator: " ")
    }
}
