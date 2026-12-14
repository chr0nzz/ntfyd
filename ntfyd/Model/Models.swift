import Foundation
import SwiftData

enum AuthKind: String, Codable, CaseIterable, Sendable {
    case none
    case basic
    case token
}

@Model
final class Server {
    @Attribute(.unique) var id: UUID
    var name: String
    var baseURL: String
    var authRaw: String
    var username: String
    var order: Int
    var createdAt: Date
    var syncSubscriptions: Bool = false
    var syncRead: Bool = false
    var syncTopic: String = ""
    var syncError: String = ""
    var reservationsEnabled: Bool = false
    var issuedToken: Bool = false
    var role: String = ""

    init(name: String, baseURL: String, auth: AuthKind, username: String = "", order: Int = 0) {
        id = UUID()
        self.name = name
        self.baseURL = baseURL
        authRaw = auth.rawValue
        self.username = username
        self.order = order
        createdAt = .now
    }

    var auth: AuthKind {
        get { AuthKind(rawValue: authRaw) ?? .none }
        set { authRaw = newValue.rawValue }
    }

    var host: String {
        guard let url = URL(string: baseURL), let host = url.host() else { return baseURL }
        if let port = url.port { return "\(host):\(port)" }
        return host
    }
}

@Model
final class Topic {
    @Attribute(.unique) var id: UUID
    var serverID: UUID
    var name: String
    var displayName: String
    var glyph: String
    var history: String
    var cursor: Int
    var minPriority: Int
    var mutedUntil: Date?
    var order: Int
    var createdAt: Date
    var fromAccount: Bool = false
    var reservation: String = ""
    var lastMessageAt: Date?

    init(serverID: UUID, name: String, displayName: String = "", glyph: String = Topic.defaultGlyph, history: String = "all", order: Int = 0) {
        id = UUID()
        self.serverID = serverID
        self.name = name
        self.displayName = displayName
        self.glyph = glyph
        self.history = history
        cursor = 0
        minPriority = 1
        mutedUntil = nil
        self.order = order
        createdAt = .now
    }

    static let defaultGlyph = "number"

    var title: String {
        displayName.isEmpty ? name : displayName
    }

    var isMuted: Bool {
        guard let mutedUntil else { return false }
        return mutedUntil > .now
    }

    static func byRecent(_ topics: [Topic]) -> [Topic] {
        topics.enumerated().sorted { a, b in
            switch (a.element.lastMessageAt, b.element.lastMessageAt) {
            case let (x?, y?) where x != y: return x > y
            case (.some, nil): return true
            case (nil, .some): return false
            default: return a.offset < b.offset
            }
        }.map(\.element)
    }
}

@Model
final class StoredMessage {
    @Attribute(.unique) var key: String
    var messageID: String
    var sequenceID: String
    var topicID: UUID
    var serverID: UUID
    var time: Date
    var expires: Date?
    var title: String
    var body: String
    var priority: Int
    var tags: [String]
    var click: String
    var icon: String
    var contentType: String
    var attachmentData: Data?
    var actionsData: Data?
    var isRead: Bool
    var isSaved: Bool
    var isHidden: Bool
    var receivedAt: Date
    var seenIDs: [String] = []

    init(event: NtfyEvent, topic: Topic) {
        key = StoredMessage.key(topicID: topic.id, messageID: event.id)
        messageID = event.id
        sequenceID = event.sequence
        topicID = topic.id
        serverID = topic.serverID
        time = .distantPast
        title = ""
        body = ""
        priority = 3
        tags = []
        click = ""
        icon = ""
        contentType = ""
        isRead = false
        isSaved = false
        isHidden = false
        receivedAt = .now
        apply(event)
    }

    func apply(_ event: NtfyEvent) {
        key = StoredMessage.key(topicID: topicID, messageID: event.id)
        messageID = event.id
        if !seenIDs.contains(event.id) { seenIDs.append(event.id) }
        time = Date(timeIntervalSince1970: TimeInterval(event.time))
        expires = event.expires.map { Date(timeIntervalSince1970: TimeInterval($0)) }
        title = event.title ?? ""
        body = event.message ?? ""
        priority = NtfyEvent.clampPriority(event.priority)
        tags = event.tags ?? []
        click = event.click ?? ""
        icon = event.icon ?? ""
        contentType = event.contentType ?? ""
        attachmentData = event.attachment.flatMap { try? JSONEncoder().encode($0) }
        actionsData = event.actions.flatMap { $0.isEmpty ? nil : try? JSONEncoder().encode($0) }
    }

    static func key(topicID: UUID, messageID: String) -> String {
        "\(topicID.uuidString)/\(messageID)"
    }

    var attachment: NtfyAttachment? {
        attachmentData.flatMap { try? JSONDecoder().decode(NtfyAttachment.self, from: $0) }
    }

    var actions: [NtfyAction] {
        actionsData.flatMap { try? JSONDecoder().decode([NtfyAction].self, from: $0) } ?? []
    }

    var isMarkdown: Bool {
        contentType.lowercased().hasPrefix("text/markdown")
    }

    var previewBody: String {
        isMarkdown ? Markdown.plain(body) : body
    }
}
