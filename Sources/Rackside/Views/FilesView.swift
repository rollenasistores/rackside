import AppKit
import RacksideCore
import SwiftUI

struct FilesView: View {
    let connection: SSHConnection

    @State private var path = ""
    @State private var pathField = ""
    @State private var files: [RemoteFile] = []
    @State private var sortOrder = [KeyPathComparator(\RemoteFile.name, comparator: .localizedStandard)]
    @State private var selection = Set<String>()
    @State private var showHidden = false
    @State private var isLoading = true
    @State private var loadError: String?
    @State private var actionError: String?

    @State private var transfer: String?
    @State private var transferTask: Task<Void, Never>?

    @State private var namePrompt: NamePrompt?
    @State private var deleting: [RemoteFile] = []
    @State private var editing: EditedFile?

    private struct NamePrompt: Identifiable {
        enum Kind { case newFolder, rename(RemoteFile) }
        let id = UUID()
        let kind: Kind
        var name: String
    }

    private struct EditedFile: Identifiable {
        let id = UUID()
        let file: RemoteFile
        let text: String
    }

    /// Larger files are downloaded instead of opened in the built-in editor.
    private static let editorLimit = 512 * 1024

    private var rows: [RemoteFile] {
        let visible = showHidden ? files : files.filter { !$0.name.hasPrefix(".") }
        let sorted = visible.sorted(using: sortOrder)
        // Folders first, as in Finder's "keep folders on top".
        return sorted.filter(\.isDirectory) + sorted.filter { !$0.isDirectory }
    }

    private var selected: [RemoteFile] { files.filter { selection.contains($0.id) } }

    var body: some View {
        VStack(spacing: 0) {
            pathBar
            Divider()
            table
            if let transfer {
                Divider()
                HStack(spacing: 10) {
                    ProgressView().controlSize(.small)
                    Text(transfer).lineLimit(1).truncationMode(.middle)
                    Spacer()
                    Button("Cancel") { transferTask?.cancel() }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
            }
        }
        .toolbar { toolbar }
        .sheet(item: $namePrompt) { prompt in
            NameSheet(
                title: {
                    if case .rename(let file) = prompt.kind { return "Rename “\(file.name)”" }
                    return "New Folder"
                }(),
                name: prompt.name
            ) { name in
                Task { await apply(prompt.kind, name: name) }
            }
        }
        .sheet(item: $editing) { edited in
            TextEditorSheet(file: edited.file, text: edited.text) { text in
                try await connection.writeFile(edited.file.path, data: Data(text.utf8))
                await load(path)
            }
        }
        .confirmationDialog(
            deleting.count == 1 ? "Delete “\(deleting[0].name)”?" : "Delete \(deleting.count) items?",
            isPresented: Binding(get: { !deleting.isEmpty }, set: { if !$0 { deleting = [] } })
        ) {
            Button("Delete", role: .destructive) {
                let targets = deleting
                Task { await delete(targets) }
            }
        } message: {
            Text(deleting.contains(where: \.isDirectory)
                ? "Folders are deleted with everything inside them. Files on the server do not go to a trash; this cannot be undone."
                : "Files on the server do not go to a trash; this cannot be undone.")
        }
        .errorAlert($actionError)
        .task {
            guard path.isEmpty else { return }
            let home = (try? await connection.homeDirectory()) ?? "/"
            await load(home)
        }
    }

    // MARK: Pieces

    private var pathBar: some View {
        HStack(spacing: 8) {
            Button {
                Task { await load(RemotePath.parent(path)) }
            } label: {
                Image(systemName: "chevron.up")
            }
            .disabled(path == "/" || path.isEmpty)
            .help("Go to the enclosing folder")

            TextField("Path", text: $pathField)
                .textFieldStyle(.roundedBorder)
                .font(.body.monospaced())
                .onSubmit { Task { await load(pathField) } }

            if isLoading { ProgressView().controlSize(.small) }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    private var table: some View {
        Table(rows, selection: $selection, sortOrder: $sortOrder) {
            TableColumn("Name", value: \.name, comparator: .localizedStandard) { file in
                HStack(spacing: 6) {
                    Image(systemName: file.isDirectory ? "folder.fill" : file.isSymlink ? "arrow.up.right.square" : "doc")
                        .foregroundStyle(file.isDirectory ? Color.accentColor : .secondary)
                        .frame(width: 18)
                    Text(file.name).lineLimit(1)
                }
            }
            .width(min: 200, ideal: 340)
            TableColumn("Size", value: \.size) { file in
                Text(file.isDirectory ? "—" : Format.bytes(file.size))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            .width(min: 70, ideal: 90, max: 120)
            TableColumn("Modified") { file in
                Text(file.modified.map { $0.formatted(date: .abbreviated, time: .shortened) } ?? "—")
                    .foregroundStyle(.secondary)
            }
            .width(min: 130, ideal: 170, max: 220)
            TableColumn("Permissions", value: \.permissions) { file in
                Text(file.permissionString).font(.body.monospaced()).foregroundStyle(.secondary)
            }
            .width(min: 90, ideal: 100, max: 130)
        }
        .contextMenu(forSelectionType: String.self) { ids in
            let targets = files.filter { ids.contains($0.id) }
            if targets.isEmpty {
                Button("New Folder…") { namePrompt = NamePrompt(kind: .newFolder, name: "") }
                Button("Upload…", action: chooseUploads)
            } else {
                if targets.count == 1, let file = targets.first {
                    Button(file.isDirectory ? "Open" : "Edit") { open(file) }
                    Button("Rename…") { namePrompt = NamePrompt(kind: .rename(file), name: file.name) }
                }
                Button("Download…") { chooseDownloadFolder(for: targets) }
                Button("Copy Path") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(targets.map(\.path).joined(separator: "\n"), forType: .string)
                }
                Divider()
                Button("Delete…", role: .destructive) { deleting = targets }
            }
        } primaryAction: { ids in
            if let file = files.first(where: { ids.contains($0.id) }) { open(file) }
        }
        .dropDestination(for: URL.self) { urls, _ in
            upload(urls.filter(\.isFileURL))
            return true
        }
        .overlay {
            if let loadError {
                ContentUnavailableView("Could not open this folder", systemImage: "folder.badge.questionmark", description: Text(loadError))
            } else if !isLoading, rows.isEmpty {
                ContentUnavailableView(
                    "Empty folder",
                    systemImage: "folder",
                    description: Text(files.isEmpty ? "Drop files here to upload them." : "Only hidden files are here.")
                )
            }
        }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItemGroup {
            Button {
                namePrompt = NamePrompt(kind: .newFolder, name: "")
            } label: {
                Label("New Folder", systemImage: "folder.badge.plus")
            }
            .help("Create a folder here")

            Button(action: chooseUploads) {
                Label("Upload", systemImage: "square.and.arrow.up")
            }
            .help("Upload files or folders to this folder")

            Button {
                chooseDownloadFolder(for: selected)
            } label: {
                Label("Download", systemImage: "square.and.arrow.down")
            }
            .disabled(selection.isEmpty)
            .help("Download the selected items")

            Button {
                deleting = selected
            } label: {
                Label("Delete", systemImage: "trash")
            }
            .disabled(selection.isEmpty)
            .help("Delete the selected items")

            Toggle(isOn: $showHidden) {
                Label("Hidden Files", systemImage: showHidden ? "eye" : "eye.slash")
            }
            .help(showHidden ? "Hide files that start with a dot" : "Show files that start with a dot")

            Button {
                Task { await load(path) }
            } label: {
                Label("Refresh", systemImage: "arrow.clockwise")
            }
            .help("Reload this folder")
        }
    }

    // MARK: Actions

    private func load(_ target: String) async {
        let target = target.trimmingCharacters(in: .whitespaces)
        guard !target.isEmpty else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            let listing = try await connection.listDirectory(target)
            files = listing
            path = target.count > 1 && target.hasSuffix("/") ? String(target.dropLast()) : target
            pathField = path
            selection = selection.intersection(listing.map(\.id))
            loadError = nil
        } catch {
            if path.isEmpty {
                loadError = describe(error)
            } else {
                // Stay where we were; a mistyped path should not blank the listing.
                pathField = path
                actionError = "Could not open \(target): \(describe(error))"
            }
        }
    }

    private func open(_ file: RemoteFile) {
        Task {
            if file.isDirectory {
                await load(file.path)
                return
            }
            // A symlink may point at a folder; try listing it before treating it as a file.
            if file.isSymlink, (try? await connection.listDirectory(file.path)) != nil {
                await load(file.path)
                return
            }
            guard file.size <= Self.editorLimit else {
                actionError = "\(file.name) is \(Format.bytes(file.size)), too large for the built-in editor. Download it instead."
                return
            }
            do {
                let data = try await connection.readFile(file.path, limit: Self.editorLimit)
                guard let text = String(data: data, encoding: .utf8) else {
                    actionError = "\(file.name) is not a text file. Download it to open it on your Mac."
                    return
                }
                editing = EditedFile(file: file, text: text)
            } catch {
                actionError = describe(error)
            }
        }
    }

    private func apply(_ kind: NamePrompt.Kind, name: String) async {
        let name = name.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty, !name.contains("/") else {
            actionError = "A name cannot be empty or contain a slash."
            return
        }
        do {
            switch kind {
            case .newFolder:
                try await connection.createDirectory(RemotePath.join(path, name))
            case .rename(let file):
                try await connection.rename(file.path, to: RemotePath.join(path, name))
            }
        } catch {
            actionError = describe(error)
        }
        await load(path)
    }

    private func delete(_ targets: [RemoteFile]) async {
        for file in targets {
            do {
                try await connection.delete(file)
            } catch {
                actionError = "\(file.name): \(describe(error))"
                break
            }
        }
        selection = []
        await load(path)
    }

    private func chooseUploads() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        panel.prompt = "Upload"
        panel.message = "Upload to \(path)"
        if panel.runModal() == .OK { upload(panel.urls) }
    }

    private func upload(_ urls: [URL]) {
        guard !urls.isEmpty, transfer == nil else { return }
        let destination = path
        runTransfer("Uploading…") { progress in
            for url in urls {
                try await connection.upload(url, into: destination) { name in progress("Uploading \(name)") }
            }
        }
    }

    private func chooseDownloadFolder(for targets: [RemoteFile]) {
        guard !targets.isEmpty, transfer == nil else { return }
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.prompt = "Download Here"
        panel.directoryURL = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
        guard panel.runModal() == .OK, let folder = panel.url else { return }
        runTransfer("Downloading…") { progress in
            for file in targets {
                try await connection.download(file, into: folder) { name in progress("Downloading \(name)") }
            }
        }
    }

    private func runTransfer(
        _ label: String,
        _ work: @escaping (@escaping @Sendable (String) -> Void) async throws -> Void
    ) {
        transfer = label
        transferTask = Task {
            do {
                try await work { status in
                    Task { @MainActor in if transfer != nil { transfer = status } }
                }
            } catch is CancellationError {
                // The person cancelled; nothing to report.
            } catch {
                if !Task.isCancelled { actionError = describe(error) }
            }
            transfer = nil
            transferTask = nil
            await load(path)
        }
    }
}

private struct NameSheet: View {
    let title: String
    @State var name: String
    let commit: (String) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.headline)
            TextField("Name", text: $name)
                .textFieldStyle(.roundedBorder)
                .onSubmit(submit)
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("OK", action: submit)
                    .keyboardShortcut(.defaultAction)
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding()
        .frame(width: 360)
    }

    private func submit() {
        commit(name)
        dismiss()
    }
}

private struct TextEditorSheet: View {
    let file: RemoteFile
    @State var text: String
    let save: (String) async throws -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var isSaving = false
    @State private var error: String?
    @State private var original = ""

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading) {
                    Text(file.name).font(.headline)
                    Text(file.path).font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                }
                Spacer()
                if isSaving { ProgressView().controlSize(.small) }
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Save") {
                    Task {
                        isSaving = true
                        defer { isSaving = false }
                        do {
                            try await save(text)
                            dismiss()
                        } catch {
                            self.error = describe(error)
                        }
                    }
                }
                .keyboardShortcut("s")
                .disabled(isSaving || text == original)
            }
            .padding()
            Divider()
            TextEditor(text: $text)
                .font(.system(.body, design: .monospaced))
                .autocorrectionDisabled()
        }
        .frame(minWidth: 780, minHeight: 540)
        .onAppear { original = text }
        .errorAlert($error)
    }
}
