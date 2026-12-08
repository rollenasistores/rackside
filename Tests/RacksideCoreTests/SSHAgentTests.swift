import Foundation
import Testing
@testable import RacksideCore

@Suite struct SSHAgentTests {
    private func string(_ text: String) -> Data { SSHAgentWire.string(Data(text.utf8)) }

    @Test func framesAndRequests() {
        #expect(SSHAgentWire.frame(SSHAgentWire.identitiesRequest()) == Data([0, 0, 0, 1, 11]))
        let request = SSHAgentWire.signRequest(blob: Data([1, 2]), data: Data([3]), flags: 4)
        #expect(request == Data([13, 0, 0, 0, 2, 1, 2, 0, 0, 0, 1, 3, 0, 0, 0, 4]))
    }

    @Test func readsIdentities() throws {
        let blob = string("ssh-ed25519") + SSHAgentWire.string(Data(repeating: 7, count: 32))
        let payload = Data([12, 0, 0, 0, 1]) + SSHAgentWire.string(blob) + string("me@mac")
        let identities = try SSHAgentWire.parseIdentities(payload)
        #expect(identities.count == 1)
        #expect(identities[0].algorithm == "ssh-ed25519")
        #expect(identities[0].comment == "me@mac")
        #expect(identities[0].body == SSHAgentWire.string(Data(repeating: 7, count: 32)))
    }

    @Test func readsASignature() throws {
        let signature = string("ssh-ed25519") + SSHAgentWire.string(Data(repeating: 9, count: 64))
        let parsed = try SSHAgentWire.parseSignature(Data([14]) + SSHAgentWire.string(signature))
        #expect(parsed.algorithm == "ssh-ed25519")
        #expect(parsed.body == SSHAgentWire.string(Data(repeating: 9, count: 64)))
    }

    @Test func failureAndTruncationAreErrors() {
        #expect(throws: SSHAgentError.refused) { try SSHAgentWire.parseIdentities(Data([5])) }
        #expect(throws: SSHAgentError.refused) { try SSHAgentWire.parseSignature(Data([5])) }
        #expect(throws: SSHAgentError.malformed) { try SSHAgentWire.parseIdentities(Data([12, 0, 0, 0, 2, 0, 0])) }
        #expect(throws: SSHAgentError.malformed) { try SSHAgentWire.parseSignature(Data([14, 0, 0, 0, 9, 1])) }
        #expect(throws: SSHAgentError.malformed) { try SSHAgentWire.parseIdentities(Data()) }
    }

    @Test func choosesTheSocket() {
        let environment = ["SSH_AUTH_SOCK": "/tmp/system.sock", "HOME": "/Users/me"]
        #expect(SSHAgent.socketPath(environment: environment, sshConfig: nil) == "/tmp/system.sock")
        #expect(SSHAgent.socketPath(environment: [:], sshConfig: nil) == nil)
        #expect(SSHAgent.socketPath(environment: ["SSH_AUTH_SOCK": ""], sshConfig: "") == nil)

        let onePassword = """
        Host *
          IdentityAgent "~/Library/Group Containers/2BUA8C4S2C.com.1password/t/agent.sock"
        """
        #expect(
            SSHAgent.socketPath(environment: environment, sshConfig: onePassword)
                == "/Users/me/Library/Group Containers/2BUA8C4S2C.com.1password/t/agent.sock"
        )
        #expect(SSHAgent.socketPath(environment: environment, sshConfig: "identityagent=/run/a.sock") == "/run/a.sock")
        #expect(SSHAgent.socketPath(environment: environment, sshConfig: "IdentityAgent none") == nil)
        #expect(SSHAgent.socketPath(environment: environment, sshConfig: "IdentityAgent SSH_AUTH_SOCK") == "/tmp/system.sock")
        #expect(SSHAgent.socketPath(environment: environment, sshConfig: "# IdentityAgent /x\nUser me") == "/tmp/system.sock")
    }

    @Test func anAgentThatIsNotThere() {
        #expect(throws: SSHAgentError.unavailable) {
            try SSHAgent(socketPath: "/nonexistent/agent.sock").identities()
        }
    }
}
