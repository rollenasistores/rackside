import RacksideCore
import SwiftUI

struct PackagesView: View {
    let connection: SSHConnection

    private enum Filter: String, CaseIterable, Identifiable {
        case installed = "Installed", updates = "Updates"
        var id: String { rawValue }
    }

    /// Nil until detected; `.some(nil)` when the server has neither APT nor DNF.
    @State private var detected: PackageManager??
    @State private var packages: [Package] = []
    @State private var sortOrder = [KeyPathComparator(\Package.name)]
    @State private var selection: String?
    @State private var filter = Filter.installed
    @State private var search = ""
    @State private var loadError: String?
    @State private var operation: LogRequest?
    @State private var removing: Package?
    @State private var confirmingUpgrade = false
    @State private var installing = false

    private var manager: PackageManager? { detected ?? nil }

    private var updateCount: Int { packages.filter { $0.newVersion != nil }.count }

    private var rows: [Package] {
        let query = search.trimmingCharacters(in: .whitespaces).lowercased()
        return packages
            .filter { filter == .installed || $0.newVersion != nil }
            .filter { query.isEmpty || $0.name.lowercased().contains(query) || $0.summary.lowercased().contains(query) }
            .sorted(using: sortOrder)
    }

    var body: some View {
        Group {
            if case .some(.none) = detected {
                ContentUnavailableView(
                    "No supported package manager",
                    systemImage: "archivebox",
                    description: Text("Package management works with APT (Debian, Ubuntu) and DNF (AlmaLinux, Rocky, Fedora). This server has neither.")
                )
            } else {
                table
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .searchable(text: $search, prompt: "Package name or description")
        .toolbar {
            if let manager {
                ToolbarItemGroup {
                    Picker("Show", selection: $filter) {
                        Text("Installed").tag(Filter.installed)
                        Text(updateCount == 0 ? "Updates" : "Updates (\(updateCount))").tag(Filter.updates)
                    }
                    .pickerStyle(.segmented)

                    Button {
                        start("Checking for updates", manager.refresh)
                    } label: {
                        Label("Check for Updates", systemImage: "arrow.clockwise")
                    }
                    .help("Refresh the package lists from the repositories")

                    Button {
                        confirmingUpgrade = true
                    } label: {
                        Label("Upgrade All", systemImage: "arrow.up.circle")
                    }
                    .disabled(updateCount == 0)
                    .help("Install every available update")

                    Button {
                        installing = true
                    } label: {
                        Label("Install", systemImage: "plus")
                    }
                    .help("Find and install a package")

                    Button {
                        removing = packages.first { $0.name == selection }
                    } label: {
                        Label("Remove", systemImage: "trash")
                    }
                    .disabled(selection == nil)
                    .help("Remove the selected package")
                }
            }
        }
        .sheet(item: $operation, onDismiss: { Task { await load() } }) { request in
            LogSheet(title: request.title, allowsRefresh: false, load: request.load)
        }
        .sheet(isPresented: $installing) {
            if let manager {
                InstallSheet(connection: connection, manager: manager, installed: Set(packages.map(\.name))) { name in
                    start("Installing \(name)", manager.install(name))
                }
            }
        }
        .confirmationDialog(
            "Remove \(removing?.name ?? "")?",
            isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
            presenting: removing
        ) { package in
            Button("Remove Package", role: .destructive) {
                if let manager { start("Removing \(package.name)", manager.remove(package.name)) }
            }
        } message: { _ in
            Text("Packages that depend on it are removed too. Its configuration files are kept.")
        }
        .confirmationDialog("Install \(updateCount) updates?", isPresented: $confirmingUpgrade) {
            Button("Upgrade All") { if let manager { start("Upgrading packages", manager.upgradeAll) } }
        } message: {
            Text("Services may restart while their packages are upgraded.")
        }
        .task {
            if detected == nil {
                let name = (try? await connection.run(PackageManager.detect))?.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
                detected = .some(PackageManager(rawValue: name ?? ""))
            }
            await load()
        }
    }

    private var table: some View {
        Table(rows, selection: $selection, sortOrder: $sortOrder) {
            TableColumn("Package", value: \.name)
                .width(min: 160, ideal: 240)
            TableColumn("Version", value: \.version) { package in
                if let newVersion = package.newVersion {
                    Text("\(package.version) → \(newVersion)").foregroundStyle(.orange).lineLimit(1)
                        .help("Installed \(package.version); \(newVersion) is available")
                } else {
                    Text(package.version).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            .width(min: 140, ideal: 220)
            TableColumn("Description", value: \.summary) {
                Text($0.summary).foregroundStyle(.secondary).lineLimit(1)
            }
        }
        .contextMenu(forSelectionType: String.self) { names in
            if let package = packages.first(where: { names.contains($0.name) }) {
                if package.newVersion != nil {
                    Button("Upgrade") { if let manager { start("Upgrading \(package.name)", manager.install(package.name)) } }
                }
                Button("Remove…", role: .destructive) { removing = package }
            }
        }
        .overlay {
            if let loadError, packages.isEmpty {
                ContentUnavailableView("Could not list packages", systemImage: "exclamationmark.triangle", description: Text(loadError))
            } else if detected == nil || (packages.isEmpty && loadError == nil) {
                ProgressView()
            } else if rows.isEmpty {
                ContentUnavailableView(
                    filter == .updates && search.isEmpty ? "Everything is up to date" : "No matching packages",
                    systemImage: "archivebox",
                    description: Text(filter == .updates && search.isEmpty ? "Check for updates to refresh the package lists." : "")
                )
            }
        }
    }

    private func load() async {
        guard let manager else { return }
        do {
            packages = Parsers.packages(try await connection.output(manager.list))
            loadError = nil
        } catch {
            loadError = describe(error)
        }
    }

    /// Runs an apt command as root and shows its output when it ends.
    private func start(_ title: String, _ command: String) {
        operation = LogRequest(title: title, allowsRefresh: false) { [connection] in
            let result = try await connection.runPrivileged(command)
            let output = result.stdout + (result.stderr.isEmpty ? "" : "\n" + result.stderr)
            return result.succeeded ? output : output + "\n\nFailed with status \(result.exitCode)."
        }
    }
}

private struct InstallSheet: View {
    let connection: SSHConnection
    let manager: PackageManager
    let installed: Set<String>
    let install: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var results: [PackageSearchResult] = []
    @State private var selection: String?
    @State private var searching = false
    @State private var searched = false

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                TextField("Search packages by name", text: $query)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit(search)
                Button("Search", action: search)
                    .disabled(query.trimmingCharacters(in: .whitespaces).count < 2 || searching)
            }
            .padding()
            Divider()
            Table(results, selection: $selection) {
                TableColumn("Package") { result in
                    HStack {
                        Text(result.name)
                        if installed.contains(result.name) {
                            Text("installed").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                .width(min: 160, ideal: 220)
                TableColumn("Description") { Text($0.summary).foregroundStyle(.secondary).lineLimit(1) }
            }
            .overlay {
                if searching {
                    ProgressView()
                } else if searched, results.isEmpty {
                    ContentUnavailableView.search(text: query)
                } else if !searched {
                    Text("Type at least two letters of the package name.").foregroundStyle(.secondary)
                }
            }
            Divider()
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Install") {
                    if let selection {
                        dismiss()
                        install(selection)
                    }
                }
                .disabled(selection == nil || installed.contains(selection ?? ""))
            }
            .padding()
        }
        .frame(width: 640, height: 460)
    }

    private func search() {
        let text = query.trimmingCharacters(in: .whitespaces)
        guard text.count >= 2 else { return }
        Task {
            searching = true
            defer { searching = false }
            let output = (try? await connection.output(manager.search(text))) ?? ""
            results = Parsers.packageSearch(output, query: text)
            selection = nil
            searched = true
        }
    }
}
