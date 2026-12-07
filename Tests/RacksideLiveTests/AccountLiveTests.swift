import CryptoKit
import Foundation
import RacksideCore
import Testing
@testable import Rackside

/// Signing in against a running backend and website. Needs `RACKSIDE_WEB_URL` (see the README).
@Suite(.enabled(if: ProcessInfo.processInfo.environment["RACKSIDE_ACCOUNT_LIVE"] == "1"), .serialized)
@MainActor
struct AccountLiveTests {
    /// Calls the API the way the website does.
    private func post(_ path: String, _ body: [String: String], token: String? = nil) async throws -> [String: Any] {
        var request = URLRequest(url: AccountService.webURL.appendingPathComponent("api/\(path)"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let token { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        request.httpBody = try JSONEncoder().encode(body)
        let (data, _) = try await URLSession.shared.data(for: request)
        return ((try? JSONSerialization.jsonObject(with: data)) as? [String: Any]) ?? [:]
    }

    private func query(_ url: URL, _ name: String) -> String {
        URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == name }?.value ?? ""
    }

    @Test func signsInThroughTheWebsiteAndLiftsTheLimit() async throws {
        let email = "test-\(UUID().uuidString.prefix(8).lowercased())@example.com"
        let web = try await post("register", [
            "name": "Test Person", "email": email, "password": "correct horse", "password_confirmation": "correct horse",
        ])["token"] as? String
        let webToken = try #require(web)

        let account = AccountStore()
        account.signOut()
        #expect(account.serverLimit == 2)

        // The app opens the website with a challenge; the website asks for a code for it.
        let page = account.startSignIn()
        #expect(page.path == "/connect")
        let code = try await post(
            "app/authorize", ["challenge": query(page, "challenge"), "device_name": "Test Mac"], token: webToken
        )["code"] as? String

        // A link that does not answer this sign-in is refused.
        await account.handle(URL(string: "rackside://auth?code=\(try #require(code))&state=someone-else")!)
        #expect(account.user == nil)
        #expect(account.error != nil)

        // Refusing it used up the sign-in, so start again.
        let second = account.startSignIn()
        let secondCode = try await post(
            "app/authorize", ["challenge": query(second, "challenge"), "device_name": "Test Mac"], token: webToken
        )["code"] as? String
        await account.handle(URL(string: "rackside://auth?code=\(try #require(secondCode))&state=\(query(second, "state"))")!)
        #expect(account.user?.email == email)
        #expect(account.serverLimit == nil)

        // A new launch finds the same account, and the service confirms it.
        let relaunched = AccountStore()
        #expect(relaunched.user?.email == email)
        await relaunched.refresh()
        #expect(relaunched.user?.email == email)

        // Signing the Mac out on the website signs the app out at its next check.
        _ = try await post("logout", [:], token: webToken)
        relaunched.signOut()
        try await Task.sleep(for: .seconds(1))
        #expect(AccountStore().user == nil)
    }

    @Test func forgedOrEditedEntitlementsAreIgnored() throws {
        // Signed by some other key: what a look-alike service would send.
        let impostor = Curve25519.Signing.PrivateKey()
        let claims = #"{"id":1,"name":"Mallory","email":"m@example.com","server_limit":null,"issued_at":0,"expires_at":9999999999}"#
        let forged = AccountService.Entitlement(
            payload: Data(claims.utf8).base64EncodedString(),
            signature: try impostor.signature(for: Data(claims.utf8)).base64EncodedString()
        )
        #expect(forged.verified() == nil)

        // Written into the app's own files, it still does not lift the limit.
        let file = AppPaths.supportDirectory.appendingPathComponent("account.json")
        try JSONEncoder().encode(forged).write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }
        #expect(AccountStore().serverLimit == 2)
    }

    @Test func serversPastTheLimitAreLockedUntilSignedIn() async throws {
        let model = AppModel()
        model.account.signOut()
        for server in model.servers { model.delete(server) }
        for index in 1...3 {
            model.save(Server(name: "s\(index)", host: "192.0.2.\(index)", username: "root"))
        }
        #expect(!model.canAddServer)
        #expect(model.servers.map(model.isLocked) == [false, false, true])

        let session = model.session(for: model.servers[2])
        await session.connect()
        #expect(session.state == .failed(AppModel.lockedMessage))
        for server in model.servers { model.delete(server) }
    }
}
