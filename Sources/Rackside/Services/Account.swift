import AppKit
import CryptoKit
import Foundation
import Observation
import Security

/// The Rackside account service. Only the account travels there: servers and their credentials never do.
enum AccountService {
    /// How many servers the app holds while signed out.
    static let guestServerLimit = 2

    /// The website, which also serves the API under `/api`. `RACKSIDE_WEB_URL` overrides it for development.
    static let webURL: URL = {
        let fallback = "https://rackside.rollenasistores.cloud"
        let configured = ProcessInfo.processInfo.environment["RACKSIDE_WEB_URL"]
            ?? Bundle.main.object(forInfoDictionaryKey: "RacksideWebURL") as? String
        return URL(string: configured.flatMap { $0.isEmpty ? nil : $0 } ?? fallback) ?? URL(string: fallback)!
    }()

    static let urlScheme = "rackside"

    /// The public half of the key the service signs entitlements with. Only an entitlement signed
    /// with the matching secret lifts the server limit, so pointing the app at another service,
    /// or editing its files, does not.
    static let entitlementKey: Curve25519.Signing.PublicKey? = {
        var encoded = "OzKTNgiQaoiowssLY3AswCKUn4MhOazOJ4o9uuiBZtI="
        #if DEBUG
        // Development builds can trust a local service's key.
        if let override = ProcessInfo.processInfo.environment["RACKSIDE_ENTITLEMENT_KEY"], !override.isEmpty {
            encoded = override
        }
        #endif
        return Data(base64Encoded: encoded).flatMap { try? Curve25519.Signing.PublicKey(rawRepresentation: $0) }
    }()

    /// What an account is allowed, as the service signed it.
    struct Entitlement: Codable, Equatable {
        var payload: String
        var signature: String

        private struct Claims: Decodable {
            var id: Int
            var name: String
            var email: String
            var server_limit: Int?
            var expires_at: TimeInterval
        }

        /// The account and when the entitlement lapses, or nil when the signature is not the service's.
        func verified() -> (user: User, expires: Date)? {
            guard let key = AccountService.entitlementKey,
                  let payload = Data(base64Encoded: payload),
                  let signature = Data(base64Encoded: signature),
                  key.isValidSignature(signature, for: payload),
                  let claims = try? JSONDecoder().decode(Claims.self, from: payload)
            else { return nil }
            return (
                User(id: claims.id, name: claims.name, email: claims.email, serverLimit: claims.server_limit),
                Date(timeIntervalSince1970: claims.expires_at)
            )
        }
    }

    struct User: Codable, Equatable {
        var id: Int
        var name: String
        var email: String
        /// Nil means no limit.
        var serverLimit: Int?

        enum CodingKeys: String, CodingKey {
            case id, name, email
            case serverLimit = "server_limit"
        }
    }

    enum Failure: Error {
        /// The token is no longer accepted: the Mac was signed out from the website.
        case signedOut
        case rejected(String)
        case unreachable
    }

    private struct Envelope: Decodable {
        var token: String?
        var entitlement: Entitlement?
        var message: String?
    }

    static func exchange(code: String, verifier: String) async throws -> (token: String, entitlement: Entitlement) {
        let envelope = try await send("app/token", method: "POST", body: ["code": code, "verifier": verifier], token: nil)
        guard let token = envelope.token, let entitlement = envelope.entitlement else { throw Failure.unreachable }
        return (token, entitlement)
    }

    static func entitlement(token: String) async throws -> Entitlement {
        guard let entitlement = try await send("me", method: "GET", body: nil, token: token).entitlement else {
            throw Failure.unreachable
        }
        return entitlement
    }

    static func logout(token: String) async {
        _ = try? await send("logout", method: "POST", body: nil, token: token)
    }

    private static func send(_ path: String, method: String, body: [String: String]?, token: String?) async throws -> Envelope {
        var request = URLRequest(url: webURL.appendingPathComponent("api").appendingPathComponent(path))
        request.httpMethod = method
        request.timeoutInterval = 15
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONEncoder().encode(body)
        }
        if let token { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch {
            throw Failure.unreachable
        }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        let envelope = (try? JSONDecoder().decode(Envelope.self, from: data)) ?? Envelope()
        switch status {
        case 200..<300: return envelope
        case 401: throw Failure.signedOut
        case 400..<500: throw Failure.rejected(envelope.message ?? "The sign-in was not accepted.")
        default: throw Failure.unreachable
        }
    }
}

/// Who is signed in on this Mac, and what that allows.
@MainActor
@Observable
final class AccountStore {
    private(set) var user: AccountService.User?
    /// When the signed entitlement lapses. It is renewed every time the app checks in.
    private var expires = Date.distantPast
    private(set) var isSigningIn = false
    var error: String?

    /// The secret and state of a sign-in that is waiting for the browser to come back.
    private var pending: (verifier: String, state: String)?

    private static let file = AppPaths.supportDirectory.appendingPathComponent("account.json")

    init() {
        // The last known account keeps its limit while offline; it is checked again on launch.
        if AccountToken.load() != nil, let data = try? Data(contentsOf: Self.file),
           let entitlement = try? JSONDecoder().decode(AccountService.Entitlement.self, from: data),
           let verified = entitlement.verified() {
            user = verified.user
            expires = verified.expires
        }
    }

    /// How many servers may be used. Nil means no limit.
    var serverLimit: Int? {
        // An entitlement that has lapsed, after weeks without reaching the service, counts for nothing.
        guard let user, expires > Date() else { return AccountService.guestServerLimit }
        return user.serverLimit
    }

    /// Opens the website to sign in. It answers through the app's URL scheme.
    func beginSignIn() {
        NSWorkspace.shared.open(startSignIn())
    }

    /// Starts a sign-in and returns the page that continues it.
    func startSignIn() -> URL {
        let verifier = Self.randomToken(bytes: 48)
        let state = Self.randomToken(bytes: 16)
        pending = (verifier, state)
        error = nil

        let challenge = Data(SHA256.hash(data: Data(verifier.utf8))).base64URLEncoded
        var components = URLComponents(url: AccountService.webURL.appendingPathComponent("connect"), resolvingAgainstBaseURL: false)!
        components.queryItems = [
            URLQueryItem(name: "challenge", value: challenge),
            URLQueryItem(name: "state", value: state),
            URLQueryItem(name: "device", value: Host.current().localizedName ?? "Mac"),
        ]
        return components.url ?? AccountService.webURL
    }

    /// Finishes a sign-in from `rackside://auth?code=…&state=…`.
    func handle(_ url: URL) async {
        guard url.scheme == AccountService.urlScheme, url.host == "auth",
              let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems,
              let code = items.first(where: { $0.name == "code" })?.value,
              let state = items.first(where: { $0.name == "state" })?.value
        else { return }
        // Only an answer to a sign-in this app started is accepted.
        guard let pending, pending.state == state else {
            error = "That sign-in was not started from this app. Choose Sign In and try again."
            return
        }
        self.pending = nil
        isSigningIn = true
        defer { isSigningIn = false }
        do {
            let result = try await AccountService.exchange(code: code, verifier: pending.verifier)
            guard store(result.entitlement) else {
                self.error = "The sign-in could not be verified as coming from Rackside."
                return
            }
            AccountToken.save(result.token)
        } catch AccountService.Failure.rejected(let message) {
            error = message
        } catch {
            self.error = "Could not reach Rackside to finish signing in. Check your connection and try again."
        }
    }

    /// Checks the saved sign-in with the service. Being offline changes nothing.
    func refresh() async {
        guard let token = AccountToken.load() else { return }
        do {
            store(try await AccountService.entitlement(token: token))
        } catch AccountService.Failure.signedOut {
            clear()
        } catch {}
    }

    func signOut() {
        if let token = AccountToken.load() { Task { await AccountService.logout(token: token) } }
        clear()
    }

    /// Keeps the entitlement if the service really signed it.
    @discardableResult
    private func store(_ entitlement: AccountService.Entitlement) -> Bool {
        guard let verified = entitlement.verified() else { return false }
        user = verified.user
        expires = verified.expires
        if let data = try? JSONEncoder().encode(entitlement) { try? data.write(to: Self.file, options: .atomic) }
        return true
    }

    private func clear() {
        user = nil
        expires = .distantPast
        AccountToken.save(nil)
        try? FileManager.default.removeItem(at: Self.file)
    }

    private static func randomToken(bytes count: Int) -> String {
        var bytes = [UInt8](repeating: 0, count: count)
        _ = SecRandomCopyBytes(kSecRandomDefault, count, &bytes)
        return Data(bytes).base64URLEncoded
    }
}

/// The account token, kept in the Keychain.
private enum AccountToken {
    private static var query: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "app.rackside.account",
            // A development build pointed at another service keeps its own sign-in.
            kSecAttrAccount as String: AccountService.webURL.absoluteString,
        ]
    }

    static func load() -> String? {
        var query = query
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess, let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func save(_ token: String?) {
        SecItemDelete(query as CFDictionary)
        guard let token else { return }
        var attributes = query
        attributes[kSecValueData as String] = Data(token.utf8)
        attributes[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlocked
        SecItemAdd(attributes as CFDictionary, nil)
    }
}

private extension Data {
    var base64URLEncoded: String {
        base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}
