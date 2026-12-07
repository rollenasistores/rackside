import Foundation

/// One `Host` entry from an OpenSSH client configuration file.
public struct SSHConfigHost: Identifiable, Equatable, Sendable {
    public var alias: String
    public var hostName: String
    public var user: String
    public var port: Int
    public var identityFile: String
    public var proxyJump: String
    public var id: String { alias }
}

public enum SSHConfig {
    /// Reads the concrete hosts out of a `~/.ssh/config`. Wildcard patterns are not hosts themselves,
    /// but `Host *` supplies defaults. `Include` and `Match` are not followed.
    public static func parse(_ text: String) -> [SSHConfigHost] {
        var blocks: [(patterns: [String], options: [String: String])] = []
        for rawLine in text.split(separator: "\n") {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty, !line.hasPrefix("#") else { continue }
            // "Key value" or "Key=value"
            guard let split = line.firstIndex(where: { $0 == " " || $0 == "\t" || $0 == "=" }) else { continue }
            let key = line[..<split].lowercased()
            var value = line[line.index(after: split)...].trimmingCharacters(in: CharacterSet(charactersIn: " \t="))
            if value.hasPrefix("\""), value.hasSuffix("\""), value.count >= 2 { value = String(value.dropFirst().dropLast()) }

            if key == "host" {
                blocks.append((value.split(separator: " ").map(String.init), [:]))
            } else if key == "match" {
                // Options under Match belong to a condition we cannot evaluate; park them out of the way.
                blocks.append(([], [:]))
            } else if !blocks.isEmpty, blocks[blocks.count - 1].options[key] == nil {
                // ssh uses the first value it sees for an option.
                blocks[blocks.count - 1].options[key] = value
            }
        }

        let defaults = blocks.filter { $0.patterns == ["*"] }.reduce(into: [String: String]()) { result, block in
            result.merge(block.options) { first, _ in first }
        }
        var hosts: [SSHConfigHost] = []
        var seen = Set<String>()
        for block in blocks {
            for alias in block.patterns where !alias.contains("*") && !alias.contains("?") && !alias.hasPrefix("!") {
                guard seen.insert(alias).inserted else { continue }
                func option(_ key: String) -> String { block.options[key] ?? defaults[key] ?? "" }
                hosts.append(SSHConfigHost(
                    alias: alias,
                    hostName: option("hostname").isEmpty ? alias : option("hostname"),
                    user: option("user"),
                    port: Int(option("port")) ?? 22,
                    identityFile: option("identityfile"),
                    // A chain "a,b" jumps through several hosts; the last one is the one that reaches the target.
                    proxyJump: option("proxyjump").split(separator: ",").last.map(String.init) ?? ""
                ))
            }
        }
        return hosts
    }
}
