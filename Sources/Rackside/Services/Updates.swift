import AppKit
import Foundation
import RacksideCore

/// Looks at the project's releases on GitHub for a version newer than this one.
/// Nothing about the Mac or its servers is sent; it is a plain request for a public page.
@MainActor
@Observable
final class UpdateChecker {
    struct Release: Equatable {
        let version: AppVersion
        let notes: URL
    }

    /// What an explicit check found, for the alert that answers "Check for Updates…".
    enum Outcome: Equatable {
        case upToDate(String)
        case available(Release)
        case failed
    }

    /// A newer release the person has not dismissed. The sidebar shows it.
    private(set) var available: Release?
    var outcome: Outcome?

    var automatic: Bool {
        get { UserDefaults.standard.object(forKey: Keys.automatic) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: Keys.automatic) }
    }

    private enum Keys {
        static let automatic = "updates.automatic"
        static let lastCheck = "updates.lastCheck"
        static let skipped = "updates.skippedVersion"
        static let latestVersion = "updates.latestVersion"
        static let latestNotes = "updates.latestNotes"
    }

    private static let repository = "rollenasistores/rackside"
    static let download = URL(string: "https://github.com/\(repository)/releases/latest/download/Rackside.dmg")!

    /// The version of the running app. A development run has none, and never offers an update.
    static var current: AppVersion? {
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String).flatMap(AppVersion.init)
    }

    /// The check made when the app opens: at most once a day, and only if it is switched on.
    func checkIfDue() async {
        guard automatic, Self.current != nil else { return }
        // What the last check found still stands until the next one, so the offer survives a restart.
        if let remembered { offer(remembered, evenIfSkipped: false) }
        let last = UserDefaults.standard.double(forKey: Keys.lastCheck)
        guard Date().timeIntervalSince1970 - last > 24 * 60 * 60 else { return }
        if let release = await latest() {
            remember(release)
            offer(release, evenIfSkipped: false)
        }
    }

    /// The check made from the menu, which always answers.
    func checkNow() async {
        guard let release = await latest() else {
            outcome = .failed
            return
        }
        remember(release)
        offer(release, evenIfSkipped: true)
        if let current = Self.current, release.version > current {
            outcome = .available(release)
        } else {
            outcome = .upToDate(Self.current?.description ?? release.version.description)
        }
    }

    /// Stops offering this release; a later one is offered again.
    func skip() {
        if let available { UserDefaults.standard.set(available.version.description, forKey: Keys.skipped) }
        available = nil
    }

    func openDownload() {
        NSWorkspace.shared.open(Self.download)
    }

    private var remembered: Release? {
        guard let version = UserDefaults.standard.string(forKey: Keys.latestVersion).flatMap(AppVersion.init),
              let notes = UserDefaults.standard.url(forKey: Keys.latestNotes)
        else { return nil }
        return Release(version: version, notes: notes)
    }

    private func remember(_ release: Release) {
        UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: Keys.lastCheck)
        UserDefaults.standard.set(release.version.description, forKey: Keys.latestVersion)
        UserDefaults.standard.set(release.notes, forKey: Keys.latestNotes)
    }

    private func offer(_ release: Release, evenIfSkipped: Bool) {
        guard let current = Self.current, release.version > current else {
            available = nil
            return
        }
        let skipped = UserDefaults.standard.string(forKey: Keys.skipped)
        if !evenIfSkipped, skipped == release.version.description { return }
        available = release
    }

    private func latest() async -> Release? {
        struct Body: Decodable {
            let tag_name: String
            let html_url: URL
        }
        var request = URLRequest(url: URL(string: "https://api.github.com/repos/\(Self.repository)/releases/latest")!)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.timeoutInterval = 15
        request.cachePolicy = .reloadIgnoringLocalCacheData
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let body = try? JSONDecoder().decode(Body.self, from: data),
              let version = AppVersion(body.tag_name)
        else { return nil }
        return Release(version: version, notes: body.html_url)
    }
}
