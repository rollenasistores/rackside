import Foundation
import Testing
@testable import RacksideCore

@Suite struct AlertTests {
    private let start = Date(timeIntervalSince1970: 1_000_000)
    private func at(_ seconds: Double) -> Date { start.addingTimeInterval(seconds) }

    private func disk(_ mount: String, used: UInt64, free: UInt64) -> DiskUsage {
        DiskUsage(filesystem: "/dev/vda1", totalBytes: used + free, usedBytes: used, availableBytes: free, mountPoint: mount)
    }

    @Test func cpuMustStayHighBeforeItIsReported() {
        var tracker = AlertTracker()
        let settings = AlertSettings()
        func cpu(_ value: Double, _ seconds: Double) -> [AlertEvent] {
            tracker.observe(server: "web-01", cpu: value, memory: 20, disks: [], at: at(seconds), settings: settings)
        }
        #expect(cpu(97, 0).isEmpty)
        #expect(cpu(96, 30).isEmpty)
        let raised = cpu(98, 60)
        #expect(raised.map(\.title) == ["web-01: CPU at 98%"])
        #expect(raised.first?.body == "Over 90% for a minute.")
        #expect(tracker.active == [.cpu])
        // Reported once, not on every reading.
        #expect(cpu(99, 62).isEmpty)
    }

    @Test func aDipStartsTheClockAgain() {
        var tracker = AlertTracker()
        let settings = AlertSettings()
        #expect(tracker.observe(server: "s", cpu: 95, memory: nil, disks: [], at: at(0), settings: settings).isEmpty)
        #expect(tracker.observe(server: "s", cpu: 40, memory: nil, disks: [], at: at(40), settings: settings).isEmpty)
        #expect(tracker.observe(server: "s", cpu: 95, memory: nil, disks: [], at: at(70), settings: settings).isEmpty)
        #expect(tracker.observe(server: "s", cpu: 95, memory: nil, disks: [], at: at(131), settings: settings).count == 1)
    }

    @Test func recoveryNeedsAClearDrop() {
        var tracker = AlertTracker()
        var settings = AlertSettings()
        settings.sustainSeconds = 0
        #expect(tracker.observe(server: "s", cpu: 95, memory: nil, disks: [], at: at(0), settings: settings).count == 1)
        // Just under the limit is not yet "back to normal".
        #expect(tracker.observe(server: "s", cpu: 88, memory: nil, disks: [], at: at(2), settings: settings).isEmpty)
        #expect(tracker.active == [.cpu])
        // And going back over does not report it a second time.
        #expect(tracker.observe(server: "s", cpu: 95, memory: nil, disks: [], at: at(4), settings: settings).isEmpty)
        let recovered = tracker.observe(server: "s", cpu: 12, memory: nil, disks: [], at: at(6), settings: settings)
        #expect(recovered == [AlertEvent(kind: .cpu, recovered: true, title: "s: CPU is back to normal", body: "Now at 12%.")])
        #expect(tracker.active.isEmpty)
    }

    @Test func aLowLimitCanStillRecover() {
        var tracker = AlertTracker()
        var settings = AlertSettings()
        settings.cpuPercent = 4
        settings.sustainSeconds = 0
        #expect(tracker.observe(server: "s", cpu: 50, memory: nil, disks: [], at: at(0), settings: settings).count == 1)
        #expect(tracker.observe(server: "s", cpu: 3, memory: nil, disks: [], at: at(2), settings: settings).isEmpty)
        #expect(tracker.observe(server: "s", cpu: 1, memory: nil, disks: [], at: at(4), settings: settings).map(\.recovered) == [true])
    }

    @Test func aFullDiskIsReportedAtOnce() {
        var tracker = AlertTracker()
        let settings = AlertSettings()
        let full = disk("/", used: 93_000_000_000, free: 7_000_000_000)
        let events = tracker.observe(server: "db", cpu: nil, memory: 10, disks: [full, disk("/data", used: 1, free: 99)], at: at(0), settings: settings)
        #expect(events.map(\.title) == ["db: / is 93% full"])
        #expect(events.first?.body.hasSuffix("free.") == true)
        #expect(tracker.active == [.disk("/")])

        let roomy = disk("/", used: 50, free: 50)
        #expect(tracker.observe(server: "db", cpu: nil, memory: 10, disks: [roomy], at: at(5), settings: settings).map(\.title) == ["db: / has room again"])
    }

    @Test func anUnmountedDiskIsForgotten() {
        var tracker = AlertTracker()
        let settings = AlertSettings()
        _ = tracker.observe(server: "s", cpu: nil, memory: nil, disks: [disk("/mnt", used: 99, free: 1)], at: at(0), settings: settings)
        #expect(tracker.active == [.disk("/mnt")])
        #expect(tracker.observe(server: "s", cpu: nil, memory: nil, disks: [], at: at(2), settings: settings).isEmpty)
        #expect(tracker.active.isEmpty)
    }

    @Test func connectionLostAndBack() {
        var tracker = AlertTracker()
        let settings = AlertSettings()
        #expect(tracker.connection(lost: false, server: "s", settings: settings).isEmpty)
        #expect(tracker.connection(lost: true, server: "s", settings: settings).map(\.title) == ["s: connection lost"])
        #expect(tracker.connection(lost: true, server: "s", settings: settings).isEmpty)
        #expect(tracker.connection(lost: false, server: "s", settings: settings).map(\.title) == ["s: connected again"])
    }

    @Test func nothingIsReportedWhenSwitchedOff() {
        var tracker = AlertTracker()
        var settings = AlertSettings()
        settings.enabled = false
        settings.sustainSeconds = 0
        #expect(tracker.observe(server: "s", cpu: 99, memory: 99, disks: [disk("/", used: 99, free: 1)], at: at(0), settings: settings).isEmpty)
        #expect(tracker.connection(lost: true, server: "s", settings: settings).isEmpty)
        #expect(tracker.active == [.connection])

        settings.enabled = true
        settings.connection = false
        #expect(tracker.connection(lost: false, server: "s", settings: settings).isEmpty)
        #expect(tracker.active.isEmpty)
    }

    @Test func settingsFromAnOlderVersionStillLoad() throws {
        let settings = try JSONDecoder().decode(AlertSettings.self, from: Data(#"{"cpuPercent":75}"#.utf8))
        #expect(settings.cpuPercent == 75)
        #expect(settings.enabled)
        #expect(settings.sustainSeconds == 60)
    }

    @Test func durationsReadNaturally() {
        #expect(AlertTracker.duration(0) == "")
        #expect(AlertTracker.duration(30) == " for 30 seconds")
        #expect(AlertTracker.duration(60) == " for a minute")
        #expect(AlertTracker.duration(300) == " for 5 minutes")
    }
}
