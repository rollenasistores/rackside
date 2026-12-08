import Foundation
import Sparkle

/// Updates the app in place with Sparkle: it reads the list of releases, checks that a download
/// is signed with this project's key, replaces the app and reopens it.
/// Nothing about the Mac or its servers is sent.
@MainActor
final class Updater {
    private let controller: SPUStandardUpdaterController?

    init() {
        // A development run (`swift run`) is not a bundle with a feed, and has nothing to update.
        let info = Bundle.main.infoDictionary ?? [:]
        guard info["SUFeedURL"] != nil, info["SUPublicEDKey"] != nil else {
            controller = nil
            return
        }
        controller = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: nil, userDriverDelegate: nil)
        // `open Rackside.app --args --check-for-updates` asks straight away, for testing a release.
        if CommandLine.arguments.contains("--check-for-updates") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [controller] in
                controller?.checkForUpdates(nil)
            }
        }
    }

    var available: Bool { controller != nil }

    var automatic: Bool {
        get { controller?.updater.automaticallyChecksForUpdates ?? false }
        set { controller?.updater.automaticallyChecksForUpdates = newValue }
    }

    /// The check from the menu, which always answers.
    func check() {
        controller?.checkForUpdates(nil)
    }
}
