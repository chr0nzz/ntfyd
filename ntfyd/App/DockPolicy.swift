import AppKit

@MainActor
enum DockPolicy {
    static let key = "showInDock"

    enum WindowKind {
        case main
        case settings
    }

    static var showInDock: Bool {
        UserDefaults.standard.bool(forKey: key)
    }

    static func apply() {
        let policy: NSApplication.ActivationPolicy = showInDock ? .regular : .accessory
        if NSApp.activationPolicy() != policy {
            NSApp.setActivationPolicy(policy)
        }
    }

    static func watch() {
        let center = NotificationCenter.default
        let names: [Notification.Name] = [
            NSWindow.didBecomeKeyNotification,
            NSWindow.didBecomeMainNotification,
            NSWindow.willCloseNotification,
            NSApplication.didBecomeActiveNotification,
            NSApplication.didResignActiveNotification,
        ]
        for name in names {
            center.addObserver(forName: name, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated {
                    apply()
                    Task { @MainActor in apply() }
                }
            }
        }
    }

    static func bringForward() {
        NSApp.activate()
    }

    static func present(_ kind: WindowKind, open: () -> Void) {
        closeMenuBarPanel()
        NSApp.activate()
        open()
        Task { @MainActor in
            for _ in 0..<20 {
                if let window = window(kind), window.isVisible {
                    window.makeKeyAndOrderFront(nil)
                    window.orderFrontRegardless()
                    NSApp.activate()
                    return
                }
                try? await Task.sleep(for: .milliseconds(50))
            }
        }
    }

    static let settingsTitles: Set<String> = ["General", "Notifications", "Servers", "Appearance", "Advanced"]

    static func window(_ kind: WindowKind) -> NSWindow? {
        if kind == .settings, let byTitle = NSApp.windows.first(where: { settingsTitles.contains($0.title) && !String(describing: type(of: $0)).contains("MenuBarExtra") }) {
            return byTitle
        }
        return NSApp.windows.first { window in
            let id = window.identifier?.rawValue ?? ""
            switch kind {
            case .main: return id.hasPrefix(WindowID.main)
            case .settings: return id.localizedCaseInsensitiveContains("settings")
            }
        }
    }

    static func closeMenuBarPanel() {
        for window in NSApp.windows where window.isVisible && String(describing: type(of: window)).contains("MenuBarExtra") {
            window.close()
        }
    }
}
