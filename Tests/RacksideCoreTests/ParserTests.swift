import Testing
@testable import RacksideCore

@Suite struct StatsParserTests {
    static let output = """
    ##HOST
    web-1
    ##OS
    Ubuntu 24.04.1 LTS
    ##KERNEL
    6.8.0-45-generic
    ##UPTIME
    93784.21 180000.00
    ##LOAD
    0.52 0.40 0.31 1/312 4242
    ##NCPU
    4
    ##CPU
    cpu  1000 50 500 8000 200 0 50 0 0 0
    ##MEM
    MemTotal:        8000000 kB
    MemFree:         1000000 kB
    MemAvailable:    6000000 kB
    Buffers:          200000 kB
    Cached:          3000000 kB
    SwapTotal:       2000000 kB
    SwapFree:        1500000 kB
    ##DISK
    Filesystem     1024-blocks    Used Available Capacity Mounted on
    /dev/vda1         80000000 20000000  60000000      25% /
    /dev/vda15          106858     6186    100673       6% /boot/efi
    /dev/vda1         80000000 20000000  60000000      25% /etc/hosts
    overlay           80000000 20000000  60000000      25% /var/lib/docker/overlay2/abc/merged
    /dev/sdb1        100000000 95000000   5000000      95% /mnt/my data
    ##NET
    Inter-|   Receive                                                |  Transmit
     face |bytes    packets errs drop fifo frame compressed multicast|bytes    packets errs drop fifo colls carrier compressed
        lo:  999999    1000    0    0    0     0          0         0   999999    1000    0    0    0     0       0          0
      eth0: 5000000   40000    0    0    0     0          0         0  2000000   30000    0    0    0     0       0          0
      eth1:  100000     500    0    0    0     0          0         0    50000     400    0    0    0     0       0          0
    """

    @Test func readsIdentityAndLoad() {
        let sample = Parsers.stats(Self.output)
        #expect(sample.hostname == "web-1")
        #expect(sample.os == "Ubuntu 24.04.1 LTS")
        #expect(sample.kernel == "6.8.0-45-generic")
        #expect(sample.uptimeSeconds == 93784.21)
        #expect(sample.load == [0.52, 0.40, 0.31])
        #expect(sample.cpuCount == 4)
    }

    @Test func readsMemory() {
        let sample = Parsers.stats(Self.output)
        #expect(sample.memoryTotalBytes == 8_000_000 * 1024)
        #expect(sample.memoryUsedBytes == 2_000_000 * 1024)
        #expect(sample.memoryUsedFraction == 0.25)
        #expect(sample.swapUsedBytes == 500_000 * 1024)
    }

    @Test func fallsBackWhenMemAvailableIsMissing() {
        let sample = Parsers.stats("##MEM\nMemTotal: 1000 kB\nMemFree: 100 kB\nBuffers: 50 kB\nCached: 250 kB\n")
        #expect(sample.memoryAvailableBytes == 400 * 1024)
    }

    @Test func keepsRealDisksOnly() {
        let disks = Parsers.stats(Self.output).disks
        #expect(disks.map(\.mountPoint) == ["/", "/boot/efi", "/mnt/my data"])
        #expect(disks[0].usedFraction == 0.25)
        #expect(disks[2].usedFraction == 0.95)
    }

    @Test func sumsNetworkCountersWithoutLoopback() {
        let network = Parsers.stats(Self.output).network
        #expect(network.receivedBytes == 5_100_000)
        #expect(network.sentBytes == 2_050_000)
    }

    @Test func cpuUsageComesFromTwoSamples() {
        let first = Parsers.stats(Self.output).cpu
        #expect(first == CPUTimes(idle: 8200, total: 9800))
        // 1000 more ticks, 250 of them idle: 75% busy.
        let second = CPUTimes(idle: 8450, total: 10800)
        #expect(second.usage(since: first) == 75)
        #expect(first.usage(since: first) == nil)
    }

    @Test func emptyOutputDoesNotCrash() {
        let sample = Parsers.stats("")
        #expect(sample.disks.isEmpty)
        #expect(sample.cpuCount == 1)
    }
}

@Suite struct ProcessParserTests {
    @Test func parsesRows() {
        let output = """
              1 root      0.1  0.0 11328 /sbin/init
           4821 www-data 12.5  3.2 262144 nginx: worker process
             22 root      0.0  0.0     0 [kworker/0:1-events]
            900 dev       1.0  0.5  4096 /usr/bin/python3 /srv/app/main.py --port 8000
        garbage line
        """
        let processes = Parsers.processes(output)
        #expect(processes.count == 4)
        #expect(processes[1].pid == 4821)
        #expect(processes[1].user == "www-data")
        #expect(processes[1].cpuPercent == 12.5)
        #expect(processes[1].residentBytes == 262_144 * 1024)
        #expect(processes[1].command == "nginx: worker process")
        #expect(processes.map(\.name) == ["init", "nginx", "[kworker/0:1-events]", "python3"])
    }
}

@Suite struct ServiceParserTests {
    static let output = """
    ##UNITS
    cron.service        loaded    active   running Regular background program processing daemon
    ● nginx.service     loaded    failed   failed  A high performance web server
    auditd.service      not-found inactive dead    auditd.service
    ssh.service         loaded    active   running OpenBSD Secure Shell server
    ##FILES
    cron.service                 enabled         enabled
    nginx.service                disabled        enabled
    ssh.service                  enabled         enabled
    getty@.service               enabled         enabled
    rescue.service               static          -
    """

    @Test func mergesUnitsWithEnablement() {
        let services = Parsers.services(Self.output)
        #expect(services.map(\.name) == ["auditd", "cron", "nginx", "rescue", "ssh"])
        let nginx = services[2]
        #expect(nginx.isFailed)
        #expect(nginx.enablement == "disabled")
        #expect(nginx.description == "A high performance web server")
        #expect(services[1].isRunning)
        #expect(services[3].load == "not-loaded")
        #expect(services[0].enablement == "")
    }
}

@Suite struct DockerParserTests {
    @Test func parsesContainers() {
        let output = """
        {"Command":"\\"docker-entrypoint.s…\\"","ID":"3f2a9c","Image":"postgres:16","Names":"db","Ports":"0.0.0.0:5432->5432/tcp","State":"running","Status":"Up 2 hours"}
        {"ID":"9b1d","Image":"redis:7","Names":"cache","Ports":"","State":"exited","Status":"Exited (0) 3 days ago"}
        not json
        """
        let containers = Parsers.containers(output)
        #expect(containers.count == 2)
        #expect(containers[0].name == "db")
        #expect(containers[0].isRunning)
        #expect(containers[0].ports == "0.0.0.0:5432->5432/tcp")
        #expect(!containers[1].isRunning)
    }

    @Test func parsesStatsByName() {
        let stats = Parsers.dockerStats(#"{"CPUPerc":"1.25%","MemPerc":"3.10%","MemUsage":"120MiB / 3.8GiB","Name":"db"}"#)
        #expect(stats["db"] == DockerStats(cpu: "1.25%", memoryUsage: "120MiB / 3.8GiB", memoryPercent: "3.10%"))
    }

    @Test func parsesImagesVolumesNetworks() {
        let images = Parsers.images(#"{"CreatedSince":"2 weeks ago","ID":"abc123","Repository":"nginx","Size":"192MB","Tag":"latest"}"#)
        #expect(images.first?.reference == "nginx:latest")
        #expect(Parsers.volumes(#"{"Driver":"local","Name":"pgdata"}"#).first?.name == "pgdata")
        #expect(Parsers.networks(#"{"Driver":"bridge","ID":"f00","Name":"bridge","Scope":"local"}"#).first?.driver == "bridge")
    }
}

@Suite struct FormattingTests {
    @Test func bytes() {
        #expect(Format.bytes(512) == "512 B")
        #expect(Format.bytes(1536) == "1.5 KB")
        #expect(Format.bytes(8 * 1024 * 1024 * 1024) == "8.0 GB")
        #expect(Format.bytes(250 * 1024 * 1024) == "250 MB")
    }

    @Test func uptime() {
        #expect(Format.uptime(93784) == "1d 2h")
        #expect(Format.uptime(3700) == "1h 1m")
        #expect(Format.uptime(125) == "2m")
    }

    @Test func paths() {
        #expect(RemotePath.join("/", "etc") == "/etc")
        #expect(RemotePath.join("/etc", "hosts") == "/etc/hosts")
        #expect(RemotePath.parent("/etc/nginx") == "/etc")
        #expect(RemotePath.parent("/etc") == "/")
        #expect(RemotePath.parent("/") == "/")
    }

    @Test func shellQuoting() {
        #expect(shellQuote("plain") == "'plain'")
        #expect(shellQuote("it's; rm -rf /") == "'it'\\''s; rm -rf /'")
    }
}
