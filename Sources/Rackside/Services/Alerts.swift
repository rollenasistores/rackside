import Foundation
import Observation
import RacksideCore
import UserNotifications

/// Keeps the alert settings and turns alert events into macOS notifications.
@MainActor
@Observable
final class AlertCenter {
    static let menuBarKey = "showInMenuBar"
    private static let settingsKey = "alertSettings"

    var settings: AlertSettings {
        didSet {
            guard settings != oldValue else { return }
            if let data = try? JSONEncoder().encode(settings) { UserDefaults.standard.set(data, forKey: Self.settingsKey) }
            if settings.enabled { askPermission() }
        }
    }

    /// Whether macOS lets Rackside show notifications. Nil until that is known.
    private(set) var permitted: Bool?

    init() {
        settings = UserDefaults.standard.data(forKey: Self.settingsKey)
            .flatMap { try? JSONDecoder().decode(AlertSettings.self, from: $0) } ?? AlertSettings()
    }

    /// Notifications need the app bundle; a bare binary from `swift run` has none.
    private var center: UNUserNotificationCenter? {
        Bundle.main.bundleIdentifier == nil ? nil : .current()
    }

    func askPermission() {
        guard let center else { return }
        Task {
            let granted = (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
            permitted = granted
        }
    }

    func refreshPermission() {
        guard let center else { return }
        Task {
            let status = await center.notificationSettings().authorizationStatus
            permitted = status == .notDetermined ? nil : status == .authorized || status == .provisional
        }
    }

    func post(_ event: AlertEvent, for server: Server) {
        guard let center else { return }
        let content = UNMutableNotificationContent()
        content.title = event.title
        content.body = event.body
        content.sound = event.recovered ? nil : .default
        content.userInfo = ["server": server.id.uuidString]
        // One notification per problem: its recovery replaces it instead of piling up.
        let request = UNNotificationRequest(identifier: "\(server.id)-\(event.kind)", content: content, trigger: nil)
        Task {
            if permitted == nil { permitted = (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false }
            try? await center.add(request)
        }
    }
}
