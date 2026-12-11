import RacksideCore
import SwiftUI

struct ContentView: View {
    @Environment(AppModel.self) private var model
    @State private var search = ""
    @State private var editing: Server?
    @State private var deleting: Server?
    @State private var showingLimit = false
    @State private var showingPalette = false

    /// Opens the editor for a new server, or explains the limit when there is no room for one.
    private func addServer() {
        if model.canAddServer { editing = Server() } else { showingLimit = true }
    }

    private var filtered: [Server] {
        let query = search.trimmingCharacters(in: .whitespaces).lowercased()
        guard !query.isEmpty else { return model.servers }
        return model.servers.filter { server in
            server.displayName.lowercased().contains(query)
                || server.host.lowercased().contains(query)
                || server.group.lowercased().contains(query)
                || server.tags.contains { $0.lowercased().contains(query) }
        }
    }

    /// Servers by group: ungrouped first, then groups by name.
    private var sections: [(title: String, servers: [Server])] {
        let grouped = Dictionary(grouping: filtered, by: \.group)
        return grouped.keys
            .sorted { $0.isEmpty != $1.isEmpty ? $0.isEmpty : $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
            .map { (title: $0, servers: grouped[$0] ?? []) }
    }

    private func rows(_ servers: [Server]) -> some View {
        ForEach(servers) { server in
            ServerRow(session: model.session(for: server), locked: model.isLocked(server))
                .tag(server.id)
                .contextMenu {
                    let session = model.session(for: server)
                    if session.isConnected {
                        Button("Disconnect") { session.disconnect() }
                    } else {
                        Button("Connect") { Task { await session.connect() } }
                    }
                    Divider()
                    Button("Edit…") { editing = server }
                    Button("Delete…", role: .destructive) { deleting = server }
                }
        }
    }

    var body: some View {
        @Bindable var model = model
        NavigationSplitView {
            List(selection: $model.selection) {
                ForEach(sections, id: \.title) { section in
                    if sections.count == 1, section.title.isEmpty {
                        rows(section.servers)
                    } else {
                        Section(section.title.isEmpty ? "Ungrouped" : section.title) {
                            rows(section.servers)
                        }
                    }
                }
            }
            .searchable(text: $search, placement: .sidebar, prompt: "Name, host, group or tag")
            .safeAreaInset(edge: .bottom, spacing: 0) { AccountBar(account: model.account) }
            .navigationSplitViewColumnWidth(min: 220, ideal: 260, max: 360)
            .overlay {
                if model.servers.isEmpty {
                    ContentUnavailableView {
                        Label("No servers yet", systemImage: "server.rack")
                    } description: {
                        Text("Add a Linux server you can reach over SSH.")
                    } actions: {
                        Button("Add Server") { addServer() }
                    }
                } else if filtered.isEmpty {
                    ContentUnavailableView.search(text: search)
                }
            }
            .toolbar {
                ToolbarItem {
                    Button {
                        addServer()
                    } label: {
                        Label("Add Server", systemImage: "plus")
                    }
                    .help("Add a server")
                }
            }
        } detail: {
            if let session = model.selectedSession {
                ServerDetailView(session: session) { editing = session.server }
                    .id(session.id)
            } else {
                ContentUnavailableView(
                    "Select a server",
                    systemImage: "server.rack",
                    description: Text("Choose a server in the sidebar to see how it is doing.")
                )
            }
        }
        .sheet(isPresented: $showingPalette) {
            CommandPaletteView()
        }
        .background {
            Button("") { showingPalette = true }
                .keyboardShortcut("k", modifiers: .command)
                .hidden()
        }
        .sheet(item: $editing) { server in
            ServerEditor(server: server, isNew: !model.servers.contains { $0.id == server.id })
        }
        .confirmationDialog(
            "Delete \(deleting?.displayName ?? "")?",
            isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
            presenting: deleting
        ) { server in
            Button("Delete Server", role: .destructive) { model.delete(server) }
        } message: { _ in
            Text("The connection profile and its saved password are removed from this Mac. Nothing changes on the server.")
        }
        .onReceive(NotificationCenter.default.publisher(for: .newServer)) { _ in
            addServer()
        }
        .onReceive(NotificationCenter.default.publisher(for: .editServer)) { _ in
            editing = model.selectedSession?.server
        }
        .onReceive(NotificationCenter.default.publisher(for: .deleteServer)) { _ in
            deleting = model.selectedSession?.server
        }
        .tint(.brand)
        .onChange(of: model.account.user) { model.enforceServerLimit() }
        .alert("Sign in to add more servers", isPresented: $showingLimit) {
            Button("Sign In…") { model.account.beginSignIn() }
            Button("Not Now", role: .cancel) {}
        } message: {
            Text("Rackside holds \(AccountService.guestServerLimit) servers without an account. A free account removes the limit. Your servers and credentials stay on this Mac.")
        }
        .alert(
            "Could not sign in",
            isPresented: Binding(get: { model.account.error != nil }, set: { if !$0 { model.account.error = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.account.error ?? "")
        }
    }
}

private struct ServerRow: View {
    let session: ServerSession
    let locked: Bool

    var body: some View {
        HStack(spacing: 10) {
            if locked {
                Image(systemName: "lock.fill")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .frame(width: 8)
                    .help(AppModel.lockedMessage)
            } else {
                StatusDot(state: session.state)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(session.server.displayName)
                    .fontWeight(.medium)
                    .lineLimit(1)
                Text(session.server.address)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                if !session.server.tags.isEmpty {
                    Text(session.server.tags.joined(separator: " · "))
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            if session.hasAlert {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                    .help(session.alertSummary)
                    .accessibilityLabel("Problem: \(session.alertSummary)")
            }
            if let cpu = session.cpuPercent {
                VStack(alignment: .trailing, spacing: 3) {
                    Text(Format.percent(cpu))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                    Meter(fraction: cpu / 100, height: 3).frame(width: 34)
                }
                .help("CPU usage")
            }
        }
        .padding(.vertical, 3)
    }
}

struct StatusDot: View {
    let state: ConnectionState

    var body: some View {
        Circle()
            .fill(color)
            .frame(width: 8, height: 8)
            .shadow(color: state == .connected ? .green.opacity(0.7) : .clear, radius: 3)
            .accessibilityLabel(label)
            .help(label)
    }

    private var color: Color {
        switch state {
        case .connected: .green
        case .connecting: .yellow
        case .failed, .untrustedHost: .red
        case .disconnected: Color(nsColor: .tertiaryLabelColor)
        }
    }

    private var label: String {
        switch state {
        case .connected: "Connected"
        case .connecting: "Connecting"
        case .failed: "Connection failed"
        case .untrustedHost: "Host key needs review"
        case .disconnected: "Not connected"
        }
    }
}

/// The account, at the foot of the sidebar: who is signed in, or the way to sign in.
private struct AccountBar: View {
    @Environment(AppModel.self) private var model
    let account: AccountStore

    var body: some View {
        VStack(spacing: 0) {
            Divider()
            HStack(spacing: 8) {
                if let user = account.user {
                    Image(systemName: "person.crop.circle.fill")
                        .foregroundStyle(.secondary)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(user.name).lineLimit(1)
                        Text(user.email).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    Menu {
                        Button("Manage Account…") {
                            NSWorkspace.shared.open(AccountService.webURL.appendingPathComponent("dashboard"))
                        }
                        Button("Sign Out") { account.signOut() }
                        Divider()
                        SettingsLink { Text("Settings…") }
                        Button("About Rackside") { AboutWindow.show(model) }
                        Button("Rackside Help") { HelpWindow.show() }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .fixedSize()
                    .help("Account, settings and about")
                } else {
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Not signed in")
                        Text("Up to \(AccountService.guestServerLimit) servers")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                    if account.isSigningIn {
                        ProgressView().controlSize(.small)
                    } else {
                        Button("Sign In…") { account.beginSignIn() }
                            .controlSize(.small)
                            .help("Sign in on the Rackside website to remove the server limit")
                    }
                    Button { AboutWindow.show(model) } label: {
                        Image(systemName: "info.circle")
                    }
                    .buttonStyle(.borderless)
                    .help("About Rackside")
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
        }
        .background(.bar)
    }
}
