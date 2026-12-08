import RacksideCore
import SwiftUI

/// The list behind the menu bar icon: every server and how it is doing.
struct MenuBarView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if model.servers.isEmpty {
                Text("No servers yet")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 22)
            } else {
                ScrollView {
                    VStack(spacing: 2) {
                        ForEach(model.servers) { server in
                            Button { show(server) } label: { ServerRow(session: model.session(for: server)) }
                                .buttonStyle(.plain)
                        }
                    }
                    .padding(6)
                }
                .frame(maxHeight: 340)
            }

            Divider()
            HStack {
                Button("Open Rackside") { show(nil) }
                Spacer()
                SettingsLink { Text("Settings…") }
                Button("Quit") { NSApp.terminate(nil) }
            }
            .buttonStyle(.borderless)
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
        }
        .frame(width: 320)
    }

    /// Brings the main window forward, on this server when one is given.
    private func show(_ server: Server?) {
        if let server { model.selection = server.id }
        dismiss()
        NSApp.activate(ignoringOtherApps: true)
        if let window = NSApp.windows.first(where: { $0.identifier?.rawValue.hasPrefix(RacksideApp.mainWindow) == true }) {
            window.makeKeyAndOrderFront(nil)
        } else {
            openWindow(id: RacksideApp.mainWindow)
        }
    }
}

private struct ServerRow: View {
    let session: ServerSession
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 9) {
            Circle().fill(dot).frame(width: 8, height: 8)
            VStack(alignment: .leading, spacing: 1) {
                Text(session.server.displayName).fontWeight(.medium).lineLimit(1)
                Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 8)
            if session.hasAlert {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange).help(session.alertSummary)
            }
            if let cpu = session.cpuPercent {
                Text(Format.percent(cpu)).monospacedDigit().foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(hovering ? Color.primary.opacity(0.08) : .clear, in: RoundedRectangle(cornerRadius: 6))
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
    }

    private var dot: Color {
        switch session.state {
        case .connected: session.hasAlert ? .orange : .green
        case .connecting: .yellow
        case .failed: .red
        default: .secondary.opacity(0.5)
        }
    }

    private var detail: String {
        switch session.state {
        case .connected:
            if let sample = session.latest {
                return "Memory \(Format.percent(sample.memoryUsedFraction * 100)) · load \(sample.load.first.map { String(format: "%.2f", $0) } ?? "–")"
            }
            return "Connected"
        case .connecting: return "Connecting…"
        case .failed(let message): return message
        default: return "Not connected"
        }
    }
}
