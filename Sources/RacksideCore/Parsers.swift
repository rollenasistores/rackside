import Foundation

/// Parsers for the text that `RemoteCommands` produce. Pure functions, no I/O.
public enum Parsers {

    // MARK: Stats

    /// Splits output made of `##NAME` marker lines into `[NAME: lines]`.
    static func sections(_ output: String) -> [String: [String]] {
        var result: [String: [String]] = [:]
        var current: String?
        for line in output.split(separator: "\n", omittingEmptySubsequences: false) {
            if line.hasPrefix("##") {
                current = String(line.dropFirst(2))
                result[current!] = []
            } else if let current {
                result[current, default: []].append(String(line))
            }
        }
        return result
    }

    private static func fields(_ line: String) -> [String] {
        line.split(whereSeparator: { $0 == " " || $0 == "\t" }).map(String.init)
    }

    public static func stats(_ output: String) -> StatsSample {
        let s = sections(output)
        var sample = StatsSample()
        func first(_ key: String) -> String {
            (s[key]?.first { !$0.isEmpty } ?? "").trimmingCharacters(in: .whitespaces)
        }

        sample.hostname = first("HOST")
        sample.os = first("OS")
        sample.kernel = first("KERNEL")
        sample.uptimeSeconds = Double(fields(first("UPTIME")).first ?? "") ?? 0
        sample.load = fields(first("LOAD")).prefix(3).compactMap(Double.init)
        sample.cpuCount = max(1, Int(first("NCPU")) ?? 1)

        // "cpu  user nice system idle iowait irq softirq steal guest guest_nice"
        let cpu = fields(first("CPU")).dropFirst().compactMap { UInt64($0) }
        if cpu.count >= 4 {
            let idle = cpu[3] + (cpu.count > 4 ? cpu[4] : 0)
            // guest time is already counted in user time, so only sum the first 8 columns.
            sample.cpu = CPUTimes(idle: idle, total: cpu.prefix(8).reduce(0, +))
        }

        var mem: [String: UInt64] = [:]
        for line in s["MEM"] ?? [] {
            let parts = fields(line)
            guard parts.count >= 2, let kb = UInt64(parts[1]) else { continue }
            mem[parts[0].trimmingCharacters(in: CharacterSet(charactersIn: ":"))] = kb * 1024
        }
        sample.memoryTotalBytes = mem["MemTotal"] ?? 0
        // MemAvailable is missing on very old kernels; fall back to free + reclaimable caches.
        sample.memoryAvailableBytes = mem["MemAvailable"]
            ?? ((mem["MemFree"] ?? 0) + (mem["Buffers"] ?? 0) + (mem["Cached"] ?? 0))
        sample.swapTotalBytes = mem["SwapTotal"] ?? 0
        sample.swapFreeBytes = mem["SwapFree"] ?? 0

        // `df -kP`: Filesystem 1024-blocks Used Available Capacity Mounted-on
        var disks: [String: DiskUsage] = [:]
        for line in (s["DISK"] ?? []).dropFirst() {
            let parts = fields(line)
            guard parts.count >= 6,
                  let total = UInt64(parts[1]), let used = UInt64(parts[2]), let available = UInt64(parts[3]),
                  total > 0
            else { continue }
            let mount = parts[5...].joined(separator: " ")
            guard !isNoiseMount(mount) else { continue }
            let disk = DiskUsage(
                filesystem: parts[0],
                totalBytes: total * 1024,
                usedBytes: used * 1024,
                availableBytes: available * 1024,
                mountPoint: mount
            )
            // The same filesystem can be mounted more than once (bind mounts); keep the shortest path.
            if let existing = disks[parts[0]], existing.mountPoint.count <= mount.count { continue }
            disks[parts[0]] = disk
        }
        sample.disks = disks.values.sorted { $0.mountPoint < $1.mountPoint }

        // /proc/net/dev: "  eth0: rxbytes rxpackets ... (8 rx columns) txbytes ..."
        for line in s["NET"] ?? [] {
            guard let colon = line.firstIndex(of: ":") else { continue }
            let name = line[..<colon].trimmingCharacters(in: .whitespaces)
            if name == "lo" { continue }
            let values = fields(String(line[line.index(after: colon)...])).compactMap { UInt64($0) }
            guard values.count >= 9 else { continue }
            sample.network.receivedBytes += values[0]
            sample.network.sentBytes += values[8]
        }
        return sample
    }

    /// Mounts that are container plumbing, not disks a person manages.
    static func isNoiseMount(_ mount: String) -> Bool {
        let prefixes = ["/var/lib/docker/", "/var/lib/containers/", "/var/lib/kubelet/", "/run/", "/snap/", "/sys/", "/proc/", "/dev/"]
        let files: Set<String> = ["/etc/hosts", "/etc/hostname", "/etc/resolv.conf"]
        return files.contains(mount) || prefixes.contains { mount.hasPrefix($0) }
    }

    // MARK: Processes

    /// Parses `ps -eo pid=,user=,pcpu=,pmem=,rss=,args=`.
    public static func processes(_ output: String) -> [RemoteProcess] {
        output.split(separator: "\n").compactMap { line in
            let parts = line.split(separator: " ", maxSplits: 5, omittingEmptySubsequences: true)
            guard parts.count == 6,
                  let pid = Int(parts[0]),
                  let cpu = Double(parts[2]),
                  let mem = Double(parts[3]),
                  let rssKB = UInt64(parts[4])
            else { return nil }
            return RemoteProcess(
                pid: pid,
                user: String(parts[1]),
                cpuPercent: cpu,
                memoryPercent: mem,
                residentBytes: rssKB * 1024,
                command: parts[5].trimmingCharacters(in: .whitespaces)
            )
        }
    }

    // MARK: Services

    /// Merges `systemctl list-units` (after `##UNITS`) with `systemctl list-unit-files` (after `##FILES`).
    public static func services(_ output: String) -> [SystemService] {
        let s = sections(output)
        var enablement: [String: String] = [:]
        for line in s["FILES"] ?? [] {
            let parts = fields(line)
            if parts.count >= 2 { enablement[parts[0]] = parts[1] }
        }

        var services: [SystemService] = []
        var seen = Set<String>()
        for line in s["UNITS"] ?? [] {
            // Failed units are prefixed with a bullet even with --plain on some systemd versions.
            let parts = fields(line).filter { $0 != "●" && $0 != "*" }
            guard parts.count >= 4, parts[0].hasSuffix(".service") else { continue }
            seen.insert(parts[0])
            services.append(SystemService(
                unit: parts[0],
                load: parts[1],
                active: parts[2],
                sub: parts[3],
                description: parts.dropFirst(4).joined(separator: " "),
                enablement: enablement[parts[0]] ?? ""
            ))
        }
        // Units that are installed but not loaded only appear in list-unit-files.
        for (unit, state) in enablement where !seen.contains(unit) && !unit.contains("@.") {
            services.append(SystemService(
                unit: unit, load: "not-loaded", active: "inactive", sub: "dead", description: "", enablement: state
            ))
        }
        return services.sorted { $0.unit.localizedCaseInsensitiveCompare($1.unit) == .orderedAscending }
    }

    // MARK: Docker

    /// Docker's `--format '{{json .}}'` prints one JSON object per line.
    static func jsonLines(_ output: String) -> [[String: String]] {
        output.split(separator: "\n").compactMap { line in
            guard let data = line.data(using: .utf8),
                  let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
            else { return nil }
            return object.mapValues { value in (value as? String) ?? "\(value)" }
        }
    }

    public static func containers(_ output: String) -> [DockerContainer] {
        jsonLines(output).map {
            DockerContainer(
                id: $0["ID"] ?? "",
                name: $0["Names"] ?? "",
                image: $0["Image"] ?? "",
                state: $0["State"] ?? "",
                status: $0["Status"] ?? "",
                ports: $0["Ports"] ?? ""
            )
        }
    }

    public static func images(_ output: String) -> [DockerImage] {
        jsonLines(output).map {
            DockerImage(
                id: $0["ID"] ?? "",
                repository: $0["Repository"] ?? "",
                tag: $0["Tag"] ?? "",
                size: $0["Size"] ?? "",
                created: $0["CreatedSince"] ?? ""
            )
        }
    }

    public static func volumes(_ output: String) -> [DockerVolume] {
        jsonLines(output).map { DockerVolume(name: $0["Name"] ?? "", driver: $0["Driver"] ?? "") }
    }

    public static func networks(_ output: String) -> [DockerNetwork] {
        jsonLines(output).map {
            DockerNetwork(id: $0["ID"] ?? "", name: $0["Name"] ?? "", driver: $0["Driver"] ?? "", scope: $0["Scope"] ?? "")
        }
    }

    /// Keyed by container name.
    public static func dockerStats(_ output: String) -> [String: DockerStats] {
        var result: [String: DockerStats] = [:]
        for row in jsonLines(output) {
            guard let name = row["Name"] else { continue }
            result[name] = DockerStats(
                cpu: row["CPUPerc"] ?? "",
                memoryUsage: row["MemUsage"] ?? "",
                memoryPercent: row["MemPerc"] ?? ""
            )
        }
        return result
    }
}
