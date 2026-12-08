import Foundation

// MARK: - Firewall (ufw)

/// One line of `ufw status numbered`.
public struct FirewallRule: Identifiable, Equatable, Sendable {
    /// The rule's number in the list. It changes when a rule above it is deleted.
    public var number: Int
    /// What the rule covers, for example `22/tcp` or `6000:6010/tcp (v6)`.
    public var target: String
    /// `ALLOW`, `DENY`, `REJECT` or `LIMIT`.
    public var action: String
    /// `IN`, `OUT` or `FWD`.
    public var direction: String
    public var source: String
    public var comment: String

    public var id: Int { number }
    public var isIPv6: Bool { target.hasSuffix("(v6)") }
    public var isAnywhere: Bool { source.hasPrefix("Anywhere") }

    /// Whether this rule lets new connections in on a TCP port from everywhere.
    public func allowsIncoming(port: Int) -> Bool {
        guard direction == "IN", action == "ALLOW" || action == "LIMIT", isAnywhere else { return false }
        let bare = target.replacingOccurrences(of: " (v6)", with: "")
        let parts = bare.split(separator: "/", maxSplits: 1).map(String.init)
        if parts.count == 2, parts[1] != "tcp" { return false }
        return (parts.first ?? "").split(separator: ",").contains { piece in
            let bounds = piece.split(separator: ":").compactMap { Int($0) }
            if bounds.count == 2 { return bounds[0]...max(bounds[0], bounds[1]) ~= port }
            return bounds.first == port
        }
    }
}

public struct FirewallStatus: Equatable, Sendable {
    public var active = false
    public var rules: [FirewallRule] = []
    /// For example `deny (incoming), allow (outgoing), disabled (routed)`. Empty when inactive.
    public var defaults = ""

    public init() {}

    /// Whether SSH on this port would still get in with the firewall on.
    public func allowsIncoming(port: Int) -> Bool { rules.contains { $0.allowsIncoming(port: port) } }
}

/// A rule to add, as the person filled it in.
public struct FirewallRuleDraft: Equatable, Sendable {
    public enum Action: String, CaseIterable, Identifiable, Sendable {
        case allow, deny, limit
        public var id: String { rawValue }
        public var title: String {
            switch self {
            case .allow: "Allow"
            case .deny: "Deny"
            case .limit: "Allow, but limit repeated attempts"
            }
        }
    }

    public enum Proto: String, CaseIterable, Identifiable, Sendable {
        case any, tcp, udp
        public var id: String { rawValue }
        public var title: String { self == .any ? "TCP and UDP" : rawValue.uppercased() }
    }

    public var action = Action.allow
    /// One port, a range (`6000:6010`) or a list (`80,443`).
    public var port = ""
    public var proto = Proto.tcp
    /// An address or network (`203.0.113.4`, `10.0.0.0/8`). Empty means anywhere.
    public var source = ""
    public var comment = ""

    public init() {}

    /// What is wrong with the draft, or nil when it can be added.
    public var problem: String? {
        let port = port.trimmingCharacters(in: .whitespaces)
        let pieces = port.split(separator: ",", omittingEmptySubsequences: false)
        guard !port.isEmpty, pieces.allSatisfy({ piece in
            let bounds = piece.split(separator: ":", omittingEmptySubsequences: false).map { Int($0) }
            guard (1...2).contains(bounds.count), bounds.allSatisfy({ $0.map { (1...65535).contains($0) } ?? false }) else { return false }
            return bounds.count == 1 || bounds[0]! < bounds[1]!
        }) else {
            return "Enter a port from 1 to 65535, a range such as 6000:6010, or a list such as 80,443."
        }
        if proto == .any, port.contains(":") || port.contains(",") {
            return "A range or list of ports needs TCP or UDP to be chosen."
        }
        let source = source.trimmingCharacters(in: .whitespaces)
        if !source.isEmpty {
            let allowed = CharacterSet(charactersIn: "0123456789abcdefABCDEF:./")
            guard source.unicodeScalars.allSatisfy(allowed.contains), source.contains(".") || source.contains(":") else {
                return "Enter an address such as 203.0.113.4, or a network such as 10.0.0.0/8."
            }
        }
        if comment.contains("'") || comment.contains("\n") {
            return "The note cannot contain an apostrophe or a line break."
        }
        return nil
    }
}

extension RemoteCommands {
    /// The rules, then the default policies. Exits 127 when ufw is not installed.
    public static let firewallStatus =
        "command -v ufw >/dev/null 2>&1 || exit 127; LC_ALL=C ufw status numbered && echo @@defaults && LC_ALL=C ufw status verbose | grep '^Default:'"

    public static let firewallEnable = "ufw --force enable"
    public static let firewallDisable = "ufw disable"

    public static func firewallDelete(rule number: Int) -> String { "ufw --force delete \(number)" }

    /// Only call with a draft whose `problem` is nil.
    public static func firewallAdd(_ draft: FirewallRuleDraft) -> String {
        let source = draft.source.trimmingCharacters(in: .whitespaces)
        var command = "ufw \(draft.action.rawValue) from \(source.isEmpty ? "any" : source) to any port \(draft.port.trimmingCharacters(in: .whitespaces))"
        if draft.proto != .any { command += " proto \(draft.proto.rawValue)" }
        let comment = draft.comment.trimmingCharacters(in: .whitespaces)
        if !comment.isEmpty { command += " comment \(shellQuote(comment))" }
        return command
    }

    /// Lets SSH in on the port the app is connected to. Used before the firewall is switched on.
    public static func firewallAllowSSH(port: Int) -> String { "ufw allow \(port)/tcp comment 'SSH'" }
}

extension Parsers {
    public static func firewall(_ output: String) -> FirewallStatus {
        var status = FirewallStatus()
        for line in output.split(whereSeparator: \.isNewline).map(String.init) {
            if line.hasPrefix("Status:") {
                status.active = line.dropFirst(7).trimmingCharacters(in: .whitespaces) == "active"
            } else if line.hasPrefix("Default:") {
                status.defaults = line.dropFirst(8).trimmingCharacters(in: .whitespaces)
            } else if let rule = firewallRule(line) {
                status.rules.append(rule)
            }
        }
        return status
    }

    /// `[ 2] 8080/tcp                   LIMIT IN    10.1.0.0/16                # staging app`
    static func firewallRule(_ line: String) -> FirewallRule? {
        guard line.hasPrefix("["), let close = line.firstIndex(of: "]"),
              let number = Int(line[line.index(after: line.startIndex)..<close].trimmingCharacters(in: .whitespaces))
        else { return nil }
        var rest = String(line[line.index(after: close)...])
        var comment = ""
        if let hash = rest.range(of: " # ") {
            comment = rest[hash.upperBound...].trimmingCharacters(in: .whitespaces)
            rest = String(rest[..<hash.lowerBound])
        }
        let words = rest.split(separator: " ").map(String.init)
        guard let at = words.firstIndex(where: { ["ALLOW", "DENY", "REJECT", "LIMIT"].contains($0) }), at > 0 else { return nil }
        var direction = "IN"
        var after = at + 1
        if after < words.count, ["IN", "OUT", "FWD"].contains(words[after]) {
            direction = words[after]
            after += 1
        }
        // ufw repeats the direction as "(out)" at the end of the line.
        let source = words[after...].filter { $0 != "(out)" }.joined(separator: " ")
        return FirewallRule(
            number: number, target: words[..<at].joined(separator: " "), action: words[at],
            direction: direction, source: source, comment: comment
        )
    }
}

// MARK: - Certificates

/// A TLS certificate found in a file on the server.
public struct ServerCertificate: Identifiable, Equatable, Sendable {
    public var fingerprint: String
    /// Every file that holds this certificate.
    public var paths: [String]
    public var commonName: String
    public var issuer: String
    public var names: [String]
    public var expires: Date?

    public var id: String { fingerprint.isEmpty ? paths.joined() : fingerprint }

    /// The name to list it under: the common name, or the first name it is valid for.
    public var title: String { commonName.isEmpty ? (names.first ?? paths.first ?? "") : commonName }

    public var isSelfSigned: Bool { issuer == commonName && !issuer.isEmpty }

    /// The name certbot knows it by, when it lives under `/etc/letsencrypt/live`.
    public var certbotName: String? {
        for path in paths {
            let parts = path.split(separator: "/").map(String.init)
            if parts.count == 5, parts[0...2] == ["etc", "letsencrypt", "live"] { return parts[3] }
        }
        return nil
    }

    public func daysLeft(from now: Date) -> Int? {
        expires.map { Int(($0.timeIntervalSince(now) / 86_400).rounded(.down)) }
    }

    /// `Expired 3 days ago`, `Expires today`, `23 days left`.
    public func remaining(from now: Date) -> String {
        guard let days = daysLeft(from: now) else { return "Unknown" }
        switch days {
        case ..<(-1): return "Expired \(-days) days ago"
        case -1: return "Expired yesterday"
        case 0: return "Expires today"
        case 1: return "1 day left"
        default: return "\(days) days left"
        }
    }
}

extension RemoteCommands {
    /// Reads the certificates Let's Encrypt keeps and the ones nginx and Apache are configured with.
    /// Prints `@@nossl` when openssl is missing and `@@certbot` when certbot is installed.
    public static let certificates = #"""
    command -v openssl >/dev/null 2>&1 || { echo @@nossl; exit 0; }
    command -v certbot >/dev/null 2>&1 && echo @@certbot
    {
      ls /etc/letsencrypt/live/*/cert.pem 2>/dev/null
      grep -rhE '^[[:space:]]*ssl_certificate[[:space:]]' /etc/nginx 2>/dev/null | awk '{print $2}' | tr -d ';"'"'"
      grep -rhE '^[[:space:]]*SSLCertificateFile[[:space:]]' /etc/apache2 /etc/httpd 2>/dev/null | awk '{print $2}' | tr -d '"'"'"
    } | sort -u | while IFS= read -r file; do
      [ -f "$file" ] || continue
      echo "@@file $file"
      LC_ALL=C openssl x509 -in "$file" -noout -subject -issuer -enddate -fingerprint -sha256 -nameopt RFC2253 2>/dev/null
      LC_ALL=C openssl x509 -in "$file" -noout -ext subjectAltName 2>/dev/null
    done
    """#

    /// Only call with a name from `ServerCertificate.certbotName`.
    public static func certificateRenew(name: String) -> String {
        "certbot renew --cert-name \(shellQuote(name)) --non-interactive 2>&1"
    }
}

public struct CertificateListing: Equatable, Sendable {
    public var certificates: [ServerCertificate] = []
    public var opensslMissing = false
    public var hasCertbot = false
    public init() {}
}

extension Parsers {
    public static func certificates(_ output: String) -> CertificateListing {
        var listing = CertificateListing()
        var current: ServerCertificate?

        func finish() {
            guard let certificate = current else { return }
            current = nil
            // A file that openssl could not read as a certificate has nothing to show.
            guard !certificate.fingerprint.isEmpty else { return }
            // The same certificate is often in two files (cert.pem and fullchain.pem).
            if let index = listing.certificates.firstIndex(where: { $0.fingerprint == certificate.fingerprint }) {
                listing.certificates[index].paths += certificate.paths
            } else {
                listing.certificates.append(certificate)
            }
        }

        for line in output.split(whereSeparator: \.isNewline).map(String.init) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed == "@@nossl" {
                listing.opensslMissing = true
            } else if trimmed == "@@certbot" {
                listing.hasCertbot = true
            } else if trimmed.hasPrefix("@@file ") {
                finish()
                current = ServerCertificate(
                    fingerprint: "", paths: [String(trimmed.dropFirst(7))], commonName: "", issuer: "", names: [], expires: nil
                )
            } else if trimmed.hasPrefix("subject=") {
                current?.commonName = nameField("CN", in: String(trimmed.dropFirst(8))) ?? ""
            } else if trimmed.hasPrefix("issuer=") {
                let issuer = String(trimmed.dropFirst(7))
                current?.issuer = nameField("O", in: issuer) ?? nameField("CN", in: issuer) ?? issuer
                // A self-signed certificate is recognised by issuer and subject being the same name.
                if let common = nameField("CN", in: issuer), common == current?.commonName { current?.issuer = common }
            } else if trimmed.hasPrefix("notAfter=") {
                current?.expires = certificateDate(String(trimmed.dropFirst(9)))
            } else if let equals = trimmed.range(of: "Fingerprint="), trimmed.lowercased().hasPrefix("sha256") {
                current?.fingerprint = String(trimmed[equals.upperBound...])
            } else if trimmed.hasPrefix("DNS:") || trimmed.hasPrefix("IP Address:") {
                current?.names = trimmed.split(separator: ",").map {
                    $0.trimmingCharacters(in: .whitespaces)
                        .replacingOccurrences(of: "DNS:", with: "")
                        .replacingOccurrences(of: "IP Address:", with: "")
                }
            }
        }
        finish()
        listing.certificates.sort {
            ($0.expires ?? .distantFuture, $0.title) < ($1.expires ?? .distantFuture, $1.title)
        }
        return listing
    }

    /// Picks one field out of an RFC 2253 name such as `CN=R11,O=Let's Encrypt,C=US`.
    static func nameField(_ field: String, in name: String) -> String? {
        var parts: [String] = []
        var piece = ""
        var escaped = false
        for character in name {
            if escaped {
                piece.append(character)
                escaped = false
            } else if character == "\\" {
                escaped = true
            } else if character == "," {
                parts.append(piece)
                piece = ""
            } else {
                piece.append(character)
            }
        }
        parts.append(piece)
        for part in parts {
            let pair = part.split(separator: "=", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
            if pair.count == 2, pair[0] == field { return pair[1] }
        }
        return nil
    }

    /// `Dec 28 17:47:16 2026 GMT`, with the day padded by a space when it has one digit.
    static func certificateDate(_ text: String) -> Date? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "GMT")
        formatter.dateFormat = "MMM d HH:mm:ss yyyy"
        let words = text.split(separator: " ").filter { $0 != "GMT" }
        return formatter.date(from: words.joined(separator: " "))
    }
}
