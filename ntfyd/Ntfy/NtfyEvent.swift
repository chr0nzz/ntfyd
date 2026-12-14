import Foundation

struct NtfyEvent: Decodable, Sendable, Equatable {
    enum Kind: String, Sendable {
        case open
        case keepalive
        case message
        case messageDelete = "message_delete"
        case messageClear = "message_clear"
        case pollRequest = "poll_request"
        case unknown
    }

    var id: String
    var time: Int
    var expires: Int?
    var event: Kind
    var topic: String
    var sequenceID: String?
    var title: String?
    var message: String?
    var priority: Int?
    var tags: [String]?
    var click: String?
    var icon: String?
    var contentType: String?
    var attachment: NtfyAttachment?
    var actions: [NtfyAction]?

    enum CodingKeys: String, CodingKey {
        case id, time, expires, event, topic, title, message, priority, tags, click, icon, attachment, actions
        case sequenceID = "sequence_id"
        case contentType = "content_type"
    }

    init(
        id: String,
        time: Int,
        event: Kind = .message,
        topic: String,
        sequenceID: String? = nil,
        title: String? = nil,
        message: String? = nil,
        priority: Int? = nil,
        tags: [String]? = nil,
        click: String? = nil,
        icon: String? = nil,
        contentType: String? = nil,
        expires: Int? = nil,
        attachment: NtfyAttachment? = nil,
        actions: [NtfyAction]? = nil
    ) {
        self.id = id
        self.time = time
        self.event = event
        self.topic = topic
        self.sequenceID = sequenceID
        self.title = title
        self.message = message
        self.priority = priority
        self.tags = tags
        self.click = click
        self.icon = icon
        self.contentType = contentType
        self.expires = expires
        self.attachment = attachment
        self.actions = actions
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? ""
        time = try c.decodeIfPresent(Int.self, forKey: .time) ?? 0
        expires = try? c.decodeIfPresent(Int.self, forKey: .expires)
        let raw = try c.decodeIfPresent(String.self, forKey: .event) ?? ""
        event = Kind(rawValue: raw) ?? .unknown
        topic = try c.decodeIfPresent(String.self, forKey: .topic) ?? ""
        sequenceID = try? c.decodeIfPresent(String.self, forKey: .sequenceID)
        title = try? c.decodeIfPresent(String.self, forKey: .title)
        message = try? c.decodeIfPresent(String.self, forKey: .message)
        priority = try? c.decodeIfPresent(Int.self, forKey: .priority)
        tags = try? c.decodeIfPresent([String].self, forKey: .tags)
        click = try? c.decodeIfPresent(String.self, forKey: .click)
        icon = try? c.decodeIfPresent(String.self, forKey: .icon)
        contentType = try? c.decodeIfPresent(String.self, forKey: .contentType)
        attachment = try? c.decodeIfPresent(NtfyAttachment.self, forKey: .attachment)
        actions = try? c.decodeIfPresent([LossyAction].self, forKey: .actions)?.compactMap(\.value)
    }

    var sequence: String {
        if let sequenceID, !sequenceID.isEmpty { return sequenceID }
        return id
    }

    static func clampPriority(_ value: Int?) -> Int {
        min(max(value ?? 3, 1), 5)
    }
}

struct NtfyAttachment: Codable, Sendable, Equatable {
    var name: String
    var url: String
    var type: String?
    var size: Int?
    var expires: Int?
}

struct NtfyAction: Codable, Sendable, Equatable {
    var action: String
    var label: String
    var url: String?
    var method: String?
    var headers: [String: String]?
    var body: String?
    var value: String?
    var clear: Bool?
}

private struct LossyAction: Decodable {
    let value: NtfyAction?

    init(from decoder: Decoder) throws {
        value = try? NtfyAction(from: decoder)
    }
}

struct NtfyServerError: Decodable, Sendable {
    var code: Int?
    var http: Int?
    var error: String?

    static let known: [Int: String] = [
        40014: "This server doesn't accept attachments. Attach a link instead, or ask the server admin to turn attachments on.",
        40015: "The attachment would expire before the scheduled delivery. Pick an earlier time.",
        40018: "One of the action buttons is not valid.",
        41301: "The message is too large for this server.",
        41302: "The attachment is too large for this server.",
        42908: "You have used up this server's attachment allowance for today.",
    ]

    static func message(from data: Data) -> String {
        if let parsed = try? JSONDecoder().decode(NtfyServerError.self, from: data) {
            if let code = parsed.code, let known = known[code] { return known }
            if let error = parsed.error, !error.isEmpty {
                var text = error
                if text.hasPrefix("invalid request: ") { text.removeFirst("invalid request: ".count) }
                return text.prefix(1).uppercased() + text.dropFirst()
            }
        }
        return String(decoding: data.prefix(300), as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

struct NtfyConfig: Decodable, Sendable, Equatable {
    var enableLogin: Bool?
    var requireLogin: Bool?
    var enableReservations: Bool?

    enum CodingKeys: String, CodingKey {
        case enableLogin = "enable_login"
        case requireLogin = "require_login"
        case enableReservations = "enable_reservations"
    }
}

struct NtfyAccount: Decodable, Sendable, Equatable {
    struct Subscription: Decodable, Sendable, Equatable {
        var baseURL: String
        var topic: String
        var displayName: String?

        enum CodingKeys: String, CodingKey {
            case topic
            case baseURL = "base_url"
            case displayName = "display_name"
        }
    }

    struct Reservation: Decodable, Sendable, Equatable {
        var topic: String
        var everyone: String
    }

    var username: String
    var role: String?
    struct Token: Decodable, Sendable, Equatable {
        var token: String
        var label: String?
        var expires: Int?
    }

    var syncTopic: String?
    var subscriptions: [Subscription]?
    var reservations: [Reservation]?
    var tokens: [Token]? = nil

    enum CodingKeys: String, CodingKey {
        case username, role, subscriptions, reservations, tokens
        case syncTopic = "sync_topic"
    }
}

struct NtfyToken: Decodable, Sendable {
    var token: String
}
