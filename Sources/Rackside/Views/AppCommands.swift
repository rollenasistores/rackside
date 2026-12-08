import AppKit
import RacksideCore
import SwiftUI

/// The menu bar: everything the window can do, findable by name and reachable from the keyboard.
struct AppCommands: Commands {
    let model: AppModel

    private var session: ServerSession? { model.selectedSession }

    /// The selected server, unless the account's limit has it locked.
    private var usable: ServerSession? {
        guard let session, !model.isLocked(session.server) else { return nil }
        return session
    }

    /// Servers in the order the sidebar lists them: ungrouped first, then group by group.
    private var ordered: [Server] {
        let grouped = Dictionary(grouping: model.servers, by: \.group)
        return grouped.keys
            .sorted { $0.isEmpty != $1.isEmpty ? $0.isEmpty : $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
            .flatMap { grouped[$0] ?? [] }
    }

    private func step(_ offset: Int) {
        let servers = ordered
        guard !servers.isEmpty else { return }
        let current = servers.firstIndex { $0.id == model.selection } ?? (offset > 0 ? -1 : 0)
        model.selection = servers[(current + offset + servers.count) % servers.count].id
    }

    private func stepScreen(_ offset: Int) {
        guard let session else { return }
        let screens = DetailTab.groups.flatMap(\.tabs)
        let current = screens.firstIndex(of: session.tab) ?? 0
        session.tab = screens[(current + offset + screens.count) % screens.count]
    }

    private func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    var body: some Commands {
        // Rackside
        CommandGroup(replacing: .appInfo) {
            Button("About Rackside") { AboutWindow.show(model) }
        }
        CommandGroup(after: .appInfo) {
            Button("Check for Updates…") { model.updates.check() }
                .disabled(!model.updates.available)
            Toggle("Check Automatically", isOn: Binding(
                get: { model.updates.automatic },
                set: { model.updates.automatic = $0 }
            ))
            .disabled(!model.updates.available)
            Divider()
            Menu("Account") {
                if let user = model.account.user {
                    Text("Signed in as \(user.name)")
                    Button("Manage Account…") {
                        NSWorkspace.shared.open(AccountService.webURL.appendingPathComponent("dashboard"))
                    }
                    Button("Sign Out") { model.account.signOut() }
                } else {
                    Text("Not signed in · up to \(AccountService.guestServerLimit) servers")
                    Button("Sign In…") { model.account.beginSignIn() }
                        .disabled(model.account.isSigningIn)
                }
            }
        }

        // File
        CommandGroup(replacing: .newItem) {
            Button("New Server…") { NotificationCenter.default.post(name: .newServer, object: nil) }
                .keyboardShortcut("n")
        }

        // View
        SidebarCommands()
        CommandGroup(after: .sidebar) {
            Divider()
            ForEach(DetailTab.groups, id: \.title) { group in
                Section(group.title) {
                    ForEach(group.tabs) { tab in
                        ScreenItem(tab: tab, session: usable)
                    }
                }
            }
            Divider()
            Button("Next Screen") { stepScreen(1) }
                .keyboardShortcut("]")
                .disabled(usable?.isConnected != true)
            Button("Previous Screen") { stepScreen(-1) }
                .keyboardShortcut("[")
                .disabled(usable?.isConnected != true)
        }

        // Server
        CommandMenu("Server") {
            if let session, session.isConnected || session.state == .connecting {
                Button(session.isConnected ? "Disconnect" : "Cancel Connecting") { session.disconnect() }
                    .keyboardShortcut("d", modifiers: [.command, .shift])
                Button("Reconnect") {
                    session.disconnect()
                    Task { await session.connect() }
                }
                .keyboardShortcut("r", modifiers: [.command, .shift])
                .disabled(!session.isConnected)
            } else {
                Button("Connect") {
                    guard let usable else { return }
                    Task { await usable.connect() }
                }
                .keyboardShortcut(.return)
                .disabled(usable == nil)
            }
            Button("Open Terminal") { usable?.tab = .terminal }
                .keyboardShortcut("t")
                .disabled(usable?.isConnected != true)

            Divider()
            Button("Edit Server…") { NotificationCenter.default.post(name: .editServer, object: nil) }
                .keyboardShortcut("e")
                .disabled(session == nil)
            Button("Delete Server…") { NotificationCenter.default.post(name: .deleteServer, object: nil) }
                .keyboardShortcut(.delete)
                .disabled(session == nil)

            Divider()
            Button("Copy SSH Command") {
                guard let server = session?.server else { return }
                copy(server.port == 22 ? "ssh \(server.username)@\(server.host)" : "ssh -p \(server.port) \(server.username)@\(server.host)")
            }
            .keyboardShortcut("c", modifiers: [.command, .shift])
            .disabled(session == nil)
            Button("Copy Host") { if let host = session?.server.host { copy(host) } }
                .disabled(session == nil)

            Divider()
            Button("Next Server") { step(1) }
                .keyboardShortcut(.downArrow, modifiers: [.command, .option])
                .disabled(model.servers.count < 2)
            Button("Previous Server") { step(-1) }
                .keyboardShortcut(.upArrow, modifiers: [.command, .option])
                .disabled(model.servers.count < 2)

            Divider()
            Button("Disconnect All") { model.disconnectAll() }
        }

        // Help
        CommandGroup(replacing: .help) {
            Button("Rackside Help") { HelpWindow.show() }
                .keyboardShortcut("?")
            Button("Keyboard Shortcuts") { HelpWindow.show(.shortcuts) }
                .keyboardShortcut("/")
            Button("Trouble Connecting?") { HelpWindow.show(.troubleshooting) }
            Divider()
            Button("What's New in \(AppInfo.version)") { NSWorkspace.shared.open(AppInfo.releaseNotes) }
            Button("Rackside Website") { NSWorkspace.shared.open(AppInfo.website) }
            Button("Source Code on GitHub") { NSWorkspace.shared.open(AppInfo.source) }
            Divider()
            Button("Report a Problem…") { NSWorkspace.shared.open(AppInfo.issues) }
            Button("Copy Version Details") { copy(AppInfo.details) }
        }
    }
}

/// One screen in the View menu, ticked when it is the one showing.
private struct ScreenItem: View {
    let tab: DetailTab
    let session: ServerSession?

    var body: some View {
        let item = Toggle(tab.title, isOn: Binding(
            get: { session?.isConnected == true && session?.tab == tab },
            set: { if $0 { session?.tab = tab } }
        ))
        .disabled(session?.isConnected != true)
        if let key = tab.shortcut {
            item.keyboardShortcut(key, modifiers: .command)
        } else {
            item
        }
    }
}
