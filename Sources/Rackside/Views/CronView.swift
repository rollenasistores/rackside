import RacksideCore
import SwiftUI

struct CronView: View {
    let connection: SSHConnection

    /// Whose crontab is shown. Nil means the login user's own.
    @State private var owner: String?
    @State private var crontab = Crontab(text: "")
    @State private var selection: Int?
    @State private var loaded = false
    @State private var loadError: String?
    @State private var actionError: String?
    @State private var editing: Draft?
    @State private var deleting: CronJob?

    private struct Draft: Identifiable {
        let id = UUID()
        var jobID: Int?
        var schedule: String
        var command: String
        var enabled: Bool
    }

    private var loginUser: String { connection.server.username }

    @State private var showSystem = false
    @State private var systemJobs: [SystemCronJob] = []

    var body: some View {
        Group {
            if showSystem { systemTable } else { userTable }
        }
        .toolbar {
            ToolbarItem {
                Picker("Scope", selection: $showSystem) {
                    Text("User").tag(false)
                    Text("System").tag(true)
                }
                .pickerStyle(.segmented)
                .help("Your own jobs, or the ones in /etc/crontab and /etc/cron.d")
            }
        }
        .task(id: showSystem) {
            guard showSystem else { return }
            systemJobs = Parsers.systemCron((try? await connection.output(RemoteCommands.systemCrontabs)) ?? "")
        }
    }

    /// Jobs installed by packages and administrators. Shown for reference; edit them in Files.
    private var systemTable: some View {
        Table(systemJobs) {
            TableColumn("When") { job in
                VStack(alignment: .leading, spacing: 1) {
                    Text(CronSchedule.describe(job.schedule) ?? job.schedule)
                    if CronSchedule.describe(job.schedule) != nil {
                        Text(job.schedule).font(.caption.monospaced()).foregroundStyle(.secondary)
                    }
                }
            }
            .width(min: 160, ideal: 220)
            TableColumn("Runs as") { Text($0.user) }
                .width(min: 60, ideal: 80, max: 120)
            TableColumn("Command") { job in
                Text(job.command).font(.body.monospaced()).lineLimit(2).help(job.command)
            }
            TableColumn("File") { Text($0.file).foregroundStyle(.secondary).lineLimit(1).help($0.file) }
                .width(min: 100, ideal: 160)
        }
        .overlay {
            if systemJobs.isEmpty {
                ContentUnavailableView(
                    "No system cron jobs", systemImage: "clock.arrow.circlepath",
                    description: Text("Nothing is scheduled in /etc/crontab or /etc/cron.d.")
                )
            }
        }
    }

    private var userTable: some View {
        Table(crontab.jobs, selection: $selection) {
            TableColumn("On") { job in
                Toggle("Enabled", isOn: Binding(
                    get: { job.enabled },
                    set: { enabled in
                        save { $0.update(job.id, schedule: job.schedule, command: job.command, enabled: enabled) }
                    }
                ))
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.mini)
            }
            .width(44)
            TableColumn("When") { job in
                VStack(alignment: .leading, spacing: 1) {
                    Text(CronSchedule.describe(job.schedule) ?? job.schedule)
                    if CronSchedule.describe(job.schedule) != nil {
                        Text(job.schedule).font(.caption.monospaced()).foregroundStyle(.secondary)
                    }
                }
                .opacity(job.enabled ? 1 : 0.5)
            }
            .width(min: 180, ideal: 240)
            TableColumn("Command") { job in
                Text(job.command)
                    .font(.body.monospaced())
                    .lineLimit(2)
                    .help(job.command)
                    .opacity(job.enabled ? 1 : 0.5)
            }
        }
        .contextMenu(forSelectionType: Int.self) { ids in
            if let job = crontab.jobs.first(where: { ids.contains($0.id) }) {
                Button("Edit…") { edit(job) }
                Button("Delete…", role: .destructive) { deleting = job }
            }
        } primaryAction: { ids in
            if let job = crontab.jobs.first(where: { ids.contains($0.id) }) { edit(job) }
        }
        .overlay {
            if let loadError {
                ContentUnavailableView("Could not read the crontab", systemImage: "exclamationmark.triangle", description: Text(loadError))
            } else if !loaded {
                ProgressView()
            } else if crontab.jobs.isEmpty {
                ContentUnavailableView {
                    Label("No cron jobs", systemImage: "clock.arrow.circlepath")
                } description: {
                    Text("\(owner ?? loginUser) has no scheduled jobs.")
                } actions: {
                    Button("Add Job") { editing = Draft(schedule: "0 3 * * *", command: "", enabled: true) }
                }
            }
        }
        .toolbar {
            ToolbarItemGroup {
                if !connection.server.isRoot {
                    Picker("User", selection: $owner) {
                        Text(loginUser).tag(String?.none)
                        Text("root").tag(String?.some("root"))
                    }
                    .help("Whose scheduled jobs to show")
                }
                Button {
                    editing = Draft(schedule: "0 3 * * *", command: "", enabled: true)
                } label: {
                    Label("Add Job", systemImage: "plus")
                }
                .help("Schedule a new job")
                Button {
                    if let job = crontab.jobs.first(where: { $0.id == selection }) { edit(job) }
                } label: {
                    Label("Edit", systemImage: "pencil")
                }
                .disabled(selection == nil)
                Button {
                    deleting = crontab.jobs.first { $0.id == selection }
                } label: {
                    Label("Delete", systemImage: "trash")
                }
                .disabled(selection == nil)
            }
        }
        .sheet(item: $editing) { draft in
            CronEditor(
                isNew: draft.jobID == nil, schedule: draft.schedule, command: draft.command
            ) { schedule, command in
                save { crontab in
                    if let id = draft.jobID {
                        crontab.update(id, schedule: schedule, command: command, enabled: draft.enabled)
                    } else {
                        crontab.add(schedule: schedule, command: command)
                    }
                }
            }
        }
        .confirmationDialog(
            "Delete this job?",
            isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
            presenting: deleting
        ) { job in
            Button("Delete Job", role: .destructive) { save { $0.remove(job.id) } }
        } message: { job in
            Text(job.command)
        }
        .errorAlert($actionError)
        .task(id: owner) {
            loaded = false
            await load()
        }
    }

    private func edit(_ job: CronJob) {
        editing = Draft(jobID: job.id, schedule: job.schedule, command: job.command, enabled: job.enabled)
    }

    private func load() async {
        do {
            let command = RemoteCommands.readCrontab(user: owner)
            let text = owner == nil ? try await connection.output(command) : try await connection.privilegedOutput(command)
            crontab = Crontab(text: text)
            loadError = nil
        } catch {
            loadError = describe(error)
        }
        loaded = true
    }

    /// Applies a change to a fresh copy of the crontab and installs it.
    private func save(_ change: @escaping (inout Crontab) -> Void) {
        Task {
            var updated = crontab
            change(&updated)
            do {
                // crontab reads the new table from a file; it is only readable by the login user.
                let file = try await connection.temporaryPath()
                try await connection.writeFile(file, data: Data(updated.text.utf8), permissions: 0o600)
                let install = RemoteCommands.installCrontab(file: file, user: owner)
                let result = owner == nil ? try await connection.run(install) : try await connection.runPrivileged(install)
                await connection.removeFile(file)
                if result.succeeded {
                    selection = nil
                } else {
                    actionError = result.failureMessage
                }
            } catch {
                actionError = describe(error)
            }
            await load()
        }
    }
}

private struct CronEditor: View {
    let isNew: Bool
    @State var schedule: String
    @State var command: String
    let commit: (String, String) -> Void
    @Environment(\.dismiss) private var dismiss

    private static let presets: [(label: String, schedule: String)] = [
        ("Every minute", "* * * * *"),
        ("Every 5 minutes", "*/5 * * * *"),
        ("Every hour", "0 * * * *"),
        ("Every day at 03:00", "0 3 * * *"),
        ("Every Monday at 03:00", "0 3 * * 1"),
        ("On the 1st of every month", "0 3 1 * *"),
        ("When the server starts", "@reboot"),
    ]

    private var isValid: Bool {
        CronSchedule.isValid(schedule) && !command.trimmingCharacters(in: .whitespaces).isEmpty && !command.contains("\n")
    }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section("When") {
                    Picker("Preset", selection: $schedule) {
                        ForEach(Self.presets, id: \.schedule) { Text($0.label).tag($0.schedule) }
                        if !Self.presets.contains(where: { $0.schedule == schedule }) {
                            Text("Custom").tag(schedule)
                        }
                    }
                    TextField("Schedule", text: $schedule, prompt: Text("minute hour day month weekday"))
                        .font(.body.monospaced())
                    Text(summary)
                        .font(.caption)
                        .foregroundStyle(CronSchedule.isValid(schedule) ? Color.secondary : .red)
                }
                Section("What") {
                    TextField("Command", text: $command, prompt: Text("/usr/local/bin/backup.sh"))
                        .font(.body.monospaced())
                    Text("Runs with a minimal environment. Use full paths, and redirect output if you want to keep it.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .formStyle(.grouped)
            Divider()
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(isNew ? "Add Job" : "Save") {
                    commit(schedule.trimmingCharacters(in: .whitespaces), command.trimmingCharacters(in: .whitespaces))
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(!isValid)
            }
            .padding()
        }
        .frame(width: 500)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var summary: String {
        guard CronSchedule.isValid(schedule) else {
            return "Use five fields (minute hour day month weekday), or a shortcut such as @reboot or @daily."
        }
        return CronSchedule.describe(schedule) ?? "Custom schedule"
    }
}
