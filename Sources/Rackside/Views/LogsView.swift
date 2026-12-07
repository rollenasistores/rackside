import RacksideCore
import SwiftUI

struct LogsView: View {
    let connection: SSHConnection

    /// Where the lines come from: the systemd journal, or a file under /var/log.
    private enum Source: Hashable {
        case journal
        case file(String)
    }

    @State private var source = Source.journal
    @State private var files: [String] = []
    @State private var priority = LogPriority.all
    @State private var entries: [LogEntry] = []
    @State private var search = ""
    @State private var live = true
    @State private var loaded = false
    @State private var loadError: String?

    private static let lineCount = 500
    private static let timeFormat: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "MMM d HH:mm:ss"
        return formatter
    }()

    private var rows: [LogEntry] {
        let query = search.trimmingCharacters(in: .whitespaces).lowercased()
        guard !query.isEmpty else { return entries }
        return entries.filter { $0.message.lowercased().contains(query) || $0.source.lowercased().contains(query) }
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(rows) { entry in
                        row(entry).id(entry.id)
                    }
                }
                .padding(.vertical, 6)
            }
            .background(Color(nsColor: .textBackgroundColor))
            .onChange(of: entries.last?.id) {
                if let last = rows.last?.id { proxy.scrollTo(last, anchor: .bottom) }
            }
        }
        .overlay {
            if let loadError, entries.isEmpty {
                ContentUnavailableView("Could not read logs", systemImage: "exclamationmark.triangle", description: Text(loadError))
            } else if !loaded {
                ProgressView()
            } else if rows.isEmpty {
                ContentUnavailableView(
                    "No log lines",
                    systemImage: "text.alignleft",
                    description: Text(search.isEmpty ? "Nothing has been logged at this level." : "Nothing matches “\(search)”.")
                )
            }
        }
        .searchable(text: $search, prompt: "Filter the loaded lines")
        .toolbar {
            ToolbarItemGroup {
                Picker("Source", selection: $source) {
                    Text("System journal").tag(Source.journal)
                    if !files.isEmpty {
                        Divider()
                        ForEach(files, id: \.self) { file in
                            Text(file.replacingOccurrences(of: "/var/log/", with: "")).tag(Source.file(file))
                        }
                    }
                }
                .frame(maxWidth: 220)
                .help("Which log to read")

                if source == .journal {
                    Picker("Level", selection: $priority) {
                        ForEach(LogPriority.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .help("Only show entries at this level or worse")
                }

                Toggle(isOn: $live) {
                    Label("Live", systemImage: live ? "pause.circle" : "play.circle")
                }
                .help(live ? "Stop following new lines" : "Follow new lines as they arrive")
            }
        }
        .task(id: Selection(source: source, priority: priority, live: live)) {
            if files.isEmpty {
                let listing = try? await connection.runElevatedIfPossible(RemoteCommands.logFiles)
                files = (listing?.stdout ?? "").split(separator: "\n").map(String.init)
            }
            repeat {
                await load()
                try? await Task.sleep(for: .seconds(3))
            } while live && !Task.isCancelled
        }
    }

    private struct Selection: Hashable {
        let source: Source
        let priority: LogPriority
        let live: Bool
    }

    private func row(_ entry: LogEntry) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            if let date = entry.date {
                Text(Self.timeFormat.string(from: date))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .frame(width: 125, alignment: .leading)
            }
            if !entry.source.isEmpty {
                Text(entry.source)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .frame(width: 130, alignment: .leading)
            }
            Text(entry.message)
                .foregroundStyle(entry.priority <= 3 ? Color.red : entry.priority == 4 ? .orange : .primary)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(.system(.callout, design: .monospaced))
        .padding(.horizontal, 12)
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(entry.level): \(entry.source) \(entry.message)")
    }

    private func load() async {
        do {
            let result: CommandResult
            switch source {
            case .journal:
                result = try await connection.runElevatedIfPossible(
                    RemoteCommands.journal(lines: Self.lineCount, priority: priority, unit: nil)
                )
                guard result.succeeded else { throw SSHConnectionError.commandFailed(result.failureMessage) }
                entries = Parsers.journal(result.stdout)
            case .file(let path):
                result = try await connection.runElevatedIfPossible(RemoteCommands.tail(file: path, lines: Self.lineCount))
                guard result.succeeded else { throw SSHConnectionError.commandFailed(result.failureMessage) }
                entries = Parsers.plainLog(result.stdout)
            }
            loadError = nil
        } catch {
            if !Task.isCancelled {
                loadError = describe(error)
                entries = []
            }
        }
        loaded = true
    }
}
