import AppKit
import Observation
import SwiftTerm
import SwiftUI

/// One terminal tab: a SwiftTerm view wired to a remote shell.
@MainActor
@Observable
final class TerminalTab: Identifiable, TerminalViewDelegate {
    let id = UUID()
    var title: String
    private(set) var ended = false

    @ObservationIgnored let view: SwiftTerm.TerminalView
    @ObservationIgnored private let input: AsyncStream<TerminalInput>.Continuation
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var observers: [NSObjectProtocol] = []

    init(number: Int, connection: SSHConnection) {
        title = "Shell \(number)"
        view = SwiftTerm.TerminalView(frame: NSRect(x: 0, y: 0, width: 800, height: 500))
        view.font = NSFont.monospacedSystemFont(ofSize: 13, weight: .regular)
        let (stream, continuation) = AsyncStream<TerminalInput>.makeStream()
        input = continuation
        view.terminalDelegate = self

        // The terminal pauses drawing while its window cannot be seen. Ask for a frame when it can be
        // again, so output that arrived in the meantime is on screen straight away.
        for name in [NSWindow.didChangeOcclusionStateNotification, NSWindow.didBecomeKeyNotification] {
            observers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.view.requestRedraw() }
            })
        }

        let size = view.terminalDimensions
        let cols = size.cols
        let rows = size.rows
        task = Task { [weak self] in
            var message = "Session ended."
            do {
                try await connection.runShell(cols: cols, rows: rows, input: stream) { bytes in
                    Task { @MainActor in
                        self?.receivedOutput = true
                        self?.view.feed(byteArray: bytes[...])
                    }
                }
            } catch is CancellationError {
                return
            } catch {
                // The shell exiting closes the channel under us; only real failures are worth showing.
                if !Task.isCancelled, !(self?.receivedOutput ?? false) { message = describe(error) }
            }
            guard !Task.isCancelled else { return }
            self?.finish(message)
        }
    }

    @ObservationIgnored private var receivedOutput = false

    private func finish(_ message: String) {
        ended = true
        view.feed(text: "\r\n\u{1B}[2m[\(message)]\u{1B}[0m\r\n")
    }

    func close() {
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
        task?.cancel()
        input.finish()
    }

    // MARK: TerminalViewDelegate

    nonisolated func send(source: SwiftTerm.TerminalView, data: ArraySlice<UInt8>) {
        let bytes = Array(data)
        MainActor.assumeIsolated { _ = input.yield(.data(bytes)) }
    }

    nonisolated func sizeChanged(source: SwiftTerm.TerminalView, newCols: Int, newRows: Int) {
        MainActor.assumeIsolated { _ = input.yield(.resize(cols: newCols, rows: newRows)) }
    }

    nonisolated func setTerminalTitle(source: SwiftTerm.TerminalView, title: String) {
        MainActor.assumeIsolated { if !title.isEmpty { self.title = title } }
    }

    nonisolated func hostCurrentDirectoryUpdate(source: SwiftTerm.TerminalView, directory: String?) {}
    nonisolated func scrolled(source: SwiftTerm.TerminalView, position: Double) {}
    nonisolated func rangeChanged(source: SwiftTerm.TerminalView, startY: Int, endY: Int) {}

    nonisolated func clipboardCopy(source: SwiftTerm.TerminalView, content: Data) {
        guard let text = String(data: content, encoding: .utf8) else { return }
        MainActor.assumeIsolated {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(text, forType: .string)
        }
    }
}

@MainActor
@Observable
final class TerminalStore {
    private(set) var tabs: [TerminalTab] = []
    var selected: UUID?
    private var counter = 0

    func open(on connection: SSHConnection) {
        counter += 1
        let tab = TerminalTab(number: counter, connection: connection)
        tabs.append(tab)
        selected = tab.id
    }

    func close(_ tab: TerminalTab) {
        tab.close()
        guard let index = tabs.firstIndex(where: { $0.id == tab.id }) else { return }
        tabs.remove(at: index)
        if selected == tab.id {
            selected = tabs.isEmpty ? nil : tabs[min(index, tabs.count - 1)].id
        }
    }

    func closeAll() {
        tabs.forEach { $0.close() }
        tabs = []
        selected = nil
        counter = 0
    }
}

private struct TerminalHost: NSViewRepresentable {
    let tab: TerminalTab

    func makeNSView(context: Context) -> NSView {
        let container = NSView()
        attach(to: container)
        return container
    }

    func updateNSView(_ container: NSView, context: Context) {
        if tab.view.superview !== container { attach(to: container) }
    }

    private func attach(to container: NSView) {
        container.subviews.forEach { $0.removeFromSuperview() }
        let view = tab.view
        view.removeFromSuperview()
        view.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(view)
        NSLayoutConstraint.activate([
            view.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            view.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            view.topAnchor.constraint(equalTo: container.topAnchor),
            view.bottomAnchor.constraint(equalTo: container.bottomAnchor),
        ])
        DispatchQueue.main.async { view.window?.makeFirstResponder(view) }
    }
}

struct TerminalPane: View {
    let session: ServerSession

    var body: some View {
        let store = session.terminals
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 4) {
                        ForEach(store.tabs) { tab in
                            TabChip(tab: tab, isSelected: tab.id == store.selected) {
                                store.selected = tab.id
                            } close: {
                                store.close(tab)
                            }
                        }
                    }
                }
                Button {
                    if let connection = session.connection { store.open(on: connection) }
                } label: {
                    Image(systemName: "plus")
                }
                .buttonStyle(.borderless)
                .help("New terminal tab")
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)

            Divider()

            if let tab = store.tabs.first(where: { $0.id == store.selected }) {
                TerminalHost(tab: tab)
                    .id(tab.id)
                    .padding(6)
                    .background(SwiftUI.Color(nsColor: .textBackgroundColor))
            } else {
                ContentUnavailableView {
                    Label("No terminal open", systemImage: "terminal")
                } actions: {
                    Button("New Terminal") {
                        if let connection = session.connection { store.open(on: connection) }
                    }
                }
            }
        }
        .onAppear {
            if store.tabs.isEmpty, let connection = session.connection { store.open(on: connection) }
        }
    }
}

private struct TabChip: View {
    let tab: TerminalTab
    let isSelected: Bool
    let select: () -> Void
    let close: () -> Void

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "terminal")
                .foregroundStyle(tab.ended ? .tertiary : .secondary)
            Text(tab.title)
                .lineLimit(1)
                .frame(maxWidth: 180)
                .fixedSize()
            Button(action: close) {
                Image(systemName: "xmark")
                    .font(.caption2.weight(.bold))
            }
            .buttonStyle(.borderless)
            .help("Close tab")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(
            isSelected ? AnyShapeStyle(.quaternary) : AnyShapeStyle(.clear),
            in: RoundedRectangle(cornerRadius: 6)
        )
        .contentShape(RoundedRectangle(cornerRadius: 6))
        .onTapGesture(perform: select)
    }
}
