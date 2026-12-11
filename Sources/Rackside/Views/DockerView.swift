import RacksideCore
import SwiftUI

struct DockerView: View {
    let connection: SSHConnection
    let server: Server

    private enum Section: String, CaseIterable, Identifiable {
        case containers = "Containers", images = "Images", volumes = "Volumes", networks = "Networks"
        var id: String { rawValue }
    }

    private enum Availability: Equatable {
        case checking
        case available
        case unavailable(String)
    }

    @State private var availability = Availability.checking
    /// Whether docker has to be run through sudo (the user is not in the docker group).
    @State private var needsRoot = false
    @State private var section = Section.containers

    @State private var containers: [DockerContainer] = []
    @State private var stats: [String: DockerStats] = [:]
    @State private var images: [DockerImage] = []
    @State private var volumes: [DockerVolume] = []
    @State private var networks: [DockerNetwork] = []

    @State private var selectedContainer: String?
    @State private var busy = Set<String>()
    @State private var actionError: String?
    @State private var log: LogRequest?
    @State private var removing: Removal?
    @State private var creating = false

    private struct Removal: Identifiable {
        let id = UUID()
        let title: String
        let message: String
        let command: String
    }

    var body: some View {
        Group {
            switch availability {
            case .checking:
                ProgressView()
            case .unavailable(let reason):
                ContentUnavailableView("Docker is not available", systemImage: "shippingbox", description: Text(reason))
            case .available:
                content
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .toolbar {
            if availability == .available {
                ToolbarItem {
                    Picker("Show", selection: $section) {
                        ForEach(Section.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }
                ToolbarItem {
                    Button {
                        creating = true
                    } label: {
                        Label("New Container", systemImage: "plus")
                    }
                    .help("Create and start a container from an image")
                }
            }
        }
        .sheet(isPresented: $creating) {
            NewContainerSheet(images: images.map(\.reference)) { spec in
                section = .containers
                log = LogRequest(title: "Starting \(spec.name.isEmpty ? spec.image : spec.name)", allowsRefresh: false) {
                    // Pulling the image can take a while; the output shows what Docker did.
                    let result = needsRoot
                        ? try await connection.runPrivileged(spec.runCommand + " 2>&1")
                        : try await connection.run(spec.runCommand + " 2>&1")
                    await load()
                    return result.succeeded
                        ? "Container started.\n\n" + result.stdout
                        : result.stdout + "\n\nDocker could not start the container (status \(result.exitCode))."
                }
            }
        }
        .sheet(item: $log) { LogSheet(title: $0.title, allowsRefresh: $0.allowsRefresh, load: $0.load) }
        .confirmationDialog(
            removing?.title ?? "",
            isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
            presenting: removing
        ) { removal in
            Button("Remove", role: .destructive) {
                Task {
                    await run(removal.command, marking: removal.command)
                }
            }
        } message: { removal in
            Text(removal.message)
        }
        .errorAlert($actionError)
        .task(id: section) {
            if availability != .available { await check() }
            guard availability == .available else { return }
            while !Task.isCancelled {
                await load()
                try? await Task.sleep(for: .seconds(4))
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        switch section {
        case .containers: containerTable
        case .images: imageTable
        case .volumes: volumeTable
        case .networks: networkTable
        }
    }

    // MARK: Tables

    /// A table row carries everything its cells show: a Table only redraws a row when the row's own value changes.
    private struct ContainerRow: Identifiable {
        let container: DockerContainer
        let stats: DockerStats?
        let busy: Bool
        var id: String { container.id }
    }

    private var containerRows: [ContainerRow] {
        containers.map { ContainerRow(container: $0, stats: stats[$0.name], busy: busy.contains($0.id)) }
    }

    private var containerTable: some View {
        Table(containerRows, selection: $selectedContainer) {
            TableColumn("Container") { row in
                HStack(spacing: 8) {
                    if row.busy {
                        ProgressView().controlSize(.small)
                    } else {
                        Circle()
                            .fill(row.container.isRunning ? Color.green : Color(nsColor: .tertiaryLabelColor))
                            .frame(width: 8, height: 8)
                    }
                    Text(row.container.name).lineLimit(1)
                }
            }
            .width(min: 140, ideal: 200)
            TableColumn("Image") { Text($0.container.image).lineLimit(1).help($0.container.image) }
                .width(min: 120, ideal: 200)
            TableColumn("Status") { Text($0.container.status).lineLimit(1) }
                .width(min: 110, ideal: 160)
            TableColumn("CPU") { Text($0.stats?.cpu ?? "—").monospacedDigit() }
                .width(min: 50, ideal: 64, max: 90)
            TableColumn("Memory") { Text($0.stats?.memoryUsage ?? "—").monospacedDigit().lineLimit(1) }
                .width(min: 100, ideal: 150)
            TableColumn("Ports") { Text($0.container.ports).lineLimit(1).foregroundStyle(.secondary).help($0.container.ports) }
        }
        .contextMenu(forSelectionType: String.self) { ids in
            if let container = containers.first(where: { ids.contains($0.id) }) {
                containerMenu(container)
            }
        }
        .overlay {
            if containers.isEmpty {
                ContentUnavailableView("No containers", systemImage: "shippingbox", description: Text("Nothing has been created on this server yet."))
            }
        }
    }

    @ViewBuilder
    private func containerMenu(_ container: DockerContainer) -> some View {
        if container.isRunning {
            Button("Open Shell in Terminal") {
                let s = server
                let keyArg: String
                if s.auth == .privateKey, !s.keyPath.isEmpty {
                    keyArg = " -i '\((s.keyPath as NSString).expandingTildeInPath)'"
                } else {
                    keyArg = ""
                }
                let cmd = "ssh -t -p \(s.port)\(keyArg) '\(s.username)@\(s.host)' 'docker exec -it \(container.id) /bin/sh'"
                let proc = Process()
                proc.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
                proc.arguments = [
                    "-e", "tell application \"Terminal\" to do script \"\(cmd)\"",
                    "-e", "tell application \"Terminal\" to activate",
                ]
                try? proc.run()
            }
            Button("Restart") { act(.restart, on: container) }
            Button("Stop") { act(.stop, on: container) }
        } else {
            Button("Start") { act(.start, on: container) }
        }
        Button("Show Logs") {
            log = LogRequest(title: "\(container.name) logs") {
                try await docker(RemoteCommands.containerLogs(id: container.id))
            }
        }
        Divider()
        Button("Remove…", role: .destructive) {
            removing = Removal(
                title: "Remove container \(container.name)?",
                message: container.isRunning
                    ? "It is still running. Stop it first, then remove it."
                    : "The container and anything written inside it are deleted. Volumes are kept.",
                command: RemoteCommands.container(.remove, id: container.id)
            )
        }
    }

    private var imageTable: some View {
        Table(images) {
            TableColumn("Image") { Text($0.reference).lineLimit(1).help($0.reference) }
                .width(min: 200, ideal: 320)
            TableColumn("ID") { Text($0.id).font(.body.monospaced()) }
                .width(min: 100, ideal: 120, max: 160)
            TableColumn("Size") { Text($0.size).monospacedDigit() }
                .width(min: 70, ideal: 90, max: 120)
            TableColumn("Created") { Text($0.created).foregroundStyle(.secondary) }
            TableColumn("") { image in
                removeButton(
                    title: "Remove image \(image.reference)?",
                    message: "Docker refuses if a container still uses this image.",
                    command: RemoteCommands.removeImage(id: image.id)
                )
            }
            .width(40)
        }
        .overlay {
            if images.isEmpty {
                ContentUnavailableView("No images", systemImage: "square.stack.3d.up", description: Text("No images have been pulled or built here."))
            }
        }
    }

    private var volumeTable: some View {
        Table(volumes) {
            TableColumn("Volume") { Text($0.name).lineLimit(1).help($0.name) }
            TableColumn("Driver") { Text($0.driver).foregroundStyle(.secondary) }
                .width(min: 80, ideal: 100, max: 160)
            TableColumn("") { volume in
                removeButton(
                    title: "Remove volume \(volume.name)?",
                    message: "All data stored in this volume is deleted. This cannot be undone.",
                    command: RemoteCommands.removeVolume(name: volume.name)
                )
            }
            .width(40)
        }
        .overlay {
            if volumes.isEmpty {
                ContentUnavailableView("No volumes", systemImage: "externaldrive", description: Text("No Docker volumes exist on this server."))
            }
        }
    }

    private var networkTable: some View {
        Table(networks) {
            TableColumn("Network") { Text($0.name).lineLimit(1) }
            TableColumn("Driver") { Text($0.driver).foregroundStyle(.secondary) }
                .width(min: 80, ideal: 100, max: 160)
            TableColumn("Scope") { Text($0.scope).foregroundStyle(.secondary) }
                .width(min: 60, ideal: 80, max: 120)
            TableColumn("") { network in
                // bridge, host and none are created by Docker and cannot be removed.
                if !["bridge", "host", "none"].contains(network.name) {
                    removeButton(
                        title: "Remove network \(network.name)?",
                        message: "Docker refuses if containers are still attached to it.",
                        command: RemoteCommands.removeNetwork(id: network.id)
                    )
                }
            }
            .width(40)
        }
    }

    private func removeButton(title: String, message: String, command: String) -> some View {
        Button {
            removing = Removal(title: title, message: message, command: command)
        } label: {
            Image(systemName: "trash")
        }
        .buttonStyle(.borderless)
        .help("Remove")
    }

    // MARK: Commands

    /// Runs a docker command, through sudo when the user cannot reach the daemon directly.
    private func docker(_ command: String) async throws -> String {
        let result = needsRoot ? try await connection.runPrivileged(command) : try await connection.run(command)
        guard result.succeeded else { throw SSHConnectionError.commandFailed(result.failureMessage) }
        return result.stdout
    }

    private func check() async {
        do {
            let probe = "docker version --format '{{.Server.Version}}'"
            var result = try await connection.run(probe)
            if !result.succeeded, result.stderr.localizedCaseInsensitiveContains("permission denied") {
                result = try await connection.runPrivileged(probe)
                needsRoot = result.succeeded
            }
            if result.succeeded {
                availability = .available
                // The new-container sheet offers the images already on the server.
                if let listing = try? await docker(RemoteCommands.dockerImages) { images = Parsers.images(listing) }
            } else if result.exitCode == 127 || result.stderr.contains("not found") {
                availability = .unavailable("Docker is not installed on this server.")
            } else {
                availability = .unavailable(result.failureMessage)
            }
        } catch {
            availability = .unavailable(describe(error))
        }
    }

    private func load() async {
        do {
            switch section {
            case .containers:
                containers = Parsers.containers(try await docker(RemoteCommands.dockerContainers))
                if containers.contains(where: \.isRunning) {
                    stats = Parsers.dockerStats(try await docker(RemoteCommands.dockerStats))
                } else {
                    stats = [:]
                }
            case .images:
                images = Parsers.images(try await docker(RemoteCommands.dockerImages))
            case .volumes:
                volumes = Parsers.volumes(try await docker(RemoteCommands.dockerVolumes))
            case .networks:
                networks = Parsers.networks(try await docker(RemoteCommands.dockerNetworks))
            }
        } catch {
            // Refreshes are retried every few seconds; a failed one keeps the last good data on screen.
        }
    }

    private func act(_ action: RemoteCommands.ContainerAction, on container: DockerContainer) {
        Task { await run(RemoteCommands.container(action, id: container.id), marking: container.id) }
    }

    private func run(_ command: String, marking id: String) async {
        busy.insert(id)
        defer { busy.remove(id) }
        do {
            _ = try await docker(command)
        } catch {
            actionError = describe(error)
        }
        await load()
    }
}

private struct NewContainerSheet: View {
    let images: [String]
    let create: (ContainerSpec) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var spec = ContainerSpec()
    @State private var ports = ""
    @State private var environment = ""
    @State private var volumes = ""

    private static func lines(_ text: String) -> [String] {
        text.split(whereSeparator: { $0 == "\n" || $0 == "," })
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    private var problem: String? {
        if !spec.name.isEmpty, spec.name.range(of: #"^[a-zA-Z0-9][a-zA-Z0-9_.-]*$"#, options: .regularExpression) == nil {
            return "A container name can use letters, digits, _ . and -."
        }
        if Self.lines(ports).contains(where: { $0.range(of: #"^([0-9.]+:)?[0-9]+:[0-9]+(/(tcp|udp))?$"#, options: .regularExpression) == nil }) {
            return "Write ports as host:container, for example 8080:80."
        }
        if Self.lines(environment).contains(where: { !$0.contains("=") }) {
            return "Write variables as NAME=value."
        }
        if Self.lines(volumes).contains(where: { !$0.contains(":") }) {
            return "Write volumes as source:/path/in/container."
        }
        return nil
    }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section("Image") {
                    TextField("Image", text: $spec.image, prompt: Text("nginx:latest"))
                    if !images.isEmpty {
                        Picker("On this server", selection: $spec.image) {
                            Text("Choose…").tag("")
                            ForEach(images, id: \.self) { Text($0).tag($0) }
                            if !spec.image.isEmpty, !images.contains(spec.image) {
                                Text(spec.image).tag(spec.image)
                            }
                        }
                    }
                    TextField("Name", text: $spec.name, prompt: Text("Optional"))
                }
                Section("Settings") {
                    TextField("Ports", text: $ports, prompt: Text("8080:80, 8443:443"))
                    TextField("Volumes", text: $volumes, prompt: Text("data:/var/lib/data"))
                    TextField("Environment", text: $environment, prompt: Text("One NAME=value per line"), axis: .vertical)
                        .lineLimit(2...5)
                    Picker("Restart", selection: $spec.restartPolicy) {
                        Text("Unless stopped").tag("unless-stopped")
                        Text("Always").tag("always")
                        Text("On failure").tag("on-failure")
                        Text("Never").tag("no")
                    }
                    TextField("Command", text: $spec.command, prompt: Text("Optional; replaces the image's default"))
                    if let problem { Text(problem).font(.caption).foregroundStyle(.red) }
                }
            }
            .formStyle(.grouped)
            Divider()
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Create and Start") {
                    spec.image = spec.image.trimmingCharacters(in: .whitespaces)
                    spec.ports = Self.lines(ports)
                    // Values may contain commas, so variables are split on lines only.
                    spec.environment = environment.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
                    spec.volumes = Self.lines(volumes)
                    dismiss()
                    create(spec)
                }
                .keyboardShortcut(.defaultAction)
                .disabled(spec.image.trimmingCharacters(in: .whitespaces).isEmpty || problem != nil)
            }
            .padding()
        }
        .frame(width: 520)
        .fixedSize(horizontal: false, vertical: true)
    }
}
