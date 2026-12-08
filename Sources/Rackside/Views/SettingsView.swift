import RacksideCore
import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @AppStorage(AlertCenter.menuBarKey) private var showInMenuBar = true

    var body: some View {
        @Bindable var alerts = model.alerts
        Form {
            Section {
                Toggle("Notify me about problems", isOn: $alerts.settings.enabled)
                if alerts.permitted == false {
                    Label("Notifications for Rackside are switched off in System Settings › Notifications.", systemImage: "bell.slash")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } footer: {
                Text("Rackside watches the servers you are connected to for as long as it is running.")
            }

            Section("Tell me when") {
                limit("CPU is over", value: $alerts.settings.cpuPercent)
                limit("Memory is over", value: $alerts.settings.memoryPercent)
                Picker("CPU or memory stays there for", selection: $alerts.settings.sustainSeconds) {
                    Text("Any moment").tag(0.0)
                    Text("30 seconds").tag(30.0)
                    Text("1 minute").tag(60.0)
                    Text("5 minutes").tag(300.0)
                }
                limit("A disk is fuller than", value: $alerts.settings.diskPercent)
                Toggle("A connection is lost", isOn: $alerts.settings.connection)
            }
            .disabled(!alerts.settings.enabled)

            Section {
                Toggle("Show Rackside in the menu bar", isOn: $showInMenuBar)
            } footer: {
                Text("With this on, closing the window leaves Rackside running in the menu bar, so alerts keep arriving. Quit it from there or with ⌘Q.")
            }
        }
        .formStyle(.grouped)
        .frame(width: 460)
        .fixedSize(horizontal: false, vertical: true)
        .onAppear { model.alerts.refreshPermission() }
    }

    private func limit(_ title: String, value: Binding<Double>) -> some View {
        Stepper(value: value, in: 50...99, step: 5) {
            LabeledContent(title, value: "\(Int(value.wrappedValue))%")
        }
    }
}
