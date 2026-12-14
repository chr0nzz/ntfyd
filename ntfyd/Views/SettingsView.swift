import SwiftUI

struct SettingsView: View {
    var body: some View {
        TabView {
            Tab("General", systemImage: "gearshape") {
                GeneralSettings()
            }
            Tab("Notifications", systemImage: "bell.badge") {
                NotificationSettings()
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

private struct NotificationSettings: View {
    @Environment(AppModel.self) private var app
    @AppStorage(Prefs.banners) private var banners = true

    var body: some View {
        Form {
            LabeledContent("System permission") {
                HStack {
                    Text(statusText).foregroundStyle(.secondary)
                    if app.notifier.status == .notDetermined {
                        Button("Allow") { Task { await app.notifier.requestAuthorization() } }
                    } else {
                        Button("Open System Settings") {
                            if let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension?id=dev.xyzlab.ntfyd") {
                                NSWorkspace.shared.open(url)
                            }
                        }
                    }
                }
            }
            Toggle(isOn: $banners) {
                Text("Show notifications")
                Text("Messages still arrive in the inbox when this is off.")
            }
            Text("Priority 5 messages are time sensitive and can break through Focus. Priority 1 and 2 arrive quietly in Notification Center. Set a minimum priority or mute a topic from its menu in the sidebar.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .formStyle(.grouped)
        .fixedSize(horizontal: false, vertical: true)
        .task { await app.notifier.refreshStatus() }
    }

    private var statusText: String {
        switch app.notifier.status {
        case .authorized, .provisional, .ephemeral: "Allowed"
        case .denied: "Off"
        default: "Not asked yet"
        }
    }
}
