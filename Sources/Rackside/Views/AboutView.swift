import AppKit
import SwiftUI

/// What Rackside says about itself: its name, version, who makes it and where it lives.
enum AppInfo {
    static let name = "Rackside"
    static let tagline = "Your Linux servers. One Mac window."
    /// Shown as the maker. This is the GitHub account the project is published under.
    static let author = "rollenasistores"
    static let authorURL = URL(string: "https://github.com/rollenasistores")!
    static let website = URL(string: "https://rackside.cloud")!
    static let source = URL(string: "https://github.com/rollenasistores/rackside")!
    static let issues = URL(string: "https://github.com/rollenasistores/rackside/issues/new")!
    static let license = URL(string: "https://github.com/rollenasistores/rackside/blob/main/LICENSE")!

    /// The version from the app bundle. Run straight from `swift run` there is no bundle, so it says so.
    static var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "development build"
    }

    static var releaseNotes: URL {
        URL(string: "https://github.com/rollenasistores/rackside/releases/tag/v\(version)") ?? source
    }

    /// The text copied for a bug report.
    static var details: String {
        let system = ProcessInfo.processInfo.operatingSystemVersion
        #if arch(arm64)
        let chip = "Apple silicon"
        #else
        let chip = "Intel"
        #endif
        return "\(name) \(version) · macOS \(system.majorVersion).\(system.minorVersion).\(system.patchVersion) · \(chip)"
    }
}

struct AboutView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL
    @State private var copied = false

    var body: some View {
        VStack(spacing: 0) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 96, height: 96)
                .shadow(color: .black.opacity(0.25), radius: 10, y: 5)

            Text(AppInfo.name)
                .font(.system(size: 26, weight: .semibold))
                .padding(.top, 12)
            Text(AppInfo.tagline)
                .foregroundStyle(.secondary)
                .padding(.top, 2)

            Button {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(AppInfo.details, forType: .string)
                copied = true
                Task {
                    try? await Task.sleep(for: .seconds(1.6))
                    copied = false
                }
            } label: {
                Label(copied ? "Copied" : "Version \(AppInfo.version)", systemImage: copied ? "checkmark" : "doc.on.doc")
                    .font(.callout.monospacedDigit())
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(.quaternary.opacity(0.6), in: Capsule())
            }
            .buttonStyle(.plain)
            .help("Copy the version and your macOS version, for a bug report")
            .padding(.top, 12)

            Panel(padding: 0) {
                VStack(spacing: 0) {
                    row("Made by") { link("@\(AppInfo.author)", AppInfo.authorURL) }
                    Divider()
                    row("Website") { link("rackside.cloud", AppInfo.website) }
                    Divider()
                    row("Source") { link("GitHub", AppInfo.source) }
                    Divider()
                    row("License") { link("MIT, free and open source", AppInfo.license) }
                }
            }
            .padding(.top, 20)

            HStack {
                Button("Check for Updates…") { model.updates.check() }
                    .disabled(!model.updates.available)
                Button("What's New") { openURL(AppInfo.releaseNotes) }
                Button("Report a Problem") { openURL(AppInfo.issues) }
            }
            .padding(.top, 16)

            Text("Nothing is installed on your servers. Rackside connects over SSH and keeps passwords in the Keychain.")
                .font(.caption)
                .foregroundStyle(.tertiary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 16)
        }
        .padding(28)
        .frame(width: 420)
    }

    private func row(_ title: String, @ViewBuilder value: () -> some View) -> some View {
        HStack {
            Text(title).foregroundStyle(.secondary)
            Spacer()
            value()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
    }

    private func link(_ title: String, _ url: URL) -> some View {
        Link(destination: url) {
            HStack(spacing: 4) {
                Text(title)
                Image(systemName: "arrow.up.right").imageScale(.small)
            }
        }
        .foregroundStyle(Color.brand)
    }
}

/// The About window. It is an ordinary AppKit window, so opening it never changes which window
/// the app shows at launch or when its Dock icon is clicked.
@MainActor
enum AboutWindow {
    private static var window: NSWindow?

    static func show(_ model: AppModel) {
        if window == nil {
            let created = NSWindow(contentViewController: NSHostingController(rootView: AboutView().environment(model)))
            created.title = "About Rackside"
            created.styleMask = [.titled, .closable, .fullSizeContentView]
            created.titlebarAppearsTransparent = true
            created.titleVisibility = .hidden
            created.isMovableByWindowBackground = true
            created.isReleasedWhenClosed = false
            created.center()
            window = created
        }
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }
}
