import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Needed when the binary is run directly (`swift run`) instead of from the .app bundle.
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

@main
struct RacksideApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var model = AppModel()

    var body: some Scene {
        WindowGroup("Rackside") {
            ContentView()
                .environment(model)
                .frame(minWidth: 900, minHeight: 560)
                .task { await model.account.refresh() }
                // The website hands a sign-in back through rackside://auth. The window that is already
                // open takes it, so no second window appears.
                .onOpenURL { url in Task { await model.account.handle(url) } }
                .handlesExternalEvents(preferring: ["*"], allowing: ["*"])
        }
        .defaultSize(width: 1180, height: 760)

        .commands {
            CommandGroup(after: .appInfo) {
                Button("Check for Updates…") { model.updates.check() }
                    .disabled(!model.updates.available)
                Toggle("Check Automatically", isOn: Binding(
                    get: { model.updates.automatic },
                    set: { model.updates.automatic = $0 }
                ))
                .disabled(!model.updates.available)
            }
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
}
