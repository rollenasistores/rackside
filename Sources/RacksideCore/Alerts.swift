import Foundation

/// What a person wants to be told about.
public struct AlertSettings: Codable, Equatable, Sendable {
    public var enabled = true
    public var cpuPercent = 90.0
    public var memoryPercent = 90.0
    public var diskPercent = 90.0
    /// How long CPU or memory has to stay over its limit before it counts, in seconds.
    public var sustainSeconds = 60.0
    public var connection = true

    public init() {}

    public init(from decoder: Decoder) throws {
        // Settings saved by an older version keep working when a field is added.
        let values = try decoder.container(keyedBy: CodingKeys.self)
        enabled = try values.decodeIfPresent(Bool.self, forKey: .enabled) ?? true
        cpuPercent = try values.decodeIfPresent(Double.self, forKey: .cpuPercent) ?? 90
        memoryPercent = try values.decodeIfPresent(Double.self, forKey: .memoryPercent) ?? 90
        diskPercent = try values.decodeIfPresent(Double.self, forKey: .diskPercent) ?? 90
        sustainSeconds = try values.decodeIfPresent(Double.self, forKey: .sustainSeconds) ?? 60
        connection = try values.decodeIfPresent(Bool.self, forKey: .connection) ?? true
    }
}

public enum AlertKind: Hashable, Sendable {
    case cpu
    case memory
    case disk(String)
    case connection

    /// A few words for a list of what is wrong.
    public var label: String {
        switch self {
        case .cpu: "CPU is high"
        case .memory: "Memory is high"
        case .disk(let mount): "\(mount) is nearly full"
        case .connection: "Connection lost"
        }
    }
}

/// Something worth a notification: a problem starting, or one ending.
public struct AlertEvent: Equatable, Sendable {
    public let kind: AlertKind
    public let recovered: Bool
    public let title: String
    public let body: String
}

/// Turns a stream of readings from one server into alerts.
///
/// A reading over its limit raises an alert once, after it has stayed there for the time the
/// settings ask for. The alert ends when the reading falls clearly below the limit, so a value
/// hovering at the limit does not raise it again and again.
public struct AlertTracker: Sendable {
    /// How far below its limit a reading must fall before the alert ends, in percentage points.
    static let margin = 5.0

    private var over: [AlertKind: Date] = [:]
    public private(set) var active: Set<AlertKind> = []

    public init() {}

    public mutating func reset() {
        over = [:]
        active = []
    }

    public mutating func observe(
        server: String, cpu: Double?, memory: Double?, disks: [DiskUsage], at now: Date, settings: AlertSettings
    ) -> [AlertEvent] {
        guard settings.enabled else {
            // Switched off: forget the measurements, but keep a lost connection so its return is noticed.
            over = [:]
            active = active.filter { $0 == .connection }
            return []
        }
        var events: [AlertEvent] = []
        let lasting = Self.duration(settings.sustainSeconds)

        if let cpu {
            events += check(.cpu, cpu, limit: settings.cpuPercent, sustain: settings.sustainSeconds, at: now) { value, recovered in
                recovered
                    ? ("\(server): CPU is back to normal", "Now at \(Self.whole(value))%.")
                    : ("\(server): CPU at \(Self.whole(value))%", "Over \(Self.whole(settings.cpuPercent))%\(lasting).")
            }
        }
        if let memory {
            events += check(.memory, memory, limit: settings.memoryPercent, sustain: settings.sustainSeconds, at: now) { value, recovered in
                recovered
                    ? ("\(server): memory is back to normal", "Now at \(Self.whole(value))%.")
                    : ("\(server): memory at \(Self.whole(value))%", "Over \(Self.whole(settings.memoryPercent))%\(lasting).")
            }
        }
        for disk in disks {
            events += check(.disk(disk.mountPoint), disk.usedFraction * 100, limit: settings.diskPercent, sustain: 0, at: now) { value, recovered in
                recovered
                    ? ("\(server): \(disk.mountPoint) has room again", "Now \(Self.whole(value))% full.")
                    : ("\(server): \(disk.mountPoint) is \(Self.whole(value))% full", "\(Format.bytes(disk.availableBytes)) free.")
            }
        }
        // A disk that was unmounted cannot still be full.
        let mounted = Set(disks.map { AlertKind.disk($0.mountPoint) })
        for kind in active.union(over.keys) {
            if case .disk = kind, !mounted.contains(kind) {
                active.remove(kind)
                over[kind] = nil
            }
        }
        return events
    }

    public mutating func connection(lost: Bool, server: String, settings: AlertSettings) -> [AlertEvent] {
        if lost {
            guard !active.contains(.connection) else { return [] }
            active.insert(.connection)
            guard settings.enabled, settings.connection else { return [] }
            return [AlertEvent(kind: .connection, recovered: false, title: "\(server): connection lost", body: "Rackside is trying to reconnect.")]
        }
        guard active.remove(.connection) != nil, settings.enabled, settings.connection else { return [] }
        return [AlertEvent(kind: .connection, recovered: true, title: "\(server): connected again", body: "The connection is back.")]
    }

    private mutating func check(
        _ kind: AlertKind, _ value: Double, limit: Double, sustain: Double, at now: Date,
        describe: (Double, Bool) -> (String, String)
    ) -> [AlertEvent] {
        if value >= limit {
            let since = over[kind] ?? now
            over[kind] = since
            guard !active.contains(kind), now.timeIntervalSince(since) >= sustain else { return [] }
            active.insert(kind)
            let (title, body) = describe(value, false)
            return [AlertEvent(kind: kind, recovered: false, title: title, body: body)]
        }
        if active.contains(kind) {
            // With a very low limit the margin shrinks, so the alert can still end.
            guard value < limit - min(Self.margin, limit / 2) else { return [] }
            active.remove(kind)
            over[kind] = nil
            let (title, body) = describe(value, true)
            return [AlertEvent(kind: kind, recovered: true, title: title, body: body)]
        }
        over[kind] = nil
        return []
    }

    private static func whole(_ value: Double) -> Int { Int(value.rounded()) }

    static func duration(_ seconds: Double) -> String {
        if seconds < 1 { return "" }
        if seconds < 60 { return " for \(Int(seconds)) seconds" }
        let minutes = Int((seconds / 60).rounded())
        return minutes == 1 ? " for a minute" : " for \(minutes) minutes"
    }
}
