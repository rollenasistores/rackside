import RacksideCore
import SwiftUI

struct PortsView: View {
    let connection: SSHConnection

    private enum Mode: String, CaseIterable, Identifiable {
        case listening = "Listening", connections = "Connections"
        var id: String { rawValue }
    }

    @State private var mode = Mode.listening
    @State private var sockets: [SocketEntry] = []
    @State private var sortOrder = [KeyPathComparator(\SocketEntry.portNumber)]
    @State private var search = ""
    @State private var loaded = false
    @State private var loadError: String?

    private var rows: [SocketEntry] {
        let query = search.trimmingCharacters(in: .whitespaces).lowercased()
        let filtered = query.isEmpty ? sockets : sockets.filter {
            $0.process.lowercased().contains(query) || $0.localPort == query
                || $0.localAddress.contains(query) || $0.peer.contains(query)
        }
        return filtered.sorted(using: sortOrder)
    }

    var body: some View {
        Table(rows, sortOrder: $sortOrder) {
            TableColumn("Port", value: \.portNumber) { Text($0.localPort).monospacedDigit() }
                .width(min: 50, ideal: 70, max: 90)
            TableColumn("Protocol", value: \.proto) { Text($0.proto.uppercased()) }
                .width(min: 60, ideal: 70, max: 90)
            TableColumn("Process", value: \.process) { socket in
                Text(socket.process.isEmpty ? "—" : socket.process)
                    .help(socket.process.isEmpty ? "Only root can see which process owns this socket." : "")
            }
            .width(min: 100, ideal: 160)
            TableColumn("PID") { Text($0.pid.map(String.init) ?? "—").monospacedDigit().foregroundStyle(.secondary) }
                .width(min: 50, ideal: 64, max: 90)
            TableColumn("Address", value: \.localAddress) { Text($0.localAddress).font(.body.monospaced()) }
                .width(min: 110, ideal: 160)
            TableColumn(mode == .listening ? "Reachable from" : "Remote", value: \.peer) { socket in
                if mode == .listening {
                    Text(socket.isPublic ? "Other machines" : "This server only")
                        .foregroundStyle(socket.isPublic ? .primary : .secondary)
                } else {
                    Text(socket.peer).font(.body.monospaced())
                }
            }
        }
        .overlay {
            if let loadError, sockets.isEmpty {
                ContentUnavailableView("Could not list ports", systemImage: "exclamationmark.triangle", description: Text(loadError))
            } else if !loaded {
                ProgressView()
            } else if rows.isEmpty {
                ContentUnavailableView(
                    mode == .listening ? "No listening ports" : "No open connections",
                    systemImage: "network",
                    description: Text(search.isEmpty ? "" : "Nothing matches “\(search)”.")
                )
            }
        }
        .searchable(text: $search, prompt: "Port, process or address")
        .toolbar {
            ToolbarItem {
                Picker("Show", selection: $mode) {
                    ForEach(Mode.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
            }
        }
        .task(id: mode) {
            loaded = false
            sockets = []
            while !Task.isCancelled {
                await load()
                try? await Task.sleep(for: .seconds(4))
            }
        }
    }

    private func load() async {
        do {
            // Root sees the owning process of every socket; other users only their own.
            let result = try await connection.runElevatedIfPossible(
                mode == .listening ? RemoteCommands.listeningPorts : RemoteCommands.connections
            )
            guard result.succeeded else {
                throw SSHConnectionError.commandFailed(
                    result.exitCode == 127 ? "The ss command (package iproute2) is not installed on this server." : result.failureMessage
                )
            }
            sockets = Parsers.sockets(result.stdout)
            loadError = nil
        } catch {
            if !Task.isCancelled { loadError = describe(error) }
        }
        loaded = true
    }
}
