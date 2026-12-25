import Foundation
import SwiftData

@MainActor
enum Ingest {
    enum Outcome: Equatable {
        case inserted
        case updated
        case cleared
        case deleted
        case ignored
    }

    @discardableResult
    static func apply(_ event: NtfyEvent, to topic: Topic, in context: ModelContext) -> Outcome {
        switch event.event {
        case .message, .messageClear, .messageDelete:
            guard !event.id.isEmpty else { return .ignored }
            topic.cursor = max(topic.cursor, event.time)
        default:
            return .ignored
        }
        let current = latest(sequence: event.sequence, topicID: topic.id, in: context)
        switch event.event {
        case .message:
            return message(event, topic: topic, current: current, in: context)
        case .messageClear:
            guard let current, !current.isRead else { return .ignored }
            current.isRead = true
            return .cleared
        case .messageDelete:
            guard let current, !current.isHidden else { return .ignored }
            current.isHidden = true
            current.isRead = true
            return .deleted
        default:
            return .ignored
        }
    }

    private static func message(_ event: NtfyEvent, topic: Topic, current: StoredMessage?, in context: ModelContext) -> Outcome {
        if exists(key: StoredMessage.key(topicID: topic.id, messageID: event.id), in: context) {
            return .ignored
        }
        if let current {
            guard !current.seenIDs.contains(event.id) else { return .ignored }
            let incoming = Date(timeIntervalSince1970: TimeInterval(event.time))
            guard incoming >= current.time else { return .ignored }
            current.apply(event)
            current.isRead = false
            current.isHidden = false
            current.receivedAt = .now
            touch(topic, incoming)
            return .updated
        }
        let stored = StoredMessage(event: event, topic: topic)
        context.insert(stored)
        touch(topic, stored.time)
        return .inserted
    }

    private static func touch(_ topic: Topic, _ time: Date) {
        if topic.lastMessageAt.map({ time > $0 }) ?? true {
            topic.lastMessageAt = time
        }
    }

    static func backfillLastMessage(in context: ModelContext) {
        guard let topics = try? context.fetch(FetchDescriptor<Topic>(predicate: #Predicate { $0.lastMessageAt == nil })) else { return }
        for topic in topics {
            let id = topic.id
            var descriptor = FetchDescriptor<StoredMessage>(
                predicate: #Predicate { $0.topicID == id },
                sortBy: [SortDescriptor(\.time, order: .reverse)]
            )
            descriptor.fetchLimit = 1
            topic.lastMessageAt = (try? context.fetch(descriptor).first)?.time
        }
        try? context.save()
    }

    static func latest(sequence: String, topicID: UUID, in context: ModelContext) -> StoredMessage? {
        var descriptor = FetchDescriptor<StoredMessage>(
            predicate: #Predicate { $0.topicID == topicID && $0.sequenceID == sequence },
            sortBy: [SortDescriptor(\.time, order: .reverse)]
        )
        descriptor.fetchLimit = 1
        return try? context.fetch(descriptor).first
    }

    static func exists(key: String, in context: ModelContext) -> Bool {
        var descriptor = FetchDescriptor<StoredMessage>(predicate: #Predicate { $0.key == key })
        descriptor.fetchLimit = 1
        return ((try? context.fetchCount(descriptor)) ?? 0) > 0
    }

    static func prune(topicID: UUID, keep: Int, in context: ModelContext) {
        let descriptor = FetchDescriptor<StoredMessage>(
            predicate: #Predicate { $0.topicID == topicID && !$0.isSaved && !$0.isHidden },
            sortBy: [SortDescriptor(\.time, order: .reverse)]
        )
        guard let visible = try? context.fetch(descriptor), visible.count > keep else { return }
        for message in visible.dropFirst(max(keep, 0)) {
            message.isHidden = true
            message.isRead = true
        }
    }

    static func purgeHidden(keep: Int, in context: ModelContext) {
        let descriptor = FetchDescriptor<StoredMessage>(
            predicate: #Predicate { $0.isHidden },
            sortBy: [SortDescriptor(\.time, order: .reverse)]
        )
        guard let hidden = try? context.fetch(descriptor) else { return }
        for messages in Dictionary(grouping: hidden, by: \.topicID).values {
            for message in messages.dropFirst(max(keep, 0)) {
                context.delete(message)
            }
        }
        try? context.save()
    }
}
