import AppKit
import SwiftData

@MainActor
final class StatusMenu: NSObject {
    private weak var app: AppModel?
    private var monitor: Any?

    init(app: AppModel) {
        self.app = app
        super.init()
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.rightMouseDown]) { [weak self] event in
            guard let window = event.window, String(describing: type(of: window)).contains("StatusBarWindow") else { return event }
            let handled = MainActor.assumeIsolated { self?.show(in: window) ?? false }
            return handled ? nil : event
        }
    }

    private func show(in window: NSWindow) -> Bool {
        guard let view = window.contentView else { return false }
        let menu = NSMenu()
        menu.addItem(item("Open ntfyd", #selector(openMain), symbol: "macwindow"))
        let markAll = item("Mark All Read", #selector(markAllRead), symbol: "checkmark.circle")
        markAll.isEnabled = (app?.library.unreadCount() ?? 0) > 0
        menu.addItem(markAll)
        let mute = NSMenuItem(title: app?.isMuted == true ? "Muted" : "Mute", action: nil, keyEquivalent: "")
        mute.image = NSImage(systemSymbolName: app?.isMuted == true ? "bell.slash" : "bell", accessibilityDescription: nil)
        let submenu = NSMenu()
        if app?.isMuted == true {
            submenu.addItem(item("Unmute", #selector(unmute)))
            submenu.addItem(.separator())
        }
        for (index, option) in MuteOption.allCases.enumerated() {
            let entry = item(option.title, #selector(muteOption(_:)))
            entry.tag = index
            submenu.addItem(entry)
        }
        mute.submenu = submenu
        menu.addItem(mute)
        menu.addItem(.separator())
        menu.addItem(item("Settings…", #selector(openSettings), symbol: "gearshape"))
        menu.addItem(item("Quit ntfyd", #selector(quit), symbol: "power"))
        for entry in menu.items where entry.action != nil {
            entry.target = self
        }
        for entry in submenu.items {
            entry.target = self
        }
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: view.bounds.height + 4), in: view)
        return true
    }

    private func item(_ title: String, _ action: Selector, symbol: String? = nil) -> NSMenuItem {
        let entry = NSMenuItem(title: title, action: action, keyEquivalent: "")
        if let symbol {
            entry.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        }
        return entry
    }

    @objc private func openMain() {
        app?.openMain?()
        DockPolicy.bringForward()
    }

    @objc private func markAllRead() {
        app?.library.markEverythingRead()
    }

    @objc private func unmute() {
        app?.unmute()
    }

    @objc private func muteOption(_ sender: NSMenuItem) {
        guard MuteOption.allCases.indices.contains(sender.tag) else { return }
        app?.mute(MuteOption.allCases[sender.tag])
    }

    @objc private func openSettings() {
        app?.openSettings?()
        DockPolicy.bringForward()
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}
