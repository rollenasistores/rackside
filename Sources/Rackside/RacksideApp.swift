import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Needed when the binary is run directly (`swift run`) instead of from the .app bundle.
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    /// The website hands a sign-in back through rackside://auth.
    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls { NotificationCenter.default.post(name: .accountURL, object: url) }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

@main
struct RacksideApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var model = AppModel()

    var body: some Scene {
        // One window: a sign-in link from the browser comes back to it instead of opening another.
        Window("Rackside", id: "main") {
            ContentView()
                .environment(model)
                .frame(minWidth: 900, minHeight: 560)
                .task { await model.account.refresh() }
                .onReceive(NotificationCenter.default.publisher(for: .accountURL)) { note in
                    guard let url = note.object as? URL else { return }
                    Task { await model.account.handle(url) }
                }
        }
        .defaultSize(width: 1180, height: 760)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("New Server…") {
                    NotificationCenter.default.post(name: .newServer, object: nil)
                }
                .keyboardShortcut("n")
            }
        }
    }
}

extension Notification.Name {
    static let newServer = Notification.Name("app.rackside.newServer")
    static let accountURL = Notification.Name("app.rackside.accountURL")
}
