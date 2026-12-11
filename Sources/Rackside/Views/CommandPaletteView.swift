import RacksideCore
import SwiftUI

struct CommandSnippet: Identifiable, Codable, Equatable {
    var id = UUID()
    var name: String
    var command: String

    static let defaults: [CommandSnippet] = [
        CommandSnippet(name: "Disk Usage", command: "df -h"),
        CommandSnippet(name: "Memory Usage", command: "free -h"),
        CommandSnippet(name: "Docker Containers", command: "docker ps --format 'table {{.Names}}\\t{{.Status}}\\t{{.Ports}}'"),
        CommandSnippet(name: "System Uptime & Load", command: "uptime"),
        CommandSnippet(name: "Nginx Test & Reload", command: "sudo nginx -t && sudo systemctl reload nginx"),
    ]
}

struct CommandPaletteView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    @State private var query = ""
    @State private var snippets: [CommandSnippet] = Self.loadSnippets()
    @State private var addingSnippet = false
    @State private var newName = ""
    @State private var newCommand = ""
    @State private var runningOutput: String?
    @State private var runningTitle = ""
    @State private var isRunning = false

    private static let storageKey = "rackside.commandSnippets"

    private static func loadSnippets() -> [CommandSnippet] {
        guard let data = UserDefaults.standard.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode([CommandSnippet].self, from: data),
              !decoded.isEmpty else {
            return CommandSnippet.defaults
        }
        return decoded
    }

    private func saveSnippets() {
        if let data = try? JSONEncoder().encode(snippets) {
            UserDefaults.standard.set(data, forKey: Self.storageKey)
        }
    }

    private var matchingServers: [Server] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return model.servers }
        return model.servers.filter {
            $0.displayName.lowercased().contains(q) || $0.host.lowercased().contains(q) || $0.group.lowercased().contains(q)
        }
    }

    private var matchingSnippets: [CommandSnippet] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return snippets }
        return snippets.filter {
            $0.name.lowercased().contains(q) || $0.command.lowercased().contains(q)
        }
    }

    private var connectedSessions: [(server: Server, session: ServerSession)] {
        model.servers.compactMap { server in
            let s = model.session(for: server)
            return s.connection != nil ? (server, s) : nil
        }
    }

    private var activeSession: ServerSession? {
        guard let id = model.selection, let server = model.servers.first(where: { $0.id == id }) else { return nil }
        return model.session(for: server)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField("Jump to server or run a snippet…", text: $query)
                    .textFieldStyle(.plain)
                    .font(.system(size: 15))
                Button {
                    addingSnippet.toggle()
                } label: {
                    Label("New Snippet", systemImage: "plus")
                        .font(.caption)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                Button("Esc") { dismiss() }
                    .keyboardShortcut(.escape, modifiers: [])
                    .buttonStyle(.borderless)
                    .foregroundStyle(.secondary)
                    .font(.caption)
            }
            .padding(14)

            Divider()

            if addingSnippet {
                HStack(spacing: 8) {
                    TextField("Name (e.g. Deploy)", text: $newName)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 150)
                    TextField("Shell command", text: $newCommand)
                        .textFieldStyle(.roundedBorder)
                    Button("Save") {
                        let name = newName.trimmingCharacters(in: .whitespaces)
                        let cmd = newCommand.trimmingCharacters(in: .whitespaces)
                        guard !name.isEmpty, !cmd.isEmpty else { return }
                        snippets.insert(CommandSnippet(name: name, command: cmd), at: 0)
                        saveSnippets()
                        newName = ""
                        newCommand = ""
                        addingSnippet = false
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                }
                .padding(12)
                Divider()
            }

            if let output = runningOutput {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(runningTitle).font(.headline)
                        Spacer()
                        if isRunning { ProgressView().controlSize(.small) }
                        Button("Back") { runningOutput = nil }
                            .controlSize(.small)
                    }
                    ScrollView {
                        Text(output.isEmpty ? "(no output)" : output)
                            .font(.system(.caption, design: .monospaced))
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .padding(14)
                .frame(maxHeight: .infinity)
            } else {
                List {
                    if !matchingServers.isEmpty {
                        Section("Servers") {
                            ForEach(matchingServers) { server in
                                let session = model.session(for: server)
                                Button {
                                    model.selection = server.id
                                    dismiss()
                                } label: {
                                    HStack {
                                        Circle()
                                            .fill(session.isConnected ? Color.green : Color.secondary.opacity(0.4))
                                            .frame(width: 8, height: 8)
                                        Text(server.displayName).fontWeight(.medium)
                                        Text(server.host).foregroundStyle(.secondary).font(.caption)
                                        Spacer()
                                        if !server.group.isEmpty {
                                            Text(server.group)
                                                .font(.caption2)
                                                .padding(.horizontal, 6)
                                                .padding(.vertical, 2)
                                                .background(.quaternary, in: Capsule())
                                        }
                                    }
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    if !matchingSnippets.isEmpty {
                        Section(activeSession?.isConnected == true ? "Run Snippet on Selected Server" : "Snippets (connect to a server to run)") {
                            ForEach(matchingSnippets) { snippet in
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(snippet.name).fontWeight(.medium)
                                        Text(snippet.command)
                                            .font(.system(.caption, design: .monospaced))
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                    }
                                    Spacer()
                                    Button("Run") { runSnippet(snippet) }
                                        .buttonStyle(.bordered)
                                        .controlSize(.small)
                                        .disabled(activeSession?.connection == nil)
                                    if connectedSessions.count > 1 {
                                        Button("All (\(connectedSessions.count))") { runSnippetOnAll(snippet) }
                                            .buttonStyle(.bordered)
                                            .controlSize(.small)
                                    }
                                    Button(role: .destructive) {
                                        snippets.removeAll { $0.id == snippet.id }
                                        saveSnippets()
                                    } label: {
                                        Image(systemName: "trash").font(.caption)
                                    }
                                    .buttonStyle(.borderless)
                                }
                            }
                        }
                    }
                }
                .listStyle(.inset)
            }
        }
        .frame(width: 560, height: 420)
    }

    private func runSnippetOnAll(_ snippet: CommandSnippet) {
        let targets = connectedSessions
        guard !targets.isEmpty else { return }
        runningTitle = "\(snippet.name) (All \(targets.count) servers)"
        runningOutput = "Running `\(snippet.command)` on \(targets.count) servers…"
        isRunning = true
        Task {
            let results = await withTaskGroup(of: (String, String).self) { group in
                for (server, session) in targets {
                    guard let conn = session.connection else { continue }
                    let name = server.displayName
                    group.addTask {
                        do {
                            let res = try await conn.run(snippet.command)
                            let text = res.stdout.isEmpty ? res.stderr : res.stdout
                            return (name, text.isEmpty ? "(no output)" : text)
                        } catch {
                            return (name, "Error: \(error.localizedDescription)")
                        }
                    }
                }
                var collected: [(String, String)] = []
                for await item in group { collected.append(item) }
                return collected.sorted { $0.0 < $1.0 }
            }
            let combined = results.map { "=== \($0.0) ===\n\($0.1)" }.joined(separator: "\n\n")
            await MainActor.run {
                runningOutput = combined
                isRunning = false
            }
        }
    }

    private func runSnippet(_ snippet: CommandSnippet) {
        guard let conn = activeSession?.connection else { return }
        runningTitle = snippet.name
        runningOutput = "Running `\(snippet.command)`…"
        isRunning = true
        Task {
            do {
                let result = try await conn.run(snippet.command)
                await MainActor.run {
                    runningOutput = result.stdout.isEmpty ? result.stderr : result.stdout
                    isRunning = false
                }
            } catch {
                await MainActor.run {
                    runningOutput = "Error: \(error.localizedDescription)"
                    isRunning = false
                }
            }
        }
    }
}
