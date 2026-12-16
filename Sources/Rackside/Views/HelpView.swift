import AppKit
import SwiftUI

/// The chapters of Rackside Help.
enum HelpTopic: String, CaseIterable, Identifiable {
    case start, signingIn, screens, alerts, account, shortcuts, troubleshooting, privacy

    var id: String { rawValue }

    var title: String {
        switch self {
        case .start: "Getting Started"
        case .signingIn: "Passwords, Keys and Agents"
        case .screens: "What Each Screen Does"
        case .alerts: "Alerts and the Menu Bar"
        case .account: "Account and Updates"
        case .shortcuts: "Keyboard Shortcuts"
        case .troubleshooting: "Trouble Connecting"
        case .privacy: "Privacy and Safety"
        }
    }

    var icon: String {
        switch self {
        case .start: "flag.checkered"
        case .signingIn: "key"
        case .screens: "rectangle.3.group"
        case .alerts: "bell.badge"
        case .account: "person.crop.circle"
        case .shortcuts: "keyboard"
        case .troubleshooting: "wrench.and.screwdriver"
        case .privacy: "lock.shield"
        }
    }
}

/// A piece of a help page.
private enum HelpBlock {
    case text(String)
    case steps([String])
    case points([(String, String)])
    case keys([(String, String)])
    case heading(String)
}

private extension HelpTopic {
    var blocks: [HelpBlock] {
        switch self {
        case .start:
            [
                .text("Rackside shows a Linux server as an app. It logs in over SSH, the same way you do in Terminal, and nothing is installed on the server."),
                .heading("Add your first server"),
                .steps([
                    "Click + at the top of the sidebar, or press ⌘N.",
                    "Enter the host (an IP address or a name), the username, and the port if it is not 22. If the server is already in ~/.ssh/config, pick it under Import and the fields fill in.",
                    "Choose how to sign in: an SSH key, your SSH agent, or a password.",
                    "Click Save, select the server, then click Connect.",
                ]),
                .heading("The first time you connect"),
                .text("Rackside shows the server's host key and asks whether you trust it. Compare it with what your hosting provider shows if you can, then accept. Rackside remembers it and warns you if it ever changes."),
                .heading("Finding your way around"),
                .text("Servers are in the sidebar. A connected server has its own list of screens: Overview, Processes, Services and so on. ⌘1 to ⌘0 switch between the first ten, and every screen is also in the View menu."),
            ]
        case .signingIn:
            [
                .points([
                    ("Password", "Kept in the macOS Keychain, never in a file. It is also used to answer sudo on that server."),
                    ("SSH key", "Give the path to the private key, or leave it empty to use your default key. Ed25519, ECDSA and RSA keys in OpenSSH or PuTTY (.ppk) format work. A passphrase, if the key has one, goes in the editor and is kept in the Keychain."),
                    ("SSH agent", "Uses the keys your agent already holds, including 1Password and Secretive. Rackside reads IdentityAgent from your SSH config, then SSH_AUTH_SOCK."),
                    ("Jump host", "If a server is only reachable through another one, save the other one first, then pick it under Connect through in the editor."),
                ]),
                .text("To change any of this later, select the server and choose Server › Edit Server… (⌘E)."),
            ]
        case .screens:
            [
                .heading("Monitor"),
                .points([
                    ("Overview", "Live CPU, memory, network and disk charts."),
                    ("Processes", "What is running. Sort, search, and quit a process."),
                    ("Services", "systemd units. Start, stop, restart, and choose what starts at boot."),
                    ("Logs", "The journal, filtered by level, with live follow."),
                    ("Ports", "What is listening, and which program is behind each port."),
                ]),
                .heading("Manage"),
                .points([
                    ("Docker", "Containers, images, volumes and networks."),
                    ("Files", "Browse over SFTP. Drag files in and out, and edit text files."),
                    ("Cron Jobs", "Scheduled jobs, with the schedule explained in words."),
                    ("Users", "Users and groups."),
                    ("Packages", "Installed packages and pending updates, with APT or DNF."),
                ]),
                .heading("Secure"),
                .points([
                    ("Firewall", "ufw: switch it on or off, and add or remove rules."),
                    ("Certificates", "TLS certificates on the server and the days each has left."),
                ]),
                .heading("Access"),
                .points([("Terminal", "A shell on the same connection, for everything else.")]),
            ]
        case .alerts:
            [
                .text("Rackside can notify you when a connected server is in trouble: CPU or memory over a limit, a disk filling up, or a lost connection. It also tells you when the problem clears."),
                .steps([
                    "Open Rackside › Settings… (⌘,).",
                    "Switch on Notify me about problems and set the limits.",
                    "Allow notifications for Rackside when macOS asks.",
                ]),
                .text("Rackside only watches servers it is connected to, and only while it is running. With Show Rackside in the menu bar switched on, closing the window leaves it running there, so alerts keep arriving. A warning triangle marks a server with a problem."),
            ]
        case .account:
            [
                .heading("Account"),
                .text("Rackside is free. It holds two servers without an account, and a free account removes the limit. Sign in from the bottom of the sidebar or from Rackside › Account. Your servers and credentials stay on this Mac either way."),
                .heading("Updates"),
                .text("Rackside checks for a new version once a day and offers to install it. Choose Rackside › Check for Updates… to look now. If you installed it with Homebrew, brew upgrade --cask rackside works too."),
            ]
        case .shortcuts:
            [
                .heading("Servers"),
                .keys([
                    ("⌘N", "New server"),
                    ("⌘↩", "Connect"),
                    ("⇧⌘D", "Disconnect"),
                    ("⇧⌘R", "Reconnect"),
                    ("⌘E", "Edit server"),
                    ("⌘⌫", "Delete server"),
                    ("⌥⌘↓  ⌥⌘↑", "Next or previous server"),
                    ("⇧⌘C", "Copy the ssh command"),
                ]),
                .heading("Screens"),
                .keys([
                    ("⌘1 … ⌘0", "The first ten screens, in sidebar order"),
                    ("⌘]  ⌘[", "Next or previous screen"),
                    ("⌘T", "Terminal"),
                    ("⌃⌘S", "Show or hide the sidebar"),
                ]),
                .heading("App"),
                .keys([
                    ("⌘,", "Settings"),
                    ("⌘?", "Rackside Help"),
                    ("⌘/", "This list"),
                    ("⌘W", "Close the window"),
                    ("⌘Q", "Quit"),
                ]),
            ]
        case .troubleshooting:
            [
                .points([
                    ("Could not connect", "Check the host, port and user by running the same thing in Terminal: ssh user@host. If that fails too, the problem is the network or the server, not Rackside."),
                    ("Permission denied", "The password or key was refused. For a key, make sure its public half is in ~/.ssh/authorized_keys on the server. For an agent, check the key is loaded with ssh-add -l."),
                    ("The host key changed", "The server answered with a different key than last time. That is expected after a reinstall. If you did not expect it, do not accept; someone may be in the middle."),
                    ("A screen is empty", "Some screens need a tool on the server: Docker needs docker, Firewall needs ufw, Services needs systemd. Others need root or sudo to show everything."),
                    ("macOS will not open Rackside", "Rackside is not notarized by Apple yet. Open System Settings › Privacy & Security and click Open Anyway, or install it with Homebrew."),
                    ("This server is locked", "You have more servers than fit without an account. Sign in to unlock them."),
                ]),
                .text("Still stuck? Choose Help › Report a Problem…. Help › Copy Version Details puts your Rackside and macOS versions on the clipboard to paste into the report."),
            ]
        case .privacy:
            [
                .points([
                    ("Nothing on the server", "No agent, no daemon, no open port. Rackside runs ordinary commands over SSH and reads what comes back. Disconnect and nothing is left behind."),
                    ("Credentials", "Passwords and key passphrases are stored in the macOS Keychain on this Mac only."),
                    ("Your servers", "The list of servers is a file on this Mac. It is not uploaded."),
                    ("The account service", "Used only for signing in and for the server limit. Without an account, Rackside never contacts it."),
                    ("Open source", "All of it is on GitHub under the MIT license, so you can read exactly what it does."),
                ]),
            ]
        }
    }
}

struct HelpView: View {
    @State var topic: HelpTopic

    var body: some View {
        NavigationSplitView {
            List(HelpTopic.allCases, selection: Binding(get: { topic }, set: { if let chosen = $0 { topic = chosen } })) { item in
                Label(item.title, systemImage: item.icon).tag(item)
            }
            .navigationSplitViewColumnWidth(230)
        } detail: {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Label(topic.title, systemImage: topic.icon)
                        .font(.title.weight(.semibold))
                        .padding(.bottom, 4)
                    ForEach(Array(topic.blocks.enumerated()), id: \.offset) { _, block in
                        view(for: block)
                    }
                }
                .frame(maxWidth: 560, alignment: .leading)
                .padding(28)
                .frame(maxWidth: .infinity, alignment: .leading)
                .textSelection(.enabled)
            }
            .id(topic)
        }
        .tint(.brand)
        .frame(minWidth: 720, minHeight: 480)
    }

    @ViewBuilder
    private func view(for block: HelpBlock) -> some View {
        switch block {
        case .text(let text):
            Text(text).fixedSize(horizontal: false, vertical: true)
        case .heading(let text):
            Text(text).font(.headline).padding(.top, 8)
        case .steps(let steps):
            VStack(alignment: .leading, spacing: 8) {
                ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text("\(index + 1)")
                            .font(.caption.weight(.bold).monospacedDigit())
                            .foregroundStyle(.white)
                            .frame(width: 20, height: 20)
                            .background(Color.brand, in: Circle())
                        Text(step).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        case .points(let points):
            Panel(padding: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(points.enumerated()), id: \.offset) { index, point in
                        if index > 0 { Divider() }
                        VStack(alignment: .leading, spacing: 3) {
                            Text(point.0).fontWeight(.semibold)
                            Text(point.1).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                    }
                }
            }
        case .keys(let keys):
            Panel(padding: 0) {
                VStack(spacing: 0) {
                    ForEach(Array(keys.enumerated()), id: \.offset) { index, key in
                        if index > 0 { Divider() }
                        HStack {
                            Text(key.1)
                            Spacer()
                            Text(key.0)
                                .font(.callout.monospaced())
                                .padding(.horizontal, 8)
                                .padding(.vertical, 2)
                                .background(.quaternary.opacity(0.7), in: RoundedRectangle(cornerRadius: 6))
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                    }
                }
            }
        }
    }
}

/// The Help window. Like About, it is a plain AppKit window, so it never changes which window opens at launch.
@MainActor
enum HelpWindow {
    private static var window: NSWindow?

    static func show(_ topic: HelpTopic = .start) {
        let created = window ?? {
            let new = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 860, height: 600),
                styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                backing: .buffered, defer: false
            )
            new.title = "Rackside Help"
            new.isReleasedWhenClosed = false
            new.center()
            return new
        }()
        // A fresh view each time, so the window opens on the chapter that was asked for.
        created.contentViewController = NSHostingController(rootView: HelpView(topic: topic))
        created.setContentSize(NSSize(width: 860, height: 600))
        window = created
        created.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }
}
