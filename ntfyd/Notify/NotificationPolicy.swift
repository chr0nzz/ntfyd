import Foundation
import UserNotifications

struct MessageSnapshot: Sendable, Equatable {
    var key: String
    var topicID: UUID
    var sequence: String
    var title: String
    var body: String
    var priority: Int
    var tags: [String]
    var isMarkdown: Bool
    var actions: [NtfyAction]
    var attachment: NtfyAttachment?
}

struct PlannedAction: Sendable, Equatable {
    var index: Int
    var title: String
}

struct NotificationPlan: Sendable, Equatable {
    var identifier: String
    var thread: String
    var title: String
    var subtitle: String
    var body: String
    var level: UNNotificationInterruptionLevel
    var sound: Bool
    var actions: [PlannedAction]
    var key: String

    var category: String {
        NotificationPolicy.category(for: actions)
    }
}

enum NotificationPolicy {
    static let baseCategory = "msg"
    static let readAction = "read"
    static let actionPrefix = "action."

    static func shouldNotify(priority: Int, minPriority: Int, topicMutedUntil: Date?, appMuted: Bool, enabled: Bool, now: Date = .now) -> Bool {
        guard enabled, !appMuted else { return false }
        if let topicMutedUntil, topicMutedUntil > now { return false }
        return priority >= max(minPriority, 1)
    }

    static func level(for priority: Int) -> UNNotificationInterruptionLevel {
        switch priority {
        case 5: .timeSensitive
        case 1, 2: .passive
        default: .active
        }
    }

    static func identifier(topicID: UUID, sequence: String) -> String {
        "\(topicID.uuidString)/\(sequence)"
    }

    static func category(for actions: [PlannedAction]) -> String {
        guard !actions.isEmpty else { return baseCategory }
        return baseCategory + "|" + actions.map { "\($0.index):\($0.title)" }.joined(separator: "|")
    }

    static func plan(_ message: MessageSnapshot, topicTitle: String, serverName: String?, allowHttp: Bool) -> NotificationPlan {
        let emoji = Emoji.prefix(for: message.tags)
        let base = message.title.isEmpty ? topicTitle : message.title
        let title = emoji.isEmpty ? base : "\(emoji) \(base)"
        let subtitle = [serverName, message.title.isEmpty ? nil : topicTitle].compactMap { $0 }.joined(separator: " · ")
        let body = message.isMarkdown ? Markdown.plain(message.body) : message.body
        var actions: [PlannedAction] = []
        for (index, action) in message.actions.enumerated() where ActionRunner.isSupported(action) {
            if ActionRunner.kind(action) == .http && !allowHttp { continue }
            actions.append(PlannedAction(index: index, title: action.label))
        }
        return NotificationPlan(
            identifier: identifier(topicID: message.topicID, sequence: message.sequence),
            thread: message.topicID.uuidString,
            title: title,
            subtitle: subtitle,
            body: body.isEmpty ? "New message" : body,
            level: level(for: message.priority),
            sound: message.priority >= 3,
            actions: Array(actions.prefix(3)),
            key: message.key
        )
    }
}

extension StoredMessage {
    var snapshot: MessageSnapshot {
        MessageSnapshot(
            key: key,
            topicID: topicID,
            sequence: sequenceID,
            title: title,
            body: body,
            priority: priority,
            tags: tags,
            isMarkdown: isMarkdown,
            actions: actions,
            attachment: attachment
        )
    }
}
