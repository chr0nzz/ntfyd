import AppKit

@MainActor
enum DockPolicy {
    static let key = "showInDock"

    static var showInDock: Bool {
        UserDefaults.standard.bool(forKey: key)
    }

    static func apply() {
        NSApp.setActivationPolicy(showInDock ? .regular : .accessory)
    }

    static func bringForward() {
        NSApp.activate()
    }
}
