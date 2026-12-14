import SwiftData
import SwiftUI

@main
struct NtfydApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var app = AppModel()

    var body: some Scene {
        MenuBarExtra {
            MenuBarContent()
                .systemAccent()
                .environment(app)
                .modelContainer(app.container)
        } label: {
            MenuBarLabel()
                .environment(app)
                .modelContainer(app.container)
        }
        .menuBarExtraStyle(.window)

        Window("ntfyd", id: WindowID.main) {
            MainWindow()
                .systemAccent()
                .environment(app)
                .modelContainer(app.container)
        }
        .defaultSize(width: 1180, height: 720)
        .windowToolbarStyle(.unified)
        .commands {
            MessageCommands(app: app)
            #if DIRECT
            UpdateCommands()
            #endif
        }

        Settings {
            SettingsView()
                .systemAccent()
                .environment(app)
                .modelContainer(app.container)
        }
    }
}

enum WindowID {
    static let main = "main"
}
