import Foundation

struct DraftAction: Sendable, Equatable, Identifiable {
    var id = UUID()
    var kind: ActionKind = .view
    var label = ""
    var url = ""
    var method = "POST"
    var body = ""
    var value = ""
    var clear = false

    var ntfy: NtfyAction {
        switch kind {
        case .http:
            NtfyAction(action: "http", label: label, url: url, method: method.isEmpty ? "POST" : method.uppercased(), headers: nil, body: body.isEmpty ? nil : body, value: nil, clear: clear ? true : nil)
        case .copy:
            NtfyAction(action: "copy", label: label, url: nil, method: nil, headers: nil, body: nil, value: value, clear: clear ? true : nil)
        default:
            NtfyAction(action: kind.rawValue, label: label, url: url, method: nil, headers: nil, body: nil, value: nil, clear: clear ? true : nil)
        }
    }
}

enum Delivery: Sendable, Equatable, Hashable {
    case now
    case after(String)
    case at(Date)

    var parameter: String? {
        switch self {
        case .now: nil
        case let .after(duration): duration
        case let .at(date): String(Int(date.timeIntervalSince1970))
        }
    }
}

struct PublishDraft: Sendable, Equatable {
    var topic: String
    var message = ""
    var title = ""
    var markdown = false
    var priority = 3
    var tags = ""
    var click = ""
    var attachURL = ""
    var file: URL?
    var filename = ""
    var delivery: Delivery = .now
    var actions: [DraftAction] = []

    var tagList: [String] {
        tags.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    var uploadName: String {
        let name = filename.trimmingCharacters(in: .whitespaces)
        if !name.isEmpty { return name }
        return file?.lastPathComponent ?? ""
    }

    var expectedMessage: String {
        let text = message.trimmingCharacters(in: .whitespacesAndNewlines)
        if !text.isEmpty { return message }
        if file != nil { return "You received a file: \(uploadName)" }
        return "triggered"
    }
}

enum DraftError: LocalizedError, Equatable {
    case topic
    case empty
    case click
    case attach
    case action(Int)
    case tooManyActions

    var errorDescription: String? {
        switch self {
        case .topic: "Pick a topic to send to."
        case .empty: "Write a message or attach a file."
        case .click: "The click URL is not a valid link."
        case .attach: "The attachment URL must start with http or https."
        case let .action(index): "Action button \(index + 1) needs a label and a valid link or value."
        case .tooManyActions: "ntfy allows up to 3 action buttons."
        }
    }
}

enum PublishRequest {
    static func validate(_ draft: PublishDraft) throws {
        guard Endpoint.isValidTopic(draft.topic) else { throw DraftError.topic }
        if draft.message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && draft.file == nil && draft.attachURL.isEmpty && draft.title.isEmpty {
            throw DraftError.empty
        }
        if !draft.click.isEmpty && SafeURL.open(draft.click) == nil { throw DraftError.click }
        if !draft.attachURL.isEmpty && SafeURL.web(draft.attachURL) == nil { throw DraftError.attach }
        if draft.actions.count > 3 { throw DraftError.tooManyActions }
        for (index, action) in draft.actions.enumerated() {
            let ntfy = action.ntfy
            if action.label.trimmingCharacters(in: .whitespaces).isEmpty || !ActionRunner.isSupported(ntfy) {
                throw DraftError.action(index)
            }
        }
    }

    static func json(_ draft: PublishDraft) -> [String: Any] {
        var body: [String: Any] = ["topic": draft.topic]
        if !draft.message.isEmpty { body["message"] = draft.message }
        if !draft.title.isEmpty { body["title"] = draft.title }
        if draft.priority != 3 { body["priority"] = min(max(draft.priority, 1), 5) }
        if !draft.tagList.isEmpty { body["tags"] = draft.tagList }
        if !draft.click.isEmpty { body["click"] = draft.click }
        if !draft.attachURL.isEmpty { body["attach"] = draft.attachURL }
        if !draft.filename.isEmpty { body["filename"] = draft.filename }
        if draft.markdown { body["markdown"] = true }
        if let delay = draft.delivery.parameter { body["delay"] = delay }
        if !draft.actions.isEmpty { body["actions"] = draft.actions.map { actionObject($0.ntfy) } }
        return body
    }

    static func actionObject(_ action: NtfyAction) -> [String: Any] {
        var object: [String: Any] = ["action": action.action, "label": action.label]
        if let url = action.url { object["url"] = url }
        if let method = action.method { object["method"] = method }
        if let body = action.body { object["body"] = body }
        if let value = action.value { object["value"] = value }
        if action.clear == true { object["clear"] = true }
        return object
    }

    static func headers(_ draft: PublishDraft) -> [String: String] {
        var headers: [String: String] = [:]
        if !draft.message.isEmpty { headers["X-Message"] = encode(draft.message.replacingOccurrences(of: "\n", with: "\\n")) }
        if !draft.title.isEmpty { headers["X-Title"] = encode(draft.title) }
        if draft.priority != 3 { headers["X-Priority"] = String(min(max(draft.priority, 1), 5)) }
        if !draft.tagList.isEmpty { headers["X-Tags"] = encode(draft.tagList.joined(separator: ",")) }
        if !draft.click.isEmpty { headers["X-Click"] = draft.click }
        if draft.markdown { headers["X-Markdown"] = "yes" }
        if let delay = draft.delivery.parameter { headers["X-Delay"] = delay }
        if !draft.uploadName.isEmpty { headers["X-Filename"] = encode(draft.uploadName) }
        if !draft.actions.isEmpty, let data = try? JSONSerialization.data(withJSONObject: draft.actions.map { actionObject($0.ntfy) }, options: [.sortedKeys]) {
            headers["X-Actions"] = encode(String(decoding: data, as: UTF8.self))
        }
        return headers
    }

    static func encode(_ value: String) -> String {
        let plain = value.unicodeScalars.allSatisfy { $0.isASCII && $0.value >= 0x20 && $0.value != 0x7f }
        if plain && !value.hasPrefix("=?") { return value }
        return "=?UTF-8?B?" + Data(value.utf8).base64EncodedString() + "?="
    }

    static func jsonRequest(_ draft: PublishDraft, base: URL, credentials: Credentials) throws -> URLRequest {
        let data = try JSONSerialization.data(withJSONObject: json(draft), options: [.sortedKeys])
        return NtfyClient.request(base, method: "POST", credentials: credentials, body: data)
    }

    static func uploadRequest(_ draft: PublishDraft, base: URL, credentials: Credentials) -> URLRequest {
        var request = NtfyClient.request(Endpoint.topic(base: base, draft.topic), method: "PUT", credentials: credentials)
        request.timeoutInterval = 300
        for (name, value) in headers(draft) {
            request.setValue(value, forHTTPHeaderField: name)
        }
        return request
    }

    static func curl(_ draft: PublishDraft, base: URL, auth: AuthKind, username: String) -> String {
        var lines = ["curl"]
        switch auth {
        case .none: break
        case .token: lines.append("-H \"Authorization: Bearer $NTFY_TOKEN\"")
        case .basic: lines.append("-u " + quote("\(username):") + "\"$NTFY_PASSWORD\"")
        }
        if let file = draft.file {
            for (name, value) in headers(draft).sorted(by: { $0.key < $1.key }) {
                lines.append("-H " + quote("\(name): \(value)"))
            }
            lines.append("-T " + quote(file.path(percentEncoded: false)))
            lines.append(quote(Endpoint.topic(base: base, draft.topic).absoluteString))
        } else {
            let data = (try? JSONSerialization.data(withJSONObject: json(draft), options: [.sortedKeys, .withoutEscapingSlashes])) ?? Data()
            lines.append("-d " + quote(String(decoding: data, as: UTF8.self)))
            lines.append(quote(base.absoluteString))
        }
        return lines.joined(separator: " \\\n  ")
    }

    static func quote(_ value: String) -> String {
        "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
}
