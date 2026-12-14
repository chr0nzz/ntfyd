import SwiftData
import SwiftUI

struct SettingsView: View {
    @AppStorage("settingsTab") private var tab = "general"

    var body: some View {
        TabView(selection: $tab) {
            Tab("General", systemImage: "gearshape", value: "general") {
                GeneralSettings()
            }
            Tab("Notifications", systemImage: "bell.badge", value: "notifications") {
                NotificationSettings()
            }
            Tab("Servers", systemImage: "server.rack", value: "servers") {
                ServersSettings()
            }
            Tab("Appearance", systemImage: "paintpalette", value: "appearance") {
                AppearanceSettings()
            }
            Tab("Advanced", systemImage: "slider.horizontal.3", value: "advanced") {
                AdvancedSettings()
            }
        }
        .frame(width: tab == "servers" ? 760 : 560)
    }
}

private struct GeneralSettings: View {
    @Environment(AppModel.self) private var app
    @AppStorage(DockPolicy.key) private var showInDock = false
    @AppStorage(Prefs.menuBarCount) private var menuBarCount = true
    @AppStorage(Prefs.hotKey) private var hotKey = true
    @AppStorage(Prefs.keepMessages) private var keepMessages = ConnectionHub.keepDefault
    @AppStorage(Prefs.defaultHistory) private var defaultHistory = "all"
    @State private var launchAtLogin = LoginItem.isEnabled
    @State private var loginError: String?

    var body: some View {
        Form {
            Section {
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
                Toggle(isOn: $hotKey) {
                    Text("Open inbox with ⌥⌘N")
                    Text("Works from any app.")
                }
                .onChange(of: hotKey) { _, _ in app.updateHotKey() }
                #if DIRECT
                AutomaticUpdatesToggle()
                #endif
            }
            Section {
                Picker("Keep messages", selection: $keepMessages) {
                    ForEach([100, 250, 500, 1000, 5000], id: \.self) { count in
                        Text("\(count) per topic").tag(count)
                    }
                }
                Picker("History for new topics", selection: $defaultHistory) {
                    Text("All").tag("all")
                    Text("Last 12 hours").tag("12h")
                    Text("Last 3 days").tag("3d")
                    Text("None").tag("none")
                }
            } footer: {
                Text("Saved messages are always kept.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .scrollDisabled(true)
        .fixedSize(horizontal: false, vertical: true)
    }
}

private struct AppearanceSettings: View {
    @AppStorage(Prefs.theme) private var theme = Theme.system.rawValue
    @AppStorage(Prefs.previewLines) private var previewLines = 2
    @AppStorage(PopoverLayout.key) private var popoverLayout = PopoverLayout.grid.rawValue

    var body: some View {
        Form {
            Picker("Appearance", selection: $theme) {
                ForEach(Theme.allCases) { option in
                    Text(option.title).tag(option.rawValue)
                }
            }
            .pickerStyle(.segmented)
            .onChange(of: theme) { _, value in Theme.apply(value) }
            LabeledContent("Accent", value: "System, Graphite for Multicolor")
            Picker("Menu bar topics", selection: $popoverLayout) {
                ForEach(PopoverLayout.allCases) { layout in
                    Text(layout.title).tag(layout.rawValue)
                }
            }
            .pickerStyle(.segmented)
            Picker("Message preview", selection: $previewLines) {
                Text("1 line").tag(1)
                Text("2 lines").tag(2)
                Text("3 lines").tag(3)
            }
        }
        .formStyle(.grouped)
        .scrollDisabled(true)
        .fixedSize(horizontal: false, vertical: true)
    }
}

private struct AdvancedSettings: View {
    @Environment(AppModel.self) private var app
    @AppStorage(Prefs.allowHttpActions) private var allowHttp = false
    @State private var confirmClear = false

    var body: some View {
        Form {
            Section {
                Toggle(isOn: $allowHttp) {
                    Text("Run http actions")
                    Text("Lets publishers send requests from this Mac when you click their buttons.")
                }
            }
            Section {
                LabeledContent("Connections") {
                    Button("Reconnect All") { app.hub.restartAll() }
                }
                LabeledContent("Messages") {
                    Button("Clear All Messages…", role: .destructive) { confirmClear = true }
                }
            }
        }
        .formStyle(.grouped)
        .scrollDisabled(true)
        .fixedSize(horizontal: false, vertical: true)
        .confirmationDialog("Clear all messages?", isPresented: $confirmClear) {
            Button("Clear All Messages", role: .destructive) { app.library.clearEverything() }
        } message: {
            Text("Messages, including saved ones, are removed from this Mac. Servers and topics stay.")
        }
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
        .scrollDisabled(true)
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
