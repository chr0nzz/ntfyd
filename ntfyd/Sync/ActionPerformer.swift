import AppKit
import Foundation

@MainActor
enum ActionPerformer {
    static func perform(_ action: NtfyAction, on message: StoredMessage, library: Library) async throws -> String? {
        var note: String?
        switch ActionRunner.kind(action) {
        case .view:
            guard let url = SafeURL.open(action.url) else { throw ActionError.invalidURL }
            NSWorkspace.shared.open(url)
        case .copy:
            Clipboard.copy(action.value ?? "")
            note = "Copied"
        case .http:
            guard UserDefaults.standard.bool(forKey: Prefs.allowHttpActions) else { throw ActionError.disabled }
            try await ActionRunner.run(action)
            note = "\(action.label): done"
        default:
            return nil
        }
        if action.clear == true {
            library.setRead(message, true)
        }
        return note
    }
}
