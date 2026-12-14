import AppKit
import SwiftUI

extension FocusedValues {
    @Entry var messageKey: String?
}

struct MessageCommands: Commands {
    let app: AppModel
    @FocusedValue(\.messageKey) private var key: String?

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("New Message…") {
                app.sheet = .compose(topicID: nil, text: "")
                app.openMain?()
            }
            .keyboardShortcut("n")
        }
        CommandMenu("Message") {
            let message = key.flatMap { app.library.message(key: $0) }
            Button(message?.isRead == false ? "Mark as Read" : "Mark as Unread") {
                if let message { app.library.toggleRead(message) }
            }
            .keyboardShortcut("u", modifiers: [.command, .shift])
            .disabled(message == nil)
            Button(message?.isSaved == true ? "Remove from Saved" : "Save") {
                if let message { app.library.toggleSaved(message) }
            }
            .keyboardShortcut("l", modifiers: [.command, .shift])
            .disabled(message == nil)
            Button("Copy Message") {
                if let message { Clipboard.copy(Clipboard.text(of: message)) }
            }
            .keyboardShortcut("c", modifiers: [.command, .option])
            .disabled(message == nil)
            Button("Open Link") {
                if let url = SafeURL.open(message?.click) { NSWorkspace.shared.open(url) }
            }
            .keyboardShortcut("o")
            .disabled(SafeURL.open(message?.click) == nil)
            Divider()
            Button("Delete") {
                if let message { app.library.delete(message) }
            }
            .keyboardShortcut(.delete, modifiers: .command)
            .disabled(message == nil)
        }
    }
}
