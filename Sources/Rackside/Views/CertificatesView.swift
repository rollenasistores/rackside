import RacksideCore
import SwiftUI

/// The TLS certificates on the server and how long each has left.
struct CertificatesView: View {
    let connection: SSHConnection

    @State private var listing = CertificateListing()
    @State private var selection: String?
    @State private var loaded = false
    @State private var loadError: String?
    @State private var log: LogRequest?

    private var selected: ServerCertificate? { listing.certificates.first { $0.id == selection } }

    var body: some View {
        Table(listing.certificates, selection: $selection) {
            TableColumn("Name") { certificate in
                HStack(spacing: 8) {
                    Circle().fill(color(for: certificate)).frame(width: 8, height: 8)
                    Text(certificate.title).lineLimit(1)
                }
            }
            .width(min: 150, ideal: 220)
            TableColumn("Expires") { certificate in
                VStack(alignment: .leading, spacing: 1) {
                    Text(certificate.remaining(from: Date())).foregroundStyle(color(for: certificate, text: true))
                    if let expires = certificate.expires {
                        Text(expires.formatted(date: .abbreviated, time: .omitted)).font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            .width(min: 120, ideal: 150, max: 190)
            TableColumn("Issued by") { certificate in
                Text(certificate.isSelfSigned ? "Self-signed" : certificate.issuer).foregroundStyle(.secondary).lineLimit(1)
            }
            .width(min: 100, ideal: 140, max: 200)
            TableColumn("Valid for") { certificate in
                let names = certificate.names.isEmpty ? [certificate.commonName] : certificate.names
                Text(names.joined(separator: ", ")).lineLimit(1).help(names.joined(separator: "\n"))
            }
            .width(min: 140, ideal: 240)
            TableColumn("File") { certificate in
                Text(certificate.paths.first ?? "")
                    .font(.callout.monospaced())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .help(certificate.paths.joined(separator: "\n"))
            }
        }
        .contextMenu(forSelectionType: String.self) { ids in
            if let certificate = listing.certificates.first(where: { ids.contains($0.id) }) {
                if let name = certificate.certbotName, listing.hasCertbot {
                    Button("Renew with Certbot") { renew(name) }
                }
                Button("Copy File Path") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(certificate.paths.first ?? "", forType: .string)
                }
            }
        }
        .overlay {
            if let loadError, listing.certificates.isEmpty {
                ContentUnavailableView("Could not read certificates", systemImage: "exclamationmark.triangle", description: Text(loadError))
            } else if !loaded {
                ProgressView()
            } else if listing.opensslMissing {
                ContentUnavailableView(
                    "openssl is not installed",
                    systemImage: "lock.slash",
                    description: Text("Rackside reads certificates with the openssl command. Install the openssl package in Packages.")
                )
            } else if listing.certificates.isEmpty {
                ContentUnavailableView(
                    "No certificates found",
                    systemImage: "lock",
                    description: Text("Rackside looks in /etc/letsencrypt/live and at the certificates that nginx and Apache are configured with.")
                )
            }
        }
        .toolbar {
            ToolbarItemGroup {
                Button {
                    if let name = selected?.certbotName { renew(name) }
                } label: {
                    Label("Renew", systemImage: "arrow.triangle.2.circlepath")
                }
                .disabled(!(listing.hasCertbot && selected?.certbotName != nil))
                .help(listing.hasCertbot
                    ? "Ask certbot to renew the selected Let's Encrypt certificate"
                    : "certbot is not installed on this server")
                Button { Task { await load() } } label: { Label("Refresh", systemImage: "arrow.clockwise") }
                    .help("Read the certificates again")
            }
        }
        .sheet(item: $log, onDismiss: { Task { await load() } }) { request in
            LogSheet(title: request.title, allowsRefresh: request.allowsRefresh, load: request.load)
        }
        .task {
            while !Task.isCancelled {
                await load()
                try? await Task.sleep(for: .seconds(60))
            }
        }
    }

    /// Red when expired or within a week, orange within 30 days, as certbot renews at 30.
    private func color(for certificate: ServerCertificate, text: Bool = false) -> Color {
        guard let days = certificate.daysLeft(from: Date()) else { return .secondary }
        if days < 7 { return .red }
        if days < 30 { return .orange }
        return text ? .primary : .green
    }

    private func renew(_ name: String) {
        log = LogRequest(title: "Renewing \(name)", allowsRefresh: false) { [connection] in
            let result = try await connection.runPrivileged(RemoteCommands.certificateRenew(name: name))
            return result.stdout.isEmpty ? result.failureMessage : result.stdout
        }
    }

    private func load() async {
        do {
            // Certificate folders are usually readable by root only.
            let result = try await connection.runPrivileged(RemoteCommands.certificates)
            guard result.succeeded else { throw SSHConnectionError.commandFailed(result.failureMessage) }
            listing = Parsers.certificates(result.stdout)
            loadError = nil
        } catch {
            if !Task.isCancelled { loadError = describe(error) }
        }
        loaded = true
    }
}
