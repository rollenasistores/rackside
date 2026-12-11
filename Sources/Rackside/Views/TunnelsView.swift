import Foundation
import RacksideCore
import SwiftUI

struct SSHTunnel: Identifiable, Codable, Equatable {
    var id = UUID()
    var name: String
    var localPort: Int
    var remoteHost: String = "127.0.0.1"
    var remotePort: Int
}

@MainActor
@Observable
final class TunnelManager {
    static let shared = TunnelManager()
    private var processes: [UUID: Process] = [:]
    private(set) var active: Set<UUID> = []
    private(set) var errors: [UUID: String] = [:]

    func isRunning(_ id: UUID) -> Bool { active.contains(id) }

    func start(_ tunnel: SSHTunnel, server: Server) {
        stop(tunnel.id)
        errors[tunnel.id] = nil
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/ssh")
        var args = [
            "-N",
            "-o", "ExitOnForwardFailure=yes",
            "-o", "ServerAliveInterval=30",
            "-o", "BatchMode=yes",
            "-p", "\(server.port)",
            "-L", "127.0.0.1:\(tunnel.localPort):\(tunnel.remoteHost):\(tunnel.remotePort)",
        ]
        if server.auth == .privateKey, !server.keyPath.isEmpty {
            args += ["-i", (server.keyPath as NSString).expandingTildeInPath]
        }
        args.append("\(server.username)@\(server.host)")
        proc.arguments = args

        let errPipe = Pipe()
        proc.standardError = errPipe
        proc.terminationHandler = { [weak self] p in
            let data = errPipe.fileHandleForReading.readDataToEndOfFile()
            let msg = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            Task { @MainActor in
                self?.active.remove(tunnel.id)
                self?.processes.removeValue(forKey: tunnel.id)
                if p.terminationStatus != 0 && !msg.isEmpty {
                    self?.errors[tunnel.id] = msg
                }
            }
        }
        do {
            try proc.run()
            processes[tunnel.id] = proc
            active.insert(tunnel.id)
        } catch {
            errors[tunnel.id] = error.localizedDescription
        }
    }

    func stop(_ id: UUID) {
        if let proc = processes.removeValue(forKey: id) {
            proc.terminate()
        }
        active.remove(id)
    }
}

struct TunnelsView: View {
    let session: ServerSession
    @State private var tunnels: [SSHTunnel] = []
    @State private var name = ""
    @State private var localPort = "5432"
    @State private var remoteHost = "127.0.0.1"
    @State private var remotePort = "5432"
    private let manager = TunnelManager.shared

    private var storageKey: String { "rackside.tunnels.\(session.server.id.uuidString)" }

    private func load() {
        guard let data = UserDefaults.standard.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode([SSHTunnel].self, from: data) else { return }
        tunnels = decoded
    }

    private func save() {
        if let data = try? JSONEncoder().encode(tunnels) {
            UserDefaults.standard.set(data, forKey: storageKey)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("SSH Tunnels").font(.title3.weight(.semibold))
                    Text("Forward remote ports (Postgres, Redis, internal dashboards) to localhost.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Menu("Quick Preset") {
                    Button("PostgreSQL (5432 → 5432)") { addPreset("PostgreSQL", 5432) }
                    Button("Redis (6379 → 6379)") { addPreset("Redis", 6379) }
                    Button("MySQL (3306 → 3306)") { addPreset("MySQL", 3306) }
                    Button("Web / Admin (8080 → 8080)") { addPreset("Web", 8080) }
                }
                .controlSize(.small)
            }

            HStack(spacing: 8) {
                TextField("Name", text: $name).textFieldStyle(.roundedBorder).frame(width: 120)
                TextField("Local port", text: $localPort).textFieldStyle(.roundedBorder).frame(width: 80)
                Text("→").foregroundStyle(.secondary)
                TextField("Remote host", text: $remoteHost).textFieldStyle(.roundedBorder).frame(width: 110)
                Text(":").foregroundStyle(.secondary)
                TextField("Remote port", text: $remotePort).textFieldStyle(.roundedBorder).frame(width: 80)
                Button("Add") {
                    guard let lp = Int(localPort), let rp = Int(remotePort), (1...65535).contains(lp), (1...65535).contains(rp) else { return }
                    let label = name.trimmingCharacters(in: .whitespaces).isEmpty ? "Port \(rp)" : name.trimmingCharacters(in: .whitespaces)
                    tunnels.append(SSHTunnel(name: label, localPort: lp, remoteHost: remoteHost.isEmpty ? "127.0.0.1" : remoteHost, remotePort: rp))
                    save()
                    name = ""
                }
                .buttonStyle(.borderedProminent)
            }

            if tunnels.isEmpty {
                ContentUnavailableView(
                    "No SSH Tunnels",
                    systemImage: "point.3.connected.trianglepath.dotted",
                    description: Text("Add a local port forward or pick a Quick Preset above.")
                )
            } else {
                List {
                    ForEach(tunnels) { tunnel in
                        let running = manager.isRunning(tunnel.id)
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Circle()
                                    .fill(running ? Color.green : Color.secondary.opacity(0.4))
                                    .frame(width: 8, height: 8)
                                Text(tunnel.name).fontWeight(.medium)
                                Text("localhost:\(tunnel.localPort) → \(tunnel.remoteHost):\(tunnel.remotePort)")
                                    .font(.system(.caption, design: .monospaced))
                                    .foregroundStyle(.secondary)
                                Spacer()
                                Button(running ? "Stop" : "Start") {
                                    if running { manager.stop(tunnel.id) } else { manager.start(tunnel, server: session.server) }
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                                Button(role: .destructive) {
                                    manager.stop(tunnel.id)
                                    tunnels.removeAll { $0.id == tunnel.id }
                                    save()
                                } label: {
                                    Image(systemName: "trash").font(.caption)
                                }
                                .buttonStyle(.borderless)
                            }
                            if let err = manager.errors[tunnel.id] {
                                Text(err).font(.caption2).foregroundStyle(.red).lineLimit(2)
                            }
                        }
                    }
                }
                .listStyle(.inset)
            }
        }
        .padding(16)
        .onAppear(perform: load)
    }

    private func addPreset(_ label: String, _ port: Int) {
        tunnels.append(SSHTunnel(name: label, localPort: port, remoteHost: "127.0.0.1", remotePort: port))
        save()
    }
}
