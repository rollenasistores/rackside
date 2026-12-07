import Foundation

/// Quotes a string so a POSIX shell reads it as one literal word.
public func shellQuote(_ value: String) -> String {
    "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
}

/// The shell commands Rackside runs on a server. Everything the app knows about a server
/// comes from the output of these; nothing is installed on the remote side.
public enum RemoteCommands {

    public static let stats = """
    echo '##HOST'; hostname
    echo '##OS'; (. /etc/os-release 2>/dev/null && echo "$PRETTY_NAME") || uname -s
    echo '##KERNEL'; uname -r
    echo '##UPTIME'; cat /proc/uptime
    echo '##LOAD'; cat /proc/loadavg
    echo '##NCPU'; nproc 2>/dev/null || grep -c ^processor /proc/cpuinfo
    echo '##CPU'; head -n 1 /proc/stat
    echo '##MEM'; grep -E '^(MemTotal|MemFree|MemAvailable|Buffers|Cached|SwapTotal|SwapFree):' /proc/meminfo
    echo '##DISK'; df -kP -x tmpfs -x devtmpfs -x squashfs -x efivarfs 2>/dev/null || df -kP
    echo '##NET'; cat /proc/net/dev
    """

    public static let processes = "ps -eo pid=,user=,pcpu=,pmem=,rss=,args= --sort=-pcpu"

    public static func kill(pid: Int, force: Bool) -> String {
        "kill -\(force ? "KILL" : "TERM") \(pid)"
    }

    public static let services = """
    echo '##UNITS'; systemctl list-units --type=service --all --no-legend --no-pager --plain
    echo '##FILES'; systemctl list-unit-files --type=service --no-legend --no-pager
    """

    public enum ServiceAction: String, CaseIterable, Sendable {
        case start, stop, restart, enable, disable
    }

    public static func service(_ action: ServiceAction, unit: String) -> String {
        "systemctl \(action.rawValue) \(shellQuote(unit))"
    }

    public static func serviceLog(unit: String, lines: Int = 200) -> String {
        "journalctl -u \(shellQuote(unit)) -n \(lines) --no-pager -o short-iso"
    }

    // MARK: Docker

    public static let dockerContainers = "docker ps -a --no-trunc --format '{{json .}}'"
    public static let dockerImages = "docker images --format '{{json .}}'"
    public static let dockerVolumes = "docker volume ls --format '{{json .}}'"
    public static let dockerNetworks = "docker network ls --format '{{json .}}'"
    public static let dockerStats = "docker stats --no-stream --format '{{json .}}'"

    public enum ContainerAction: String, CaseIterable, Sendable {
        case start, stop, restart, remove = "rm"
    }

    public static func container(_ action: ContainerAction, id: String) -> String {
        "docker \(action.rawValue) \(shellQuote(id))"
    }

    public static func containerLogs(id: String, lines: Int = 300) -> String {
        "docker logs --tail \(lines) --timestamps \(shellQuote(id)) 2>&1"
    }

    public static func removeImage(id: String) -> String { "docker rmi \(shellQuote(id))" }
    public static func removeVolume(name: String) -> String { "docker volume rm \(shellQuote(name))" }
    public static func removeNetwork(id: String) -> String { "docker network rm \(shellQuote(id))" }
}
