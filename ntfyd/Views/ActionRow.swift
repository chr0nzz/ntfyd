import AppKit
import SwiftUI

struct ActionRow: View {
    let message: StoredMessage
    @Environment(AppModel.self) private var app
    @AppStorage(Prefs.allowHttpActions) private var allowHttp = false
    @State private var running: Int?
    @State private var result: String?
    @State private var failed = false

    var body: some View {
        let actions = message.actions.filter(ActionRunner.isSupported)
        let click = SafeURL.open(message.click)
        if !actions.isEmpty || click != nil {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    ForEach(Array(actions.enumerated()), id: \.offset) { index, action in
                        button(action, index: index)
                    }
                    if let click {
                        if actions.isEmpty {
                            Button("Open Link", systemImage: "link") { NSWorkspace.shared.open(click) }
                                .buttonStyle(.glassProminent)
                        } else {
                            Button("Open Link", systemImage: "link") { NSWorkspace.shared.open(click) }
                                .buttonStyle(.glass)
                        }
                    }
                }
                if let result {
                    Label(result, systemImage: failed ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                        .font(.caption)
                        .foregroundStyle(failed ? AnyShapeStyle(.red) : AnyShapeStyle(.secondary))
                }
            }
        }
    }

    @ViewBuilder
    private func button(_ action: NtfyAction, index: Int) -> some View {
        let kind = ActionRunner.kind(action)
        let disabled = (kind == .http && !allowHttp) || running != nil
        let label = Label {
            Text(action.label)
        } icon: {
            if running == index {
                ProgressView().controlSize(.mini)
            } else {
                Image(systemName: symbol(kind))
            }
        }
        Group {
            if index == 0 {
                Button { run(action, index: index) } label: { label }
                    .buttonStyle(.glassProminent)
            } else {
                Button { run(action, index: index) } label: { label }
                    .buttonStyle(.glass)
            }
        }
        .disabled(disabled)
        .help(kind == .http && !allowHttp ? ActionError.disabled.localizedDescription : helpText(action, kind))
    }

    private func symbol(_ kind: ActionKind?) -> String {
        switch kind {
        case .view: "arrow.up.forward.square"
        case .http: "paperplane"
        case .copy: "doc.on.doc"
        default: "circle"
        }
    }

    private func helpText(_ action: NtfyAction, _ kind: ActionKind?) -> String {
        switch kind {
        case .http: "\((action.method ?? "POST").uppercased()) \(action.url ?? "")"
        case .copy: "Copy to clipboard"
        default: action.url ?? ""
        }
    }

    private func run(_ action: NtfyAction, index: Int) {
        result = nil
        failed = false
        switch ActionRunner.kind(action) {
        case .view:
            if let url = SafeURL.open(action.url) { NSWorkspace.shared.open(url) }
            finish(action)
        case .copy:
            Clipboard.copy(action.value ?? "")
            result = "Copied"
            finish(action)
        case .http:
            guard allowHttp else { return }
            running = index
            Task {
                defer { running = nil }
                do {
                    try await ActionRunner.run(action)
                    result = "\(action.label): done"
                    finish(action)
                } catch {
                    failed = true
                    result = "\(action.label): \(error.localizedDescription)"
                }
            }
        default:
            break
        }
    }

    private func finish(_ action: NtfyAction) {
        if action.clear == true {
            app.library.setRead(message, true)
        }
    }
}

enum Prefs {
    static let allowHttpActions = "allowHttpActions"
    static let menuBarCount = "menuBarCount"
}
