import SwiftUI

struct SettingsView: View {
    var body: some View {
        TabView {
            Tab("General", systemImage: "gearshape") {
                GeneralSettings()
            }
            Tab("Notifications", systemImage: "bell.badge") {
                Pending(title: "Notifications")
            }
            Tab("Servers", systemImage: "server.rack") {
                Pending(title: "Servers")
            }
            Tab("Appearance", systemImage: "paintpalette") {
                Pending(title: "Appearance")
            }
            Tab("Advanced", systemImage: "slider.horizontal.3") {
                AdvancedSettings()
            }
        }
        .frame(width: 560)
    }
}

private struct GeneralSettings: View {
    @AppStorage(DockPolicy.key) private var showInDock = false
    @AppStorage(Prefs.menuBarCount) private var menuBarCount = true
    @State private var launchAtLogin = LoginItem.isEnabled
    @State private var loginError: String?

    var body: some View {
        Form {
            Toggle("Launch at login", isOn: $launchAtLogin)
                .onChange(of: launchAtLogin) { _, enabled in
                    do {
                        try LoginItem.set(enabled)
                        loginError = nil
                    } catch {
                        loginError = error.localizedDescription
                        launchAtLogin = LoginItem.isEnabled
                    }
                }
            if let loginError {
                Text(loginError)
                    .font(.caption)
                    .foregroundStyle(.red)
            }
            Toggle(isOn: $showInDock) {
                Text("Show in Dock")
                Text("When off, ntfyd lives in the menu bar only.")
            }
            .onChange(of: showInDock) { _, _ in
                DockPolicy.apply()
            }
            Toggle("Show unread count in menu bar", isOn: $menuBarCount)
        }
        .formStyle(.grouped)
        .fixedSize(horizontal: false, vertical: true)
    }
}

private struct Pending: View {
    let title: String

    var body: some View {
        ContentUnavailableView(title, systemImage: "hammer", description: Text("Not built yet."))
            .frame(height: 240)
    }
}

private struct AdvancedSettings: View {
    @AppStorage(Prefs.allowHttpActions) private var allowHttp = false

    var body: some View {
        Form {
            Toggle(isOn: $allowHttp) {
                Text("Run http actions")
                Text("Lets publishers send requests from this Mac when you click their buttons.")
            }
        }
        .formStyle(.grouped)
        .fixedSize(horizontal: false, vertical: true)
    }
}
