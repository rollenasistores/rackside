import AppKit
import RacksideCore
import SwiftUI

struct ServerEditor: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    @State private var server: Server
    @State private var portText: String
    @State private var tagsText: String
    @State private var password: String
    @State private var passphrase: String
    private let isNew: Bool

    init(server: Server, isNew: Bool) {
        self.isNew = isNew
        _server = State(initialValue: server)
        _portText = State(initialValue: String(server.port))
        _tagsText = State(initialValue: server.tags.joined(separator: ", "))
        _password = State(initialValue: isNew ? "" : Keychain.get(.password, for: server.id) ?? "")
        _passphrase = State(initialValue: isNew ? "" : Keychain.get(.passphrase, for: server.id) ?? "")
    }

    private var port: Int? {
        guard let value = Int(portText), (1...65535).contains(value) else { return nil }
        return value
    }

    /// Hosts in the person's own SSH configuration, offered as a starting point for a new server.
    private var configHosts: [SSHConfigHost] {
        let path = NSString(string: "~/.ssh/config").expandingTildeInPath
        guard let text = try? String(contentsOfFile: path, encoding: .utf8) else { return [] }
        return SSHConfig.parse(text)
    }

    /// Every other server can be a jump host.
    private var jumpCandidates: [Server] { model.servers.filter { $0.id != server.id } }

    private func fill(from host: SSHConfigHost) {
        server.name = host.alias
        server.host = host.hostName
        portText = String(host.port)
        if !host.user.isEmpty { server.username = host.user }
        server.auth = .privateKey
        server.keyPath = host.identityFile
        // ProxyJump names another host; use it when that host is already saved here.
        let jumpName = host.proxyJump.split(separator: "@").last.map(String.init) ?? ""
        server.jumpServerID = model.servers.first { !jumpName.isEmpty && ($0.name == jumpName || $0.host == jumpName) }?.id
    }

    /// Existing groups other than the one already typed.
    private var suggestedGroups: [String] {
        model.groups.filter { $0 != server.group }.prefix(4).map { $0 }
    }

    private var canSave: Bool {
        !server.host.trimmingCharacters(in: .whitespaces).isEmpty
            && !server.username.trimmingCharacters(in: .whitespaces).isEmpty
            && port != nil
    }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section("Server") {
                    if isNew, !configHosts.isEmpty {
                        Picker("Import", selection: Binding(get: { "" }, set: { alias in
                            if let host = configHosts.first(where: { $0.alias == alias }) { fill(from: host) }
                        })) {
                            Text("From ~/.ssh/config…").tag("")
                            ForEach(configHosts) { Text($0.alias).tag($0.alias) }
                        }
                        .help("Fill this form from a host in your SSH configuration")
                    }
                    TextField("Name", text: $server.name, prompt: Text("Optional"))
                    TextField("Host", text: $server.host, prompt: Text("203.0.113.10 or example.com"))
                    TextField("Port", text: $portText)
                    TextField("Username", text: $server.username)
                    TextField("Group", text: $server.group, prompt: Text("Optional, e.g. Production"))
                    if !suggestedGroups.isEmpty {
                        HStack(spacing: 6) {
                            ForEach(suggestedGroups, id: \.self) { group in
                                Button(group) { server.group = group }
                                    .buttonStyle(.bordered)
                                    .controlSize(.small)
                            }
                        }
                    }
                    TextField("Tags", text: $tagsText, prompt: Text("production, web"))
                    if !jumpCandidates.isEmpty {
                        Picker("Connect through", selection: $server.jumpServerID) {
                            Text("Directly").tag(UUID?.none)
                            ForEach(jumpCandidates) { Text($0.displayName).tag(UUID?.some($0.id)) }
                        }
                        .help("Reach this server through another one (a bastion or jump host)")
                    }
                }

                Section("Authentication") {
                    Picker("Method", selection: $server.auth) {
                        Text("SSH key").tag(AuthMethod.privateKey)
                        Text("SSH agent").tag(AuthMethod.agent)
                        Text("Password").tag(AuthMethod.password)
                    }
                    .pickerStyle(.segmented)

                    switch server.auth {
                    case .privateKey:
                        HStack {
                            TextField("Private key", text: $server.keyPath, prompt: Text("~/.ssh/id_ed25519"))
                            Button("Choose…", action: chooseKey)
                        }
                        SecureField("Passphrase", text: $passphrase, prompt: Text("Only if the key has one"))
                        Text("Ed25519, ECDSA and RSA keys in OpenSSH or PuTTY (.ppk) format are supported. Leave the path empty to use your default key.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    case .agent:
                        HStack {
                            TextField("Preferred key", text: $server.keyPath, prompt: Text("Optional, e.g. ~/.ssh/id_ed25519.pub"))
                            Button("Choose…", action: chooseKey)
                        }
                        Text("Signs in with a key held by your SSH agent, so the key never leaves it. Rackside uses the agent named by IdentityAgent in ~/.ssh/config (1Password, Secretive), or the system agent otherwise. With several keys in the agent, name a public key file to try that one first.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    case .password:
                        SecureField("Password", text: $password)
                        Text("Saved in your macOS Keychain. It is also used to answer sudo on this server.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .formStyle(.grouped)

            Divider()
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(isNew ? "Add Server" : "Save", action: save)
                    .keyboardShortcut(.defaultAction)
                    .disabled(!canSave)
            }
            .padding()
        }
        .frame(width: 480)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func chooseKey() {
        let panel = NSOpenPanel()
        panel.directoryURL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".ssh")
        panel.showsHiddenFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.message = server.auth == .agent ? "Choose the public key (.pub) of the agent key to try first" : "Choose a private key (not the .pub file)"
        if panel.runModal() == .OK, let url = panel.url {
            server.keyPath = NSString(string: url.path).abbreviatingWithTildeInPath
        }
    }

    private func save() {
        guard let port else { return }
        server.port = port
        server.name = server.name.trimmingCharacters(in: .whitespaces)
        server.host = server.host.trimmingCharacters(in: .whitespaces)
        server.username = server.username.trimmingCharacters(in: .whitespaces)
        server.keyPath = server.keyPath.trimmingCharacters(in: .whitespaces)
        server.group = server.group.trimmingCharacters(in: .whitespaces)
        server.tags = tagsText
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }

        Keychain.set(server.auth == .password ? password : nil, .password, for: server.id)
        Keychain.set(server.auth == .privateKey ? passphrase : nil, .passphrase, for: server.id)
        model.save(server)
        dismiss()
    }
}
