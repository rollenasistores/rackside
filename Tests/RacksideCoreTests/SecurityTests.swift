import Foundation
import Testing
@testable import RacksideCore

@Suite struct FirewallTests {
    private let active = """
    Status: active

         To                         Action      From
         --                         ------      ----
    [ 1] 22/tcp                     ALLOW IN    Anywhere                  
    [ 2] 8080/tcp                   LIMIT IN    10.1.0.0/16                # staging app
    [ 3] 3306                       DENY IN     Anywhere                  
    [ 4] 53/udp                     ALLOW OUT   Anywhere                   (out)
    [ 5] 6000:6010/tcp              ALLOW IN    Anywhere                  
    [ 6] 22/tcp (v6)                ALLOW IN    Anywhere (v6)             
    [10] 53/udp (v6)                ALLOW OUT   Anywhere (v6)              (out)

    @@defaults
    Default: deny (incoming), allow (outgoing), deny (routed)
    """

    @Test func readsTheRules() {
        let status = Parsers.firewall(active)
        #expect(status.active)
        #expect(status.defaults == "deny (incoming), allow (outgoing), deny (routed)")
        #expect(status.rules.map(\.number) == [1, 2, 3, 4, 5, 6, 10])
        #expect(status.rules[0] == FirewallRule(number: 1, target: "22/tcp", action: "ALLOW", direction: "IN", source: "Anywhere", comment: ""))
        #expect(status.rules[1] == FirewallRule(number: 2, target: "8080/tcp", action: "LIMIT", direction: "IN", source: "10.1.0.0/16", comment: "staging app"))
        #expect(status.rules[3].direction == "OUT")
        #expect(status.rules[3].source == "Anywhere")
        #expect(status.rules[5].isIPv6)
        #expect(status.rules[5].source == "Anywhere (v6)")
    }

    @Test func readsAFirewallThatIsOff() {
        let status = Parsers.firewall("Status: inactive\n")
        #expect(!status.active)
        #expect(status.rules.isEmpty)
    }

    @Test func knowsWhetherSSHGetsIn() {
        let status = Parsers.firewall(active)
        #expect(status.allowsIncoming(port: 22))
        #expect(status.allowsIncoming(port: 6005))
        // Limited to one network, denied, outgoing only, or not listed at all.
        #expect(!status.allowsIncoming(port: 8080))
        #expect(!status.allowsIncoming(port: 3306))
        #expect(!status.allowsIncoming(port: 53))
        #expect(!status.allowsIncoming(port: 2222))
        let list = FirewallRule(number: 1, target: "80,443/tcp", action: "ALLOW", direction: "IN", source: "Anywhere", comment: "")
        #expect(list.allowsIncoming(port: 443))
        let udp = FirewallRule(number: 1, target: "22/udp", action: "ALLOW", direction: "IN", source: "Anywhere", comment: "")
        #expect(!udp.allowsIncoming(port: 22))
        let bare = FirewallRule(number: 1, target: "22", action: "LIMIT", direction: "IN", source: "Anywhere", comment: "")
        #expect(bare.allowsIncoming(port: 22))
    }

    @Test func buildsCommands() {
        var draft = FirewallRuleDraft()
        draft.port = " 443 "
        #expect(draft.problem == nil)
        #expect(RemoteCommands.firewallAdd(draft) == "ufw allow from any to any port 443 proto tcp")

        draft.action = .limit
        draft.source = "10.0.0.0/8"
        draft.comment = "office"
        #expect(RemoteCommands.firewallAdd(draft) == "ufw limit from 10.0.0.0/8 to any port 443 proto tcp comment 'office'")

        draft = FirewallRuleDraft()
        draft.action = .deny
        draft.port = "3306"
        draft.proto = .any
        #expect(RemoteCommands.firewallAdd(draft) == "ufw deny from any to any port 3306")
        #expect(RemoteCommands.firewallDelete(rule: 4) == "ufw --force delete 4")
        #expect(RemoteCommands.firewallAllowSSH(port: 2222) == "ufw allow 2222/tcp comment 'SSH'")
    }

    @Test func refusesWhatCouldNotBeARule() {
        func problem(_ change: (inout FirewallRuleDraft) -> Void) -> Bool {
            var draft = FirewallRuleDraft()
            draft.port = "80"
            change(&draft)
            return draft.problem != nil
        }
        #expect(!problem { _ in })
        #expect(!problem { $0.port = "80,443" })
        #expect(!problem { $0.port = "6000:6010" })
        #expect(!problem { $0.source = "2001:db8::/32" })
        #expect(problem { $0.port = "" })
        #expect(problem { $0.port = "0" })
        #expect(problem { $0.port = "70000" })
        #expect(problem { $0.port = "80; reboot" })
        #expect(problem { $0.port = "90:80" })
        #expect(problem { $0.port = "80,,443" })
        #expect(problem { $0.port = "80,443"; $0.proto = .any })
        #expect(problem { $0.source = "any; reboot" })
        #expect(problem { $0.source = "$(id)" })
        #expect(problem { $0.source = "abc" })
        #expect(problem { $0.comment = "it's" })
    }
}

@Suite struct CertificateTests {
    private let output = """
    @@certbot
    @@file /etc/letsencrypt/live/shop.example.test/cert.pem
    subject=CN=shop.example.test
    issuer=CN=R11,O=Let's Encrypt,C=US
    notAfter=Dec 28 17:47:16 2026 GMT
    sha256 Fingerprint=32:91:CD
    X509v3 Subject Alternative Name: 
        DNS:shop.example.test, DNS:www.shop.example.test
    @@file /etc/letsencrypt/live/shop.example.test/fullchain.pem
    subject=CN=shop.example.test
    issuer=CN=R11,O=Let's Encrypt,C=US
    notAfter=Dec 28 17:47:16 2026 GMT
    sha256 Fingerprint=32:91:CD
    X509v3 Subject Alternative Name: 
        DNS:shop.example.test, DNS:www.shop.example.test
    @@file /etc/ssl/old.pem
    subject=CN=api.example.test
    issuer=CN=api.example.test
    notAfter=Jan  2 03:04:05 2026 GMT
    sha256 Fingerprint=AA:BB
    @@file /etc/ssl/not-a-certificate.pem
    """

    @Test func readsCertificates() throws {
        let listing = Parsers.certificates(output)
        #expect(listing.hasCertbot)
        #expect(!listing.opensslMissing)
        #expect(listing.certificates.count == 2)

        // Soonest to expire first.
        let old = listing.certificates[0]
        #expect(old.title == "api.example.test")
        #expect(old.isSelfSigned)
        #expect(old.certbotName == nil)
        #expect(old.names.isEmpty)

        let shop = listing.certificates[1]
        #expect(shop.commonName == "shop.example.test")
        #expect(shop.issuer == "Let's Encrypt")
        #expect(shop.names == ["shop.example.test", "www.shop.example.test"])
        #expect(shop.paths.count == 2)
        #expect(shop.certbotName == "shop.example.test")
        #expect(!shop.isSelfSigned)

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "GMT")!
        let expires = try #require(shop.expires)
        #expect(calendar.dateComponents([.year, .month, .day, .hour], from: expires) == DateComponents(year: 2026, month: 12, day: 28, hour: 17))
        #expect(calendar.component(.day, from: try #require(old.expires)) == 2)
    }

    @Test func saysHowLongIsLeft() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        func certificate(_ days: Double) -> ServerCertificate {
            ServerCertificate(fingerprint: "x", paths: [], commonName: "a", issuer: "b", names: [], expires: now.addingTimeInterval(days * 86_400))
        }
        #expect(certificate(23.5).remaining(from: now) == "23 days left")
        #expect(certificate(1.2).remaining(from: now) == "1 day left")
        #expect(certificate(0.5).remaining(from: now) == "Expires today")
        #expect(certificate(-0.5).remaining(from: now) == "Expired yesterday")
        #expect(certificate(-3.5).remaining(from: now) == "Expired 4 days ago")
        #expect(certificate(23.5).daysLeft(from: now) == 23)
    }

    @Test func reportsMissingOpenSSL() {
        let listing = Parsers.certificates("@@nossl\n")
        #expect(listing.opensslMissing)
        #expect(listing.certificates.isEmpty)
    }

    @Test func readsNamesWithEscapedCommas() {
        #expect(Parsers.nameField("O", in: #"CN=x,O=Example\, Inc.,C=US"#) == "Example, Inc.")
        #expect(Parsers.nameField("CN", in: "O=Example Shop,CN=shop.example.test") == "shop.example.test")
        #expect(Parsers.nameField("OU", in: "CN=x") == nil)
    }
}
