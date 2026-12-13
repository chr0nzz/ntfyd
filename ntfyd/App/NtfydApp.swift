import SwiftUI

@main
struct NtfydApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        MenuBarExtra {
            MenuBarContent()
        } label: {
            Image("MenuBarIcon")
        }
        .menuBarExtraStyle(.window)

        Window("ntfyd", id: WindowID.main) {
            MainWindow()
        }
        .defaultSize(width: 1180, height: 720)
        .windowToolbarStyle(.unified)

        Settings {
            SettingsView()
        }
    }
}

enum WindowID {
    static let main = "main"
}
