import RacksideCore
import SwiftUI

struct ServicesView: View {
    let connection: SSHConnection

    private enum Filter: String, CaseIterable, Identifiable {
        case all = "All", running = "Running", failed = "Failed"
        var id: String { rawValue }
    }

    @State private var services: [SystemService] = []
    @State private var sortOrder = [KeyPathComparator(\SystemService.name)]
    @State private var selection: String?
    @State private var filter = Filter.all
    @State private var search = ""
    @State private var loaded = false
    @State private var loadError: String?
    @State private var actionError: String?
    @State private var busyUnit: String?
    @State private var log: LogRequest?

    private var rows: [SystemService] {
        let query = search.trimmingCharacters(in: .whitespaces).lowercased()
        return services
            .filter { service in
                switch filter {
                case .all: true
                case .running: service.isRunning
                case .failed: service.isFailed
                }
            }
            .filter { query.isEmpty || $0.unit.lowercased().contains(query) || $0.description.lowercased().contains(query) }
            .sorted(using: sortOrder)
    }

    var body: some View {
        Table(rows, selection: $selection, sortOrder: $sortOrder) {
            TableColumn("Service", value: \.name) { service in
                HStack(spacing: 8) {
                    if busyUnit == service.unit {
                        ProgressView().controlSize(.small)
                    } else {
                        Circle()
                            .fill(service.isRunning ? Color.green : service.isFailed ? .red : Color(nsColor: .tertiaryLabelColor))
                            .frame(width: 8, height: 8)
                    }
                    Text(service.name).lineLimit(1)
                }
            }
            .width(min: 160, ideal: 240)
            TableColumn("State", value: \.sub) { service in
                Text(service.active == "active" ? service.sub : "\(service.active) (\(service.sub))")
                    .foregroundStyle(service.isFailed ? AnyShapeStyle(.red) : service.isRunning ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))
            }
            .width(min: 90, ideal: 120, max: 180)
            TableColumn("At boot", value: \.enablement) { Text($0.enablement.isEmpty ? "—" : $0.enablement) }
                .width(min: 70, ideal: 90, max: 130)
            TableColumn("Description", value: \.description) {
                Text($0.description).lineLimit(1).foregroundStyle(.secondary)
            }
        }
        .contextMenu(forSelectionType: String.self) { units in
            if let unit = units.first, let service = services.first(where: { $0.unit == unit }) {
                menu(for: service)
            }
        }
        .overlay {
            if let loadError, services.isEmpty {
                ContentUnavailableView("Could not list services", systemImage: "exclamationmark.triangle", description: Text(loadError))
            } else if !loaded {
                ProgressView()
            } else if rows.isEmpty {
                ContentUnavailableView(
                    "No matching services",
                    systemImage: "gearshape.2",
                    description: Text(search.isEmpty ? "No services are \(filter.rawValue.lowercased())." : "Nothing matches “\(search)”.")
                )
            }
        }
        .searchable(text: $search, prompt: "Service name")
        .toolbar {
            ToolbarItemGroup {
                Picker("Show", selection: $filter) {
                    ForEach(Filter.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)

                Menu {
                    if let service = services.first(where: { $0.unit == selection }) {
                        menu(for: service)
                    }
                } label: {
                    Label("Actions", systemImage: "ellipsis.circle")
                }
                .disabled(selection == nil)
            }
        }
        .sheet(item: $log) { request in
            LogSheet(title: request.title, allowsRefresh: request.allowsRefresh, load: request.load)
        }
        .errorAlert($actionError)
        .task {
            while !Task.isCancelled {
                await load()
                try? await Task.sleep(for: .seconds(5))
            }
        }
    }

    @ViewBuilder
    private func menu(for service: SystemService) -> some View {
        if service.isRunning {
            Button("Restart") { perform(.restart, on: service) }
            Button("Stop") { perform(.stop, on: service) }
        } else {
            Button("Start") { perform(.start, on: service) }
        }
        Divider()
        if service.enablement == "enabled" {
            Button("Don't Start at Boot") { perform(.disable, on: service) }
        } else if service.enablement == "disabled" {
            Button("Start at Boot") { perform(.enable, on: service) }
        }
        Button("Show Logs") {
            log = LogRequest(title: "\(service.name) logs") { [connection] in
                let result = try await connection.runPrivileged(RemoteCommands.serviceLog(unit: service.unit))
                guard result.succeeded else { throw SSHConnectionError.commandFailed(result.failureMessage) }
                return result.stdout
            }
        }
    }

    private func perform(_ action: RemoteCommands.ServiceAction, on service: SystemService) {
        Task {
            busyUnit = service.unit
            defer { busyUnit = nil }
            do {
                let result = try await connection.runPrivileged(RemoteCommands.service(action, unit: service.unit))
                if !result.succeeded { actionError = result.failureMessage }
            } catch {
                actionError = describe(error)
            }
            await load()
        }
    }

    private func load() async {
        do {
            services = Parsers.services(try await connection.output(RemoteCommands.services))
            loadError = nil
        } catch {
            if !Task.isCancelled { loadError = describe(error) }
        }
        loaded = true
    }
}
