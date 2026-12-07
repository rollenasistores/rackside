import Foundation
import Testing
@testable import RacksideCore

@Suite struct SocketParserTests {
    @Test func parsesListeningSockets() {
        let output = """
        udp   UNCONN 0      0      127.0.0.53%lo:53         0.0.0.0:*    users:(("systemd-resolve",pid=50,fd=13))
        tcp   LISTEN 0      4096         0.0.0.0:22         0.0.0.0:*    users:(("sshd",pid=71,fd=3))
        tcp   LISTEN 0      4096            [::]:22            [::]:*    users:(("sshd",pid=71,fd=4))
        tcp   LISTEN 0      511                *:80               *:*    users:(("nginx",pid=900,fd=6),("nginx",pid=899,fd=6))
        tcp   LISTEN 0      128        127.0.0.1:5432       0.0.0.0:*
        """
        let sockets = Parsers.sockets(output)
        #expect(sockets.count == 5)
        #expect(sockets[0].localAddress == "127.0.0.53")
        #expect(sockets[0].localPort == "53")
        #expect(sockets[0].process == "systemd-resolve")
        #expect(!sockets[0].isPublic)
        #expect(sockets[1].pid == 71)
        #expect(sockets[1].isPublic)
        #expect(sockets[2].localAddress == "[::]")
        #expect(sockets[3].localAddress == "0.0.0.0")
        #expect(sockets[3].process == "nginx")
        #expect(sockets[3].pid == 900)
        #expect(sockets[4].process == "")
        #expect(sockets[4].pid == nil)
        #expect(sockets[4].portNumber == 5432)
    }

    @Test func parsesConnections() {
        let sockets = Parsers.sockets(#"tcp   ESTAB  0      0      192.168.215.2:22   192.168.215.1:54648 users:(("sshd",pid=214,fd=4))"#)
        #expect(sockets.first?.state == "ESTAB")
        #expect(sockets.first?.peer == "192.168.215.1:54648")
    }
}

@Suite struct CrontabTests {
    static let text = """
    # m h  dom mon dow   command
    MAILTO=ops@example.com
    0 3 * * * /usr/local/bin/backup.sh >> /var/log/backup.log 2>&1

    */5 * * * *\t/usr/bin/php /srv/app/artisan schedule:run
    @reboot /usr/local/bin/warm-cache
    #rackside-off 30 2 * * 0 /usr/bin/certbot renew
    # 0 0 * * * a plain comment, not a job
    """

    @Test func findsJobsAndLeavesTheRestAlone() {
        let crontab = Crontab(text: Self.text)
        let jobs = crontab.jobs
        #expect(jobs.map(\.schedule) == ["0 3 * * *", "*/5 * * * *", "@reboot", "30 2 * * 0"])
        #expect(jobs[0].command == "/usr/local/bin/backup.sh >> /var/log/backup.log 2>&1")
        #expect(jobs[1].command == "/usr/bin/php /srv/app/artisan schedule:run")
        #expect(jobs.map(\.enabled) == [true, true, true, false])
        #expect(crontab.text == Self.text + "\n")
    }

    @Test func editsKeepCommentsAndVariables() {
        var crontab = Crontab(text: Self.text)
        let certbot = crontab.jobs[3]
        crontab.update(certbot.id, schedule: certbot.schedule, command: certbot.command, enabled: true)
        crontab.remove(crontab.jobs[0].id)
        crontab.add(schedule: "@daily", command: "/bin/true")
        #expect(crontab.jobs.map(\.command) == [
            "/usr/bin/php /srv/app/artisan schedule:run", "/usr/local/bin/warm-cache", "/usr/bin/certbot renew", "/bin/true",
        ])
        #expect(crontab.jobs.map(\.enabled) == [true, true, true, true])
        #expect(crontab.text.contains("MAILTO=ops@example.com\n"))
        #expect(crontab.text.contains("# 0 0 * * * a plain comment, not a job\n"))
        #expect(crontab.text.hasSuffix("@daily /bin/true\n"))
    }

    @Test func emptyCrontab() {
        #expect(Crontab(text: "").jobs.isEmpty)
        #expect(Crontab(text: "").text == "")
        #expect(Crontab(text: "\n\n").lines.isEmpty)
    }

    @Test func validatesSchedules() {
        #expect(CronSchedule.isValid("*/5 * * * *"))
        #expect(CronSchedule.isValid("0 9-17 * * mon-fri"))
        #expect(CronSchedule.isValid("@reboot"))
        #expect(!CronSchedule.isValid("@sometimes"))
        #expect(!CronSchedule.isValid("* * * *"))
        #expect(!CronSchedule.isValid("* * * * * *"))
        #expect(!CronSchedule.isValid("0 3 * * *; rm -rf /"))
    }

    @Test func describesCommonSchedules() {
        #expect(CronSchedule.describe("* * * * *") == "Every minute")
        #expect(CronSchedule.describe("*/5 * * * *") == "Every 5 minutes")
        #expect(CronSchedule.describe("15 * * * *") == "Every hour at minute 15")
        #expect(CronSchedule.describe("0 3 * * *") == "Every day at 03:00")
        #expect(CronSchedule.describe("30 2 * * 0") == "Every Sunday at 02:30")
        #expect(CronSchedule.describe("0 9 * * 1-5") == "Weekdays at 09:00")
        #expect(CronSchedule.describe("0 3 1 * *") == "On day 1 of every month at 03:00")
        #expect(CronSchedule.describe("@reboot") == "When the server starts")
        #expect(CronSchedule.describe("0 3 1,15 * *") == nil)
    }
}

@Suite struct LogParserTests {
    @Test func parsesJournalJSON() {
        let output = """
        {"__REALTIME_TIMESTAMP":"1765137600000000","PRIORITY":"6","SYSLOG_IDENTIFIER":"sshd","MESSAGE":"Accepted publickey for root"}
        {"__REALTIME_TIMESTAMP":"1765137601500000","PRIORITY":"3","_SYSTEMD_UNIT":"nginx.service","MESSAGE":[72,105,255]}
        {"MESSAGE":null}
        not json
        """
        let entries = Parsers.journal(output)
        #expect(entries.count == 3)
        #expect(entries[0].source == "sshd")
        #expect(entries[0].message == "Accepted publickey for root")
        #expect(entries[0].date == Date(timeIntervalSince1970: 1_765_137_600))
        #expect(entries[0].level == "Info")
        #expect(entries[1].priority == 3)
        #expect(entries[1].source == "nginx.service")
        #expect(entries[1].message.hasPrefix("Hi"))
        #expect(entries[2].message == "")
        #expect(entries.map(\.id) == [0, 1, 2])
    }

    @Test func journalCommand() {
        #expect(RemoteCommands.journal(lines: 100, priority: .error, unit: "ssh.service")
            == "journalctl -n 100 --no-pager -o json -p err -u 'ssh.service'")
    }
}

@Suite struct AccountParserTests {
    static let output = """
    ##PASSWD
    root:x:0:0:root:/root:/bin/bash
    daemon:x:1:1:daemon:/usr/sbin:/usr/sbin/nologin
    nobody:x:65534:65534:nobody:/nonexistent:/usr/sbin/nologin
    dev:x:1001:1001:Dev Person,Room 1,,:/home/dev:/bin/bash
    deploy:x:1002:1002::/home/deploy:/bin/sh
    ##GROUP
    root:x:0:
    daemon:x:1:
    sudo:x:27:dev
    docker:x:999:dev,deploy
    dev:x:1001:
    deploy:x:1002:
    nogroup:x:65534:
    ##SHELLS
    /bin/sh
    /bin/bash
    """

    @Test func parsesUsersWithTheirGroups() {
        let accounts = Parsers.accounts(Self.output)
        #expect(accounts.users.map(\.name) == ["root", "daemon", "dev", "deploy", "nobody"])
        let dev = accounts.users[2]
        #expect(dev.fullName == "Dev Person")
        #expect(dev.groups == ["dev", "sudo", "docker"])
        #expect(dev.isAdmin)
        #expect(!dev.isSystem)
        #expect(dev.canLogin)
        #expect(!accounts.users[3].isAdmin)
        #expect(accounts.users[1].isSystem)
        #expect(!accounts.users[1].canLogin)
        #expect(accounts.users[4].isSystem)
        #expect(!accounts.users[0].isSystem)
        #expect(accounts.shells == ["/bin/sh", "/bin/bash"])
        #expect(accounts.groups.first { $0.name == "docker" }?.members == ["dev", "deploy"])
    }

    @Test func parsesPasswordStatus() {
        let status = Parsers.passwordStatus("root P 2026-01-01 0 99999 7 -1\ndev L 2026-01-01 0 99999 7 -1\nsvc NP 2026-01-01\n")
        #expect(status == ["root": false, "dev": true, "svc": false])
    }

    @Test func validatesNames() {
        #expect(Validate.accountName("deploy"))
        #expect(Validate.accountName("_svc-1"))
        #expect(!Validate.accountName("Deploy"))
        #expect(!Validate.accountName("1user"))
        #expect(!Validate.accountName("a b"))
        #expect(!Validate.accountName("x; rm -rf /"))
        #expect(!Validate.accountName(""))
    }

    @Test func userCommandsQuoteTheirArguments() {
        #expect(RemoteCommands.createUser(name: "deploy", fullName: "O'Brien", shell: "/bin/bash", createHome: true, admin: false)
            == "useradd -m -s '/bin/bash' -c 'O'\\''Brien' 'deploy'")
        #expect(RemoteCommands.updateUser(name: "dev", fullName: "", shell: "/bin/sh", groups: ["sudo", "docker"])
            == "usermod -c '' -s '/bin/sh' -G 'sudo,docker' 'dev'")
    }
}

@Suite struct PackageParserTests {
    @Test func mergesInstalledWithUpgrades() {
        let output = """
        ##INSTALLED
        ii \tbash\t5.2.21-2ubuntu4\tGNU Bourne Again SHell
        ii \tnginx\t1.24.0-2ubuntu7.1\tsmall, powerful, scalable web/proxy server
        rc \told-thing\t1.0\tremoved but configured
        ##UPGRADABLE
        Listing...
        nginx/noble-updates 1.24.0-2ubuntu7.5 amd64 [upgradable from: 1.24.0-2ubuntu7.1]
        """
        let packages = Parsers.packages(output)
        #expect(packages.map(\.name) == ["bash", "nginx"])
        #expect(packages[0].newVersion == nil)
        #expect(packages[0].summary == "GNU Bourne Again SHell")
        #expect(packages[1].newVersion == "1.24.0-2ubuntu7.5")
    }

    @Test func parsesSearchResults() {
        let results = Parsers.packageSearch("libhtp2 - HTTP normalizer - shared library\nhtop - interactive processes viewer\n")
        #expect(results.map(\.name) == ["htop", "libhtp2"])
        #expect(results[1].summary == "HTTP normalizer - shared library")

        let ranked = Parsers.packageSearch("libtree - a\ntreeview - b\ntree - c\ntreex - d\n", query: "tree", limit: 3)
        #expect(ranked.map(\.name) == ["tree", "treex", "treeview"])
    }

    @Test func validatesPackageNames() {
        #expect(Validate.packageName("libssl3"))
        #expect(Validate.packageName("g++"))
        #expect(Validate.packageName("libc6:arm64"))
        #expect(!Validate.packageName("nginx; reboot"))
        #expect(!Validate.packageName("-y"))
    }
}

@Suite struct ContainerSpecTests {
    @Test func buildsARunCommand() {
        var spec = ContainerSpec()
        spec.image = "nginx:latest"
        spec.name = "web"
        spec.ports = ["8080:80"]
        spec.environment = ["GREETING=it's fine", "MODE=prod"]
        spec.volumes = ["site:/usr/share/nginx/html"]
        #expect(spec.runCommand
            == "docker run -d --name 'web' --restart 'unless-stopped' -p '8080:80' -e 'GREETING=it'\\''s fine' -e 'MODE=prod' -v 'site:/usr/share/nginx/html' 'nginx:latest'")
    }

    @Test func minimalCommand() {
        var spec = ContainerSpec()
        spec.image = "redis:7"
        spec.restartPolicy = "no"
        spec.command = "redis-server --appendonly yes"
        #expect(spec.runCommand == "docker run -d 'redis:7' redis-server --appendonly yes")
    }
}

@Suite struct ServerCodingTests {
    @Test func loadsListsSavedBeforeGroupsExisted() throws {
        let json = #"[{"id":"11111111-1111-4111-8111-111111111111","name":"a","host":"h","port":2222,"username":"root","auth":"password","keyPath":"","tags":["x"]}]"#
        let servers = try JSONDecoder().decode([Server].self, from: Data(json.utf8))
        #expect(servers[0].group == "")
        #expect(servers[0].port == 2222)
        #expect(servers[0].auth == .password)
        let again = try JSONDecoder().decode([Server].self, from: JSONEncoder().encode(servers))
        #expect(again == servers)
    }
}

@Suite struct SystemCronTests {
    @Test func readsJobsWithTheirUserAndFile() {
        let output = """
        ##FILE /etc/crontab
        SHELL=/bin/sh
        # m h dom mon dow user\tcommand
        17 *\t* * *\troot\tcd / && run-parts --report /etc/cron.hourly

        ##FILE /etc/cron.d/e2scrub_all
        30 3 * * 0 root test -e /run/systemd/system || /sbin/e2scrub_all_cron
        """
        let jobs = Parsers.systemCron(output)
        #expect(jobs.map(\.file) == ["/etc/crontab", "/etc/cron.d/e2scrub_all"])
        #expect(jobs.map(\.user) == ["root", "root"])
        #expect(jobs[0].command == "cd / && run-parts --report /etc/cron.hourly")
        #expect(jobs[1].schedule == "30 3 * * 0")
    }
}

@Suite struct SSHConfigTests {
    @Test func readsHostsAndDefaults() {
        let hosts = SSHConfig.parse("""
        Host *
          User deploy
          IdentityFile ~/.ssh/id_ed25519

        Host web
          HostName 203.0.113.5
          Port 2200
          ProxyJump first,bastion

        Host db bastion
          User=admin

        Host *.internal
          User nobody
        """)
        #expect(hosts.map(\.alias) == ["web", "db", "bastion"])
        #expect(hosts[0].hostName == "203.0.113.5")
        #expect(hosts[0].port == 2200)
        #expect(hosts[0].user == "deploy")
        #expect(hosts[0].identityFile == "~/.ssh/id_ed25519")
        #expect(hosts[0].proxyJump == "bastion")
        #expect(hosts[1].hostName == "db")
        #expect(hosts[1].user == "admin")
        #expect(hosts[1].port == 22)
    }
}

@Suite struct PackageManagerTests {
    @Test func buildsCommandsForEachManager() {
        #expect(PackageManager.apt.install("htop").hasSuffix("apt-get -y install 'htop'"))
        #expect(PackageManager.dnf.install("htop") == "LC_ALL=C dnf -y install 'htop'")
        #expect(PackageManager.dnf.refresh.hasSuffix("makecache"))
        #expect(PackageManager.dnf.search("tree").contains("'*tree*'"))
    }
}
