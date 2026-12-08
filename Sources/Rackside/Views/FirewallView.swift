import RacksideCore
import SwiftUI

/// The server's ufw firewall: whether it is on, its rules, and adding or removing them.
struct FirewallView: View {
    let connection: SSHConnection

    @State private var status = FirewallStatus()
    @State private var selection: Int?
    @State private var loaded = false
    @State private var missing = false
    @State private var loadError: String?
    @State private var actionError: String?
    @State private var busy = false
    @State private var adding = false
    @State private var confirmingEnable = false
    @State private var confirmingDisable = false
    @State private var deleting: FirewallRule?

    private var sshPort: Int { connection.server.port }

    var body: some View {
        Table(status.rules, selection: $selection) {
            TableColumn("#") { Text(String($0.number)).monospacedDigit().foregroundStyle(.secondary) }
                .width(min: 28, ideal: 34, max: 44)
            TableColumn("Action") { rule in
                Text(rule.action.capitalized)
                    .foregroundStyle(rule.action == "ALLOW" ? Color.green : rule.action == "LIMIT" ? .orange : .red)
            }
            .width(min: 60, ideal: 70, max: 90)
            TableColumn("Port") { Text($0.target).font(.body.monospaced()) }
                .width(min: 110, ideal: 170)
            TableColumn("Direction") { rule in
                Text(rule.direction == "IN" ? "Incoming" : rule.direction == "OUT" ? "Outgoing" : "Forwarded")
                    .foregroundStyle(.secondary)
            }
            .width(min: 70, ideal: 84, max: 100)
            TableColumn("From") { rule in
                Text(rule.isAnywhere ? "Anywhere" : rule.source)
                    .font(rule.isAnywhere ? .body : .body.monospaced())
            }
            .width(min: 100, ideal: 160)
            TableColumn("Note") { Text($0.comment).foregroundStyle(.secondary).lineLimit(1) }
        }
        .contextMenu(forSelectionType: Int.self) { numbers in
            if let rule = status.rules.first(where: { numbers.contains($0.number) }) {
                Button("Delete Rule…", role: .destructive) { deleting = rule }
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            if loaded, !missing, loadError == nil { banner }
        }
        .overlay {
            if missing {
                ContentUnavailableView(
                    "ufw is not installed",
                    systemImage: "shield.slash",
                    description: Text("This screen manages the ufw firewall. Install the ufw package in Packages to use it. firewalld and plain nftables rules are not shown here.")
                )
            } else if let loadError, status.rules.isEmpty {
                ContentUnavailableView("Could not read the firewall", systemImage: "exclamationmark.triangle", description: Text(loadError))
            } else if !loaded {
                ProgressView()
            } else if status.rules.isEmpty {
                ContentUnavailableView(
                    "No rules",
                    systemImage: "shield",
                    description: Text(status.active ? "Only the default policy applies." : "Add the rules you need, then turn the firewall on.")
                )
            }
        }
        .toolbar {
            ToolbarItemGroup {
                Button { adding = true } label: { Label("Add Rule", systemImage: "plus") }
                    .disabled(missing || !loaded)
                    .help("Add a rule")
                Button {
                    deleting = status.rules.first { $0.number == selection }
                } label: {
                    Label("Delete Rule", systemImage: "trash")
                }
                .disabled(selection == nil)
                .help("Delete the selected rule")
            }
        }
        .sheet(isPresented: $adding) {
            FirewallRuleSheet { draft in await run(RemoteCommands.firewallAdd(draft)) }
        }
        .confirmationDialog("Turn the firewall on?", isPresented: $confirmingEnable) {
            if status.allowsIncoming(port: sshPort) {
                Button("Turn On") { Task { await run(RemoteCommands.firewallEnable) } }
            } else {
                Button("Allow SSH on Port \(String(sshPort)) and Turn On") {
                    Task { await run(RemoteCommands.firewallAllowSSH(port: sshPort) + " && " + RemoteCommands.firewallEnable) }
                }
                Button("Turn On Without It", role: .destructive) { Task { await run(RemoteCommands.firewallEnable) } }
            }
        } message: {
            Text(status.allowsIncoming(port: sshPort)
                ? "Connections that no rule allows will be refused. SSH on port \(String(sshPort)) is allowed, so Rackside stays connected."
                : "No rule allows SSH on port \(String(sshPort)) from everywhere. Turning the firewall on without one can lock you, and Rackside, out of this server.")
        }
        .confirmationDialog("Turn the firewall off?", isPresented: $confirmingDisable) {
            Button("Turn Off", role: .destructive) { Task { await run(RemoteCommands.firewallDisable) } }
        } message: {
            Text("Every port that a program listens on becomes reachable. The rules are kept for when you turn it on again.")
        }
        .confirmationDialog(
            deleting.map { "Delete rule \($0.number): \($0.action.capitalized) \($0.target)?" } ?? "",
            isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
            presenting: deleting
        ) { rule in
            Button("Delete", role: .destructive) { Task { await delete(rule) } }
        } message: { rule in
            Text(locksOut(rule)
                ? "This is the only rule that lets SSH in on port \(String(sshPort)). Without it you can lose access to this server, and so will Rackside."
                : "The rule stops applying at once.")
        }
        .errorAlert($actionError)
        .task {
            while !Task.isCancelled {
                if !busy { await load() }
                try? await Task.sleep(for: .seconds(8))
            }
        }
    }

    private var banner: some View {
        HStack(spacing: 10) {
            Image(systemName: status.active ? "checkmark.shield.fill" : "shield.slash")
                .font(.title3)
                .foregroundStyle(status.active ? Color.green : .secondary)
            VStack(alignment: .leading, spacing: 1) {
                Text(status.active ? "The firewall is on" : "The firewall is off").fontWeight(.medium)
                Text(status.active
                    ? (status.defaults.isEmpty ? "Rules are applied in the order listed." : "By default: \(status.defaults).")
                    : "Nothing is being filtered. The rules below apply once it is on.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if busy { ProgressView().controlSize(.small) }
            Button(status.active ? "Turn Off…" : "Turn On…") {
                if status.active { confirmingDisable = true } else { confirmingEnable = true }
            }
            .disabled(busy)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(.bar)
        .overlay(alignment: .bottom) { Divider() }
    }

    /// Whether deleting this rule would leave SSH with no way in while the firewall is on.
    private func locksOut(_ rule: FirewallRule) -> Bool {
        guard status.active, rule.allowsIncoming(port: sshPort), !rule.isIPv6 else { return false }
        return !status.rules.contains { $0.number != rule.number && !$0.isIPv6 && $0.allowsIncoming(port: sshPort) }
    }

    private func delete(_ rule: FirewallRule) async {
        // Rule numbers shift when the list changes, so make sure this is still the same rule.
        await load()
        guard status.rules.first(where: { $0.number == rule.number }) == rule else {
            actionError = "The rules changed on the server. Check the list and try again."
            return
        }
        await run(RemoteCommands.firewallDelete(rule: rule.number))
        selection = nil
    }

    @discardableResult
    private func run(_ command: String) async -> Bool {
        busy = true
        defer { busy = false }
        var succeeded = false
        do {
            let result = try await connection.runPrivileged(command)
            succeeded = result.succeeded
            if !succeeded { actionError = result.failureMessage }
        } catch {
            actionError = describe(error)
        }
        await load()
        return succeeded
    }

    private func load() async {
        do {
            let result = try await connection.runPrivileged(RemoteCommands.firewallStatus)
            if result.exitCode == 127 {
                missing = true
            } else {
                guard result.succeeded else { throw SSHConnectionError.commandFailed(result.failureMessage) }
                missing = false
                status = Parsers.firewall(result.stdout)
            }
            loadError = nil
        } catch {
            if !Task.isCancelled { loadError = describe(error) }
        }
        loaded = true
    }
}

private struct FirewallRuleSheet: View {
    let add: (FirewallRuleDraft) async -> Bool

    @Environment(\.dismiss) private var dismiss
    @State private var draft = FirewallRuleDraft()
    @State private var working = false

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Picker("Action", selection: $draft.action) {
                    ForEach(FirewallRuleDraft.Action.allCases) { Text($0.title).tag($0) }
                }
                TextField("Port", text: $draft.port, prompt: Text("443, 6000:6010 or 80,443"))
                Picker("Protocol", selection: $draft.proto) {
                    ForEach(FirewallRuleDraft.Proto.allCases) { Text($0.title).tag($0) }
                }
                TextField("From", text: $draft.source, prompt: Text("Anywhere, or an address such as 203.0.113.4"))
                TextField("Note", text: $draft.comment, prompt: Text("Optional"))
                if !draft.port.isEmpty, let problem = draft.problem {
                    Text(problem).font(.caption).foregroundStyle(.red)
                }
            }
            .formStyle(.grouped)

            Divider()
            HStack {
                Text("Applies to incoming connections.").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Add Rule") {
                    Task {
                        working = true
                        let added = await add(draft)
                        working = false
                        if added { dismiss() }
                    }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(draft.problem != nil || working)
            }
            .padding(14)
        }
        .frame(width: 460)
    }
}
