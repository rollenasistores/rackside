import RacksideCore
import SwiftUI

enum DetailTab: String, CaseIterable, Identifiable {
    case overview, processes, services, docker, files, terminal, tunnels, logs, ports, cron, users, packages, firewall, certificates

    var id: String { rawValue }

    var title: String {
        switch self {
        case .overview: "Overview"
        case .processes: "Processes"
        case .services: "Services"
        case .docker: "Docker"
        case .files: "Files"
        case .terminal: "Terminal"
        case .tunnels: "Tunnels"
        case .logs: "Logs"
        case .ports: "Ports"
        case .cron: "Cron Jobs"
        case .users: "Users"
        case .packages: "Packages"
        case .firewall: "Firewall"
        case .certificates: "Certificates"
        }
    }

    var icon: String {
        switch self {
        case .overview: "gauge.with.dots.needle.50percent"
        case .processes: "cpu"
        case .services: "gearshape.2"
        case .docker: "shippingbox"
        case .files: "folder"
        case .terminal: "terminal"
        case .tunnels: "point.3.connected.trianglepath.dotted"
        case .logs: "text.alignleft"
        case .ports: "network"
        case .cron: "clock.arrow.circlepath"
        case .users: "person.2"
        case .packages: "archivebox"
        case .firewall: "shield.lefthalf.filled"
        case .certificates: "lock.doc"
        }
    }
}

extension DetailTab {
    /// The sections, grouped by what you come to them for.
    static let groups: [(title: String, tabs: [DetailTab])] = [
        ("Monitor", [.overview, .processes, .services, .logs, .ports]),
        ("Manage", [.docker, .files, .cron, .users, .packages]),
        ("Secure", [.firewall, .certificates]),
        ("Access", [.terminal, .tunnels]),
    ]

    /// Command-1 to Command-9, then Command-0, in the order the rail lists them. The View menu owns
    /// these shortcuts; the rail only mentions them in its tooltips.
    var shortcut: KeyEquivalent? {
        let ordered = Self.groups.flatMap(\.tabs)
        guard let index = ordered.firstIndex(of: self), index < 10 else { return nil }
        return KeyEquivalent(Character(String((index + 1) % 10)))
    }
}

/// The list of sections down the left of a connected server.
private struct SectionRail: View {
    @Binding var selection: DetailTab

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 2) {
                ForEach(DetailTab.groups, id: \.title) { group in
                    Text(group.title.uppercased())
                        .font(.caption2.weight(.semibold))
                        .kerning(0.6)
                        .foregroundStyle(.tertiary)
                        .padding(.horizontal, 10)
                        .padding(.top, group.title == DetailTab.groups.first?.title ? 4 : 14)
                        .padding(.bottom, 3)
                    ForEach(group.tabs) { tab in
                        row(tab)
                    }
                }
            }
            .padding(8)
        }
        .frame(width: 176)
        .background(.background.secondary)
    }

    private func row(_ tab: DetailTab) -> some View {
        let selected = selection == tab
        return Button {
            selection = tab
        } label: {
            HStack(spacing: 8) {
                Image(systemName: tab.icon)
                    .frame(width: 18)
                    .foregroundStyle(selected ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                Text(tab.title)
                    .fontWeight(selected ? .medium : .regular)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .background(
            selected ? AnyShapeStyle(.tint.opacity(0.16)) : AnyShapeStyle(.clear),
            in: RoundedRectangle(cornerRadius: 7)
        )
        .help(tab.shortcut.map { "\(tab.title) (⌘\($0.character))" } ?? tab.title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// What a server shows before it is connected: who it is, and the one thing to do next.
private struct ConnectionCard<Actions: View>: View {
    let server: Server
    var symbol = "server.rack"
    var symbolColor: Color = .brand
    var title: String?
    var message: String?
    @ViewBuilder let actions: Actions

    var body: some View {
        VStack(spacing: 0) {
            Image(systemName: symbol)
                .font(.system(size: 30, weight: .medium))
                .foregroundStyle(symbolColor)
                .frame(width: 72, height: 72)
                .background(symbolColor.opacity(0.14), in: RoundedRectangle(cornerRadius: 18))

            Text(title ?? server.displayName)
                .font(.title2.weight(.semibold))
                .padding(.top, 18)
            Text(server.address)
                .font(.callout.monospaced())
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
                .padding(.top, 4)

            if !server.tags.isEmpty || !server.group.isEmpty {
                HStack(spacing: 6) {
                    if !server.group.isEmpty { Chip(text: server.group, systemImage: "folder") }
                    ForEach(server.tags, id: \.self) { Chip(text: $0) }
                }
                .padding(.top, 12)
            }

            if let message {
                Text(message)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .textSelection(.enabled)
                    .frame(maxWidth: 420)
                    .padding(.top, 16)
            }

            HStack(spacing: 10) { actions }
                .controlSize(.large)
                .padding(.top, 24)
        }
        .padding(40)
    }
}

struct ServerDetailView: View {
    let session: ServerSession
    let edit: () -> Void
    @Environment(AppModel.self) private var model

    var body: some View {
        Group {
            if model.isLocked(session.server) {
                ConnectionCard(
                    server: session.server, symbol: "lock.fill", symbolColor: .secondary,
                    title: "Sign in to use this server", message: AppModel.lockedMessage
                ) {
                    Button("Sign In…") { model.account.beginSignIn() }
                        .buttonStyle(.borderedProminent)
                        .keyboardShortcut(.defaultAction)
                    Button("Edit…", action: edit)
                }
            } else {
                unlocked
            }
        }
        .onChange(of: model.isLocked(session.server)) { _, locked in
            // Signing in clears the notice a refused connection left behind.
            if !locked, case .failed = session.state { session.disconnect() }
        }
    }

    private var unlocked: some View {
        Group {
            switch session.state {
            case .connected:
                if let connection = session.connection {
                    connected(connection)
                }
            case .connecting:
                ConnectionCard(server: session.server, message: "Connecting…") {
                    ProgressView().controlSize(.small)
                    Button("Cancel") { session.disconnect() }
                }
            case .disconnected:
                ConnectionCard(server: session.server) {
                    Button {
                        Task { await session.connect() }
                    } label: {
                        Label("Connect", systemImage: "bolt.fill").padding(.horizontal, 6)
                    }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
                    Button("Edit…", action: edit)
                }
            case .failed(let message):
                ConnectionCard(
                    server: session.server, symbol: "exclamationmark.triangle.fill", symbolColor: .orange,
                    title: "Could not connect", message: message
                ) {
                    Button("Try Again") { Task { await session.connect() } }
                        .buttonStyle(.borderedProminent)
                        .keyboardShortcut(.defaultAction)
                    Button("Edit…", action: edit)
                }
            case .untrustedHost(let hostKey, let changed):
                HostKeyPrompt(session: session, hostKey: hostKey, changed: changed)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .navigationTitle(session.server.displayName)
        .navigationSubtitle(session.server.address)
        .toolbar {
            if session.isConnected {
                ToolbarItem {
                    Button {
                        session.disconnect()
                    } label: {
                        Label("Disconnect", systemImage: "power")
                            .labelStyle(.titleAndIcon)
                    }
                    .help("Close the connection to this server")
                }
            }
        }
    }

    private func connected(_ connection: SSHConnection) -> some View {
        HStack(spacing: 0) {
            SectionRail(selection: Binding(get: { session.tab }, set: { session.tab = $0 }))
            Divider()
            Group {
                switch session.tab {
                case .overview: DashboardView(session: session)
                case .processes: ProcessesView(connection: connection)
                case .services: ServicesView(connection: connection)
                case .docker: DockerView(connection: connection, server: session.server)
                case .files: FilesView(connection: connection)
                case .terminal: TerminalPane(session: session)
                case .tunnels: TunnelsView(session: session)
                case .logs: LogsView(connection: connection)
                case .ports: PortsView(connection: connection)
                case .firewall: FirewallView(connection: connection)
                case .certificates: CertificatesView(connection: connection)
                case .cron: CronView(connection: connection)
                case .users: UsersView(connection: connection)
                case .packages: PackagesView(connection: connection)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

private struct HostKeyPrompt: View {
    let session: ServerSession
    let hostKey: String
    let changed: Bool

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: changed ? "exclamationmark.shield" : "lock.shield")
                .font(.system(size: 44))
                .foregroundStyle(changed ? .red : .secondary)

            Text(changed ? "This server's host key has changed" : "Trust this server?")
                .font(.title2.weight(.semibold))

            Text(
                changed
                    ? "The key \(session.server.host) presented is different from the one you trusted before. That happens when a server is reinstalled, and also when someone is intercepting the connection. Continue only if you know why it changed."
                    : "This is the first time you are connecting to \(session.server.host). Compare the fingerprint with the one your hosting provider shows, or with the output of ssh-keygen -lf on the server."
            )
            .multilineTextAlignment(.center)
            .foregroundStyle(.secondary)
            .frame(maxWidth: 460)

            Text(HostKeyFingerprint.sha256(hostKey))
                .font(.system(.body, design: .monospaced))
                .textSelection(.enabled)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(.quaternary, in: RoundedRectangle(cornerRadius: 6))

            HStack {
                Button("Cancel", role: .cancel) { session.disconnect() }
                Button(changed ? "Trust New Key and Connect" : "Trust and Connect") {
                    Task { await session.trustHostAndConnect(hostKey: hostKey) }
                }
            }
        }
        .padding(32)
    }
}

// MARK: - Shared pieces

/// A sheet that shows text fetched from the server (service journal, container logs).
struct LogSheet: View {
    let title: String
    /// False for one-off operations (an install), where running it again is not a refresh.
    var allowsRefresh = true
    let load: () async throws -> String
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var isLoading = true
    @State private var error: String?

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(title).font(.headline)
                Spacer()
                if isLoading { ProgressView().controlSize(.small) }
                if allowsRefresh {
                    Button {
                        Task { await reload() }
                    } label: {
                        Label("Refresh", systemImage: "arrow.clockwise")
                    }
                    .disabled(isLoading)
                }
                Button("Done") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                    .disabled(isLoading && !allowsRefresh)
            }
            .padding()
            Divider()
            ScrollViewReader { proxy in
                ScrollView([.vertical, .horizontal]) {
                    Text(error ?? (text.isEmpty && !isLoading ? "No output." : text))
                        .font(.system(.callout, design: .monospaced))
                        .foregroundStyle(error == nil ? .primary : .secondary)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding()
                        .id("log")
                }
                .onChange(of: text) { proxy.scrollTo("log", anchor: .bottom) }
            }
            .background(Color(nsColor: .textBackgroundColor))
        }
        .frame(minWidth: 760, minHeight: 480)
        .task { await reload() }
    }

    private func reload() async {
        isLoading = true
        defer { isLoading = false }
        do {
            text = try await load()
            error = nil
        } catch {
            self.error = describe(error)
        }
    }
}

struct LogRequest: Identifiable {
    let id = UUID()
    let title: String
    var allowsRefresh = true
    let load: () async throws -> String
}

extension View {
    /// Shows a failure from a server action as an alert.
    func errorAlert(_ message: Binding<String?>) -> some View {
        alert(
            "That didn't work",
            isPresented: Binding(get: { message.wrappedValue != nil }, set: { if !$0 { message.wrappedValue = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(message.wrappedValue ?? "")
        }
    }
}
