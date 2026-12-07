import RacksideCore
import SwiftUI

enum DetailTab: String, CaseIterable, Identifiable {
    case overview, processes, services, docker, files, terminal, logs, ports, cron, users, packages

    var id: String { rawValue }

    var title: String {
        switch self {
        case .overview: "Overview"
        case .processes: "Processes"
        case .services: "Services"
        case .docker: "Docker"
        case .files: "Files"
        case .terminal: "Terminal"
        case .logs: "Logs"
        case .ports: "Ports"
        case .cron: "Cron Jobs"
        case .users: "Users"
        case .packages: "Packages"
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
        case .logs: "text.alignleft"
        case .ports: "network"
        case .cron: "clock.arrow.circlepath"
        case .users: "person.2"
        case .packages: "archivebox"
        }
    }
}

/// The list of sections down the left of a connected server.
private struct SectionRail: View {
    @Binding var selection: DetailTab

    var body: some View {
        ScrollView {
            VStack(spacing: 2) {
                ForEach(DetailTab.allCases) { tab in
                    Button {
                        selection = tab
                    } label: {
                        Label(tab.title, systemImage: tab.icon)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(selection == tab ? Color.white : .primary)
                    .background(
                        selection == tab ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.clear),
                        in: RoundedRectangle(cornerRadius: 6)
                    )
                    .accessibilityAddTraits(selection == tab ? .isSelected : [])
                }
            }
            .padding(8)
        }
        .frame(width: 168)
        .background(.background.secondary)
    }
}

struct ServerDetailView: View {
    let session: ServerSession
    let edit: () -> Void
    @State private var tab = DetailTab.overview
    @Environment(AppModel.self) private var model

    var body: some View {
        Group {
            if model.isLocked(session.server) {
                ContentUnavailableView {
                    Label("Sign in to use this server", systemImage: "lock")
                } description: {
                    Text(AppModel.lockedMessage)
                } actions: {
                    Button("Sign In…") { model.account.beginSignIn() }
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
                VStack(spacing: 12) {
                    ProgressView()
                    Text("Connecting to \(session.server.host)…")
                        .foregroundStyle(.secondary)
                }
            case .disconnected:
                ContentUnavailableView {
                    Label(session.server.displayName, systemImage: "server.rack")
                } description: {
                    Text(session.server.address)
                } actions: {
                    Button("Connect") { Task { await session.connect() } }
                        .keyboardShortcut(.defaultAction)
                    Button("Edit…", action: edit)
                }
            case .failed(let message):
                ContentUnavailableView {
                    Label("Could not connect", systemImage: "exclamationmark.triangle")
                } description: {
                    Text(message)
                } actions: {
                    Button("Try Again") { Task { await session.connect() } }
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
                        Label("Disconnect", systemImage: "bolt.slash")
                    }
                    .help("Disconnect from this server")
                }
            }
        }
    }

    private func connected(_ connection: SSHConnection) -> some View {
        HStack(spacing: 0) {
            SectionRail(selection: $tab)
            Divider()
            Group {
                switch tab {
                case .overview: DashboardView(session: session)
                case .processes: ProcessesView(connection: connection)
                case .services: ServicesView(connection: connection)
                case .docker: DockerView(connection: connection)
                case .files: FilesView(connection: connection)
                case .terminal: TerminalPane(session: session)
                case .logs: LogsView(connection: connection)
                case .ports: PortsView(connection: connection)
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
