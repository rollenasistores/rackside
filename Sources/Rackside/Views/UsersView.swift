import RacksideCore
import SwiftUI

struct UsersView: View {
    let connection: SSHConnection

    private enum Mode: String, CaseIterable, Identifiable {
        case users = "Users", groups = "Groups"
        var id: String { rawValue }
    }

    @State private var mode = Mode.users
    @State private var accounts = Accounts()
    @State private var showSystem = false
    @State private var selectedUser: String?
    @State private var selectedGroup: String?
    @State private var loaded = false
    @State private var loadError: String?
    @State private var actionError: String?
    @State private var busy = false

    @State private var creatingUser = false
    @State private var editingUser: SystemUser?
    @State private var passwordFor: SystemUser?
    @State private var deletingUser: SystemUser?
    @State private var removeHome = false
    @State private var creatingGroup = false
    @State private var deletingGroup: SystemGroup?

    private var users: [SystemUser] { showSystem ? accounts.users : accounts.users.filter { !$0.isSystem } }
    private var groups: [SystemGroup] { showSystem ? accounts.groups : accounts.groups.filter { !$0.isSystem } }
    private var user: SystemUser? { accounts.users.first { $0.name == selectedUser } }
    private var group: SystemGroup? { accounts.groups.first { $0.name == selectedGroup } }

    var body: some View {
        Group {
            switch mode {
            case .users: userTable
            case .groups: groupTable
            }
        }
        .overlay {
            if let loadError {
                ContentUnavailableView("Could not list accounts", systemImage: "exclamationmark.triangle", description: Text(loadError))
            } else if !loaded {
                ProgressView()
            }
        }
        .toolbar {
            ToolbarItemGroup {
                if busy { ProgressView().controlSize(.small) }
                Picker("Show", selection: $mode) {
                    ForEach(Mode.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                Toggle(isOn: $showSystem) {
                    Label("System Accounts", systemImage: showSystem ? "eye" : "eye.slash")
                }
                .help(showSystem ? "Hide accounts that belong to services" : "Show accounts that belong to services")
                Button {
                    if mode == .users { creatingUser = true } else { creatingGroup = true }
                } label: {
                    Label(mode == .users ? "Add User" : "Add Group", systemImage: "plus")
                }
                .help(mode == .users ? "Create a user" : "Create a group")
            }
        }
        .sheet(isPresented: $creatingUser) {
            NewUserSheet(shells: accounts.shells, existing: Set(accounts.users.map(\.name))) { draft in
                run {
                    try await perform(RemoteCommands.createUser(
                        name: draft.name, fullName: draft.fullName, shell: draft.shell,
                        createHome: draft.createHome, admin: draft.admin
                    ))
                    if !draft.password.isEmpty { try await setPassword(draft.password, for: draft.name) }
                }
            }
        }
        .sheet(item: $editingUser) { user in
            EditUserSheet(user: user, shells: accounts.shells, groups: accounts.groups) { fullName, shell, groups in
                run {
                    try await perform(RemoteCommands.updateUser(name: user.name, fullName: fullName, shell: shell, groups: groups))
                }
            }
        }
        .sheet(item: $passwordFor) { user in
            PasswordSheet(user: user.name) { password in
                run { try await setPassword(password, for: user.name) }
            }
        }
        .sheet(isPresented: $creatingGroup) {
            NewGroupSheet(existing: Set(accounts.groups.map(\.name))) { name in
                run { try await perform(RemoteCommands.createGroup(name: name)) }
            }
        }
        .confirmationDialog(
            "Delete user \(deletingUser?.name ?? "")?",
            isPresented: Binding(get: { deletingUser != nil }, set: { if !$0 { deletingUser = nil } }),
            presenting: deletingUser
        ) { user in
            Button("Delete User and Home Folder", role: .destructive) {
                run { try await perform(RemoteCommands.deleteUser(name: user.name, removeHome: true)) }
            }
            Button("Delete User, Keep Files", role: .destructive) {
                run { try await perform(RemoteCommands.deleteUser(name: user.name, removeHome: false)) }
            }
        } message: { user in
            Text("\(user.name) will no longer be able to log in. Deleting the home folder (\(user.home)) cannot be undone.")
        }
        .confirmationDialog(
            "Delete group \(deletingGroup?.name ?? "")?",
            isPresented: Binding(get: { deletingGroup != nil }, set: { if !$0 { deletingGroup = nil } }),
            presenting: deletingGroup
        ) { group in
            Button("Delete Group", role: .destructive) {
                run { try await perform(RemoteCommands.deleteGroup(name: group.name)) }
            }
        } message: { _ in
            Text("Files owned by the group keep its number but lose its name.")
        }
        .errorAlert($actionError)
        .task { await load() }
    }

    // MARK: Tables

    private var userTable: some View {
        Table(users, selection: $selectedUser) {
            TableColumn("User") { user in
                HStack(spacing: 6) {
                    Image(systemName: user.isAdmin ? "person.badge.key.fill" : "person.fill")
                        .foregroundStyle(user.isAdmin ? Color.accentColor : .secondary)
                        .help(user.isAdmin ? "Administrator" : "Standard user")
                    Text(user.name)
                    if user.name == connection.server.username {
                        Text("you").font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            .width(min: 130, ideal: 170)
            TableColumn("Full name") { Text($0.fullName).foregroundStyle(.secondary) }
                .width(min: 100, ideal: 150)
            TableColumn("UID") { Text(String($0.uid)).monospacedDigit().foregroundStyle(.secondary) }
                .width(min: 50, ideal: 60, max: 80)
            TableColumn("Login") { user in
                if !user.canLogin {
                    Text("No shell").foregroundStyle(.secondary)
                } else if user.locked == true {
                    Text("Locked").foregroundStyle(.orange)
                } else {
                    Text(user.shell).font(.body.monospaced())
                }
            }
            .width(min: 90, ideal: 120)
            TableColumn("Groups") { user in
                Text(user.groups.joined(separator: ", ")).lineLimit(1).foregroundStyle(.secondary)
                    .help(user.groups.joined(separator: ", "))
            }
        }
        .contextMenu(forSelectionType: String.self) { names in
            if let user = accounts.users.first(where: { names.contains($0.name) }) {
                Button("Edit…") { editingUser = user }
                Button("Set Password…") { passwordFor = user }
                if let locked = user.locked {
                    Button(locked ? "Unlock Password" : "Lock Password") {
                        run { try await perform(RemoteCommands.setLocked(!locked, user: user.name)) }
                    }
                }
                Divider()
                Button("Delete…", role: .destructive) { deletingUser = user }
                    // Removing root or the account this connection uses would cut the branch we sit on.
                    .disabled(user.uid == 0 || user.name == connection.server.username)
            }
        } primaryAction: { names in
            if let user = accounts.users.first(where: { names.contains($0.name) }) { editingUser = user }
        }
    }

    private var groupTable: some View {
        Table(groups, selection: $selectedGroup) {
            TableColumn("Group") { Text($0.name) }
                .width(min: 130, ideal: 180)
            TableColumn("GID") { Text(String($0.gid)).monospacedDigit().foregroundStyle(.secondary) }
                .width(min: 50, ideal: 60, max: 80)
            TableColumn("Members") { group in
                Text(group.members.isEmpty ? "—" : group.members.joined(separator: ", "))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .contextMenu(forSelectionType: String.self) { names in
            if let group = accounts.groups.first(where: { names.contains($0.name) }) {
                Button("Delete…", role: .destructive) { deletingGroup = group }
                    // A user's primary group cannot be deleted while the user exists.
                    .disabled(accounts.users.contains { $0.gid == group.gid })
            }
        }
    }

    // MARK: Actions

    private func load() async {
        do {
            var loaded = Parsers.accounts(try await connection.output(RemoteCommands.accounts))
            // Password state is only visible to root; without it the lock controls are hidden.
            if let status = try? await connection.runPrivileged(RemoteCommands.passwordStatus), status.succeeded {
                let locked = Parsers.passwordStatus(status.stdout)
                for index in loaded.users.indices { loaded.users[index].locked = locked[loaded.users[index].name] }
            }
            accounts = loaded
            loadError = nil
        } catch {
            loadError = describe(error)
        }
        loaded = true
    }

    private func perform(_ command: String) async throws {
        let result = try await connection.runPrivileged(command)
        guard result.succeeded else { throw SSHConnectionError.commandFailed(result.failureMessage) }
    }

    /// The password goes to chpasswd through a file only the login user can read, removed straight after.
    private func setPassword(_ password: String, for user: String) async throws {
        let file = try await connection.temporaryPath()
        try await connection.writeFile(file, data: Data("\(user):\(password)\n".utf8), permissions: 0o600)
        do {
            try await perform(RemoteCommands.setPassword(file: file))
        } catch {
            await connection.removeFile(file)
            throw error
        }
    }

    private func run(_ work: @escaping () async throws -> Void) {
        Task {
            busy = true
            defer { busy = false }
            do {
                try await work()
            } catch {
                actionError = describe(error)
            }
            await load()
        }
    }
}

// MARK: - Sheets

private struct SheetButtons: View {
    let confirm: String
    let enabled: Bool
    let action: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        HStack {
            Spacer()
            Button("Cancel", role: .cancel) { dismiss() }
                .keyboardShortcut(.cancelAction)
            Button(confirm) {
                action()
                dismiss()
            }
            .keyboardShortcut(.defaultAction)
            .disabled(!enabled)
        }
        .padding()
    }
}

struct NewUserDraft {
    var name = ""
    var fullName = ""
    var shell = "/bin/bash"
    var password = ""
    var createHome = true
    var admin = false
}

private struct NewUserSheet: View {
    let shells: [String]
    let existing: Set<String>
    let commit: (NewUserDraft) -> Void
    @State private var draft = NewUserDraft()

    private var problem: String? {
        if draft.name.isEmpty { return nil }
        if !Validate.accountName(draft.name) {
            return "Use lowercase letters, digits, - and _, starting with a letter."
        }
        if existing.contains(draft.name) { return "A user with this name already exists." }
        if draft.password.contains(":") || draft.password.contains("\n") { return "The password cannot contain a colon." }
        return nil
    }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                TextField("Username", text: $draft.name, prompt: Text("deploy"))
                TextField("Full name", text: $draft.fullName, prompt: Text("Optional"))
                Picker("Shell", selection: $draft.shell) {
                    ForEach(shells.contains(draft.shell) ? shells : [draft.shell] + shells, id: \.self) { Text($0).tag($0) }
                }
                SecureField("Password", text: $draft.password, prompt: Text("Optional; leave empty for key-only login"))
                Toggle("Create a home folder", isOn: $draft.createHome)
                Toggle("Administrator (can use sudo)", isOn: $draft.admin)
                if let problem {
                    Text(problem).font(.caption).foregroundStyle(.red)
                }
            }
            .formStyle(.grouped)
            Divider()
            SheetButtons(confirm: "Create User", enabled: !draft.name.isEmpty && problem == nil) { commit(draft) }
        }
        .frame(width: 460)
        .fixedSize(horizontal: false, vertical: true)
    }
}

private struct EditUserSheet: View {
    let user: SystemUser
    let shells: [String]
    let groups: [SystemGroup]
    let commit: (_ fullName: String, _ shell: String, _ groups: [String]) -> Void
    @State private var fullName = ""
    @State private var shell = ""
    @State private var membership = Set<String>()

    /// Every group except the user's primary one, which is not a supplementary membership.
    private var choices: [SystemGroup] { groups.filter { $0.gid != user.gid } }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section(user.name) {
                    TextField("Full name", text: $fullName)
                    Picker("Shell", selection: $shell) {
                        ForEach(shells.contains(shell) ? shells : [shell] + shells, id: \.self) { Text($0).tag($0) }
                    }
                }
                Section("Groups") {
                    ScrollView {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 130), alignment: .leading)], alignment: .leading, spacing: 6) {
                            ForEach(choices) { group in
                                Toggle(group.name, isOn: Binding(
                                    get: { membership.contains(group.name) },
                                    set: { if $0 { membership.insert(group.name) } else { membership.remove(group.name) } }
                                ))
                                .toggleStyle(.checkbox)
                            }
                        }
                    }
                    .frame(height: 170)
                    Text("Members of sudo (or wheel) can run commands as root.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .formStyle(.grouped)
            Divider()
            SheetButtons(confirm: "Save", enabled: !fullName.contains(":")) {
                commit(fullName, shell, choices.map(\.name).filter(membership.contains))
            }
        }
        .frame(width: 520)
        .fixedSize(horizontal: false, vertical: true)
        .onAppear {
            fullName = user.fullName
            shell = user.shell
            membership = Set(user.groups)
        }
    }
}

private struct PasswordSheet: View {
    let user: String
    let commit: (String) -> Void
    @State private var password = ""
    @State private var confirmation = ""

    private var problem: String? {
        if password.contains(":") || password.contains("\n") { return "The password cannot contain a colon." }
        if !confirmation.isEmpty, password != confirmation { return "The two passwords are different." }
        return nil
    }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section("New password for \(user)") {
                    SecureField("Password", text: $password)
                    SecureField("Repeat", text: $confirmation)
                    if let problem { Text(problem).font(.caption).foregroundStyle(.red) }
                }
            }
            .formStyle(.grouped)
            Divider()
            SheetButtons(confirm: "Set Password", enabled: !password.isEmpty && password == confirmation && problem == nil) {
                commit(password)
            }
        }
        .frame(width: 420)
        .fixedSize(horizontal: false, vertical: true)
    }
}

private struct NewGroupSheet: View {
    let existing: Set<String>
    let commit: (String) -> Void
    @State private var name = ""

    private var problem: String? {
        if name.isEmpty { return nil }
        if !Validate.accountName(name) { return "Use lowercase letters, digits, - and _, starting with a letter." }
        if existing.contains(name) { return "A group with this name already exists." }
        return nil
    }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                TextField("Group name", text: $name, prompt: Text("developers"))
                if let problem { Text(problem).font(.caption).foregroundStyle(.red) }
            }
            .formStyle(.grouped)
            Divider()
            SheetButtons(confirm: "Create Group", enabled: !name.isEmpty && problem == nil) { commit(name) }
        }
        .frame(width: 400)
        .fixedSize(horizontal: false, vertical: true)
    }
}
