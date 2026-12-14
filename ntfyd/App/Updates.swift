#if DIRECT
import AppKit
import Sparkle
import SwiftUI

@MainActor
enum Updates {
    static let controller = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: nil, userDriverDelegate: nil)

    static func check() {
        NSApp.activate()
        controller.checkForUpdates(nil)
    }
}

struct UpdateCommands: Commands {
    var body: some Commands {
        CommandGroup(after: .appInfo) {
            Button("Check for Updates…") { Updates.check() }
        }
    }
}

struct AutomaticUpdatesToggle: View {
    @State private var enabled = Updates.controller.updater.automaticallyChecksForUpdates

    var body: some View {
        Toggle("Check for updates automatically", isOn: $enabled)
            .onChange(of: enabled) { _, value in
                Updates.controller.updater.automaticallyChecksForUpdates = value
            }
    }
}
#endif
