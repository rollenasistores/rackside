import RacksideCore
import SwiftUI

struct ProcessesView: View {
    let connection: SSHConnection

    @State private var processes: [RemoteProcess] = []
    @State private var sortOrder = [KeyPathComparator(\RemoteProcess.cpuPercent, order: .reverse)]
    @State private var selection = Set<Int>()
    @State private var search = ""
    @State private var loaded = false
    @State private var loadError: String?
    @State private var actionError: String?
    @State private var confirmingKill = false
    @State private var forceKill = false

    private var rows: [RemoteProcess] {
        let query = search.trimmingCharacters(in: .whitespaces).lowercased()
        let filtered = query.isEmpty ? processes : processes.filter {
            $0.command.lowercased().contains(query) || $0.user.lowercased().contains(query) || String($0.pid) == query
        }
        return filtered.sorted(using: sortOrder)
    }

    private var selected: [RemoteProcess] { processes.filter { selection.contains($0.pid) } }

    var body: some View {
        Table(rows, selection: $selection, sortOrder: $sortOrder) {
            TableColumn("PID", value: \.pid) { Text(String($0.pid)).monospacedDigit() }
                .width(min: 50, ideal: 60, max: 72)
            TableColumn("Name", value: \.name)
                .width(min: 100, ideal: 130, max: 160)
            TableColumn("User", value: \.user)
                .width(min: 60, ideal: 70, max: 90)
            TableColumn("CPU", value: \.cpuPercent) { Text(String(format: "%.1f%%", $0.cpuPercent)).monospacedDigit() }
                .width(min: 50, ideal: 60, max: 72)
            TableColumn("Memory", value: \.residentBytes) { process in
                Text("\(Format.bytes(process.residentBytes))  (\(String(format: "%.1f%%", process.memoryPercent)))")
                    .monospacedDigit()
            }
            .width(min: 110, ideal: 130, max: 150)
            TableColumn("Command", value: \.command) {
                Text($0.command)
                    .font(.system(.callout, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .help($0.command)
            }
            .width(min: 160, ideal: 420)
        }
        .contextMenu(forSelectionType: Int.self) { ids in
            if !ids.isEmpty {
                Button("Quit (SIGTERM)") { askToKill(ids, force: false) }
                Button("Force Quit (SIGKILL)") { askToKill(ids, force: true) }
            }
        }
        .overlay {
            if let loadError, processes.isEmpty {
                ContentUnavailableView("Could not list processes", systemImage: "exclamationmark.triangle", description: Text(loadError))
            } else if !loaded {
                ProgressView()
            } else if rows.isEmpty {
                ContentUnavailableView.search(text: search)
            }
        }
        .searchable(text: $search, prompt: "Command, user or PID")
        .toolbar {
            ToolbarItemGroup {
                Button {
                    askToKill(selection, force: false)
                } label: {
                    Label("Quit Process", systemImage: "xmark.circle")
                }
                .disabled(selection.isEmpty)
                .help("Send SIGTERM to the selected processes")
            }
        }
        .confirmationDialog(killTitle, isPresented: $confirmingKill) {
            Button(forceKill ? "Force Quit" : "Quit", role: .destructive) {
                Task { await kill() }
            }
        } message: {
            Text(forceKill
                ? "SIGKILL stops the process immediately. It gets no chance to save its work."
                : "SIGTERM asks the process to shut down cleanly.")
        }
        .errorAlert($actionError)
        .task {
            while !Task.isCancelled {
                await load()
                try? await Task.sleep(for: .seconds(3))
            }
        }
    }

    private var killTitle: String {
        let targets = selected
        let verb = forceKill ? "Force quit" : "Quit"
        if targets.count == 1, let process = targets.first {
            return "\(verb) \(process.name) (PID \(process.pid))?"
        }
        return "\(verb) \(targets.count) processes?"
    }

    private func askToKill(_ ids: Set<Int>, force: Bool) {
        selection = ids
        forceKill = force
        confirmingKill = true
    }

    private func load() async {
        do {
            processes = Parsers.processes(try await connection.output(RemoteCommands.processes))
                // Leave out the listing command itself, which only exists for the moment it runs.
                .filter { !$0.command.contains(RemoteCommands.processes) }
            loadError = nil
        } catch {
            if !Task.isCancelled { loadError = describe(error) }
        }
        loaded = true
    }

    private func kill() async {
        for process in selected {
            let command = RemoteCommands.kill(pid: process.pid, force: forceKill)
            do {
                // Other users' processes can only be signalled as root.
                let result = process.user == connection.server.username
                    ? try await connection.run(command)
                    : try await connection.runPrivileged(command)
                if !result.succeeded {
                    actionError = "\(process.name) (PID \(process.pid)): \(result.failureMessage)"
                    break
                }
            } catch {
                actionError = describe(error)
                break
            }
        }
        selection = []
        await load()
    }
}
