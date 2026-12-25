import Foundation
import SwiftData
import Testing
@testable import ntfyd

@MainActor
struct IngestTests {
    let container = AppStore.makeContainer(inMemory: true)
    let topic: Topic

    init() {
        topic = Topic(serverID: UUID(), name: "alerts")
        container.mainContext.insert(topic)
    }

    private var context: ModelContext { container.mainContext }

    private func messages() throws -> [StoredMessage] {
        try context.fetch(FetchDescriptor<StoredMessage>(sortBy: [SortDescriptor(\.time)]))
    }

    private func event(_ id: String, _ time: Int, kind: NtfyEvent.Kind = .message, sequence: String? = nil, body: String = "m") -> NtfyEvent {
        NtfyEvent(id: id, time: time, event: kind, topic: "alerts", sequenceID: sequence, message: body)
    }

    @Test func insertAndDeduplicate() throws {
        #expect(Ingest.apply(event("a", 100), to: topic, in: context) == .inserted)
        #expect(Ingest.apply(event("a", 100), to: topic, in: context) == .ignored)
        #expect(try messages().count == 1)
        #expect(topic.cursor == 100)
    }

    @Test func lastMessageTimeFollowsNewestMessage() {
        #expect(topic.lastMessageAt == nil)
        Ingest.apply(event("a", 200), to: topic, in: context)
        #expect(topic.lastMessageAt == Date(timeIntervalSince1970: 200))
        Ingest.apply(event("b", 150), to: topic, in: context)
        #expect(topic.lastMessageAt == Date(timeIntervalSince1970: 200))
        Ingest.apply(event("c", 300, sequence: "a"), to: topic, in: context)
        #expect(topic.lastMessageAt == Date(timeIntervalSince1970: 300))
    }

    @Test func backfillUsesStoredMessages() throws {
        Ingest.apply(event("a", 400), to: topic, in: context)
        topic.lastMessageAt = nil
        Ingest.backfillLastMessage(in: context)
        #expect(topic.lastMessageAt == Date(timeIntervalSince1970: 400))
    }

    @Test func updateBySequenceReplacesContent() throws {
        Ingest.apply(event("a", 100, sequence: "dl", body: "10%"), to: topic, in: context)
        try messages().first?.isRead = true
        #expect(Ingest.apply(event("b", 110, sequence: "dl", body: "50%"), to: topic, in: context) == .updated)
        let stored = try messages()
        #expect(stored.count == 1)
        #expect(stored.first?.body == "50%")
        #expect(stored.first?.messageID == "b")
        #expect(stored.first?.isRead == false)
    }

    @Test func olderUpdateIsIgnored() throws {
        Ingest.apply(event("b", 110, sequence: "dl", body: "50%"), to: topic, in: context)
        #expect(Ingest.apply(event("a", 100, sequence: "dl", body: "10%"), to: topic, in: context) == .ignored)
        #expect(try messages().first?.body == "50%")
    }

    @Test func redeliveredOriginalAfterUpdateIsIgnored() throws {
        Ingest.apply(event("a", 100, sequence: "dl", body: "10%"), to: topic, in: context)
        Ingest.apply(event("b", 110, sequence: "dl", body: "50%"), to: topic, in: context)
        #expect(Ingest.apply(event("a", 100, sequence: "dl", body: "10%"), to: topic, in: context) == .ignored)
        #expect(Ingest.apply(event("b", 110, sequence: "dl", body: "50%"), to: topic, in: context) == .ignored)
        #expect(try messages().count == 1)
    }

    @Test func clearMarksRead() throws {
        Ingest.apply(event("a", 100), to: topic, in: context)
        #expect(Ingest.apply(event("c", 120, kind: .messageClear, sequence: "a"), to: topic, in: context) == .cleared)
        #expect(try messages().first?.isRead == true)
        #expect(Ingest.apply(event("c2", 121, kind: .messageClear, sequence: "a"), to: topic, in: context) == .ignored)
        #expect(topic.cursor == 121)
    }

    @Test func deleteHides() throws {
        Ingest.apply(event("a", 100), to: topic, in: context)
        #expect(Ingest.apply(event("d", 130, kind: .messageDelete, sequence: "a"), to: topic, in: context) == .deleted)
        #expect(try messages().allSatisfy(\.isHidden))
        #expect(Ingest.apply(event("d", 130, kind: .messageDelete, sequence: "a"), to: topic, in: context) == .ignored)
        #expect(Ingest.apply(event("d2", 131, kind: .messageDelete, sequence: "zzz"), to: topic, in: context) == .ignored)
    }

    @Test func replayAfterDeleteDoesNotResurrect() throws {
        Ingest.apply(event("a", 100, sequence: "dl", body: "10%"), to: topic, in: context)
        Ingest.apply(event("b", 100, sequence: "dl", body: "100%"), to: topic, in: context)
        Ingest.apply(event("d", 100, kind: .messageDelete, sequence: "dl"), to: topic, in: context)
        #expect(Ingest.apply(event("a", 100, sequence: "dl", body: "10%"), to: topic, in: context) == .ignored)
        #expect(Ingest.apply(event("b", 100, sequence: "dl", body: "100%"), to: topic, in: context) == .ignored)
        #expect(try messages().filter { !$0.isHidden }.isEmpty)
    }

    @Test func newerMessageInDeletedSequenceShows() throws {
        Ingest.apply(event("a", 100, sequence: "dl"), to: topic, in: context)
        Ingest.apply(event("d", 110, kind: .messageDelete, sequence: "dl"), to: topic, in: context)
        #expect(Ingest.apply(event("c", 120, sequence: "dl", body: "again"), to: topic, in: context) == .updated)
        #expect(try messages().filter { !$0.isHidden }.map(\.body) == ["again"])
    }

    @Test func keepaliveAndOpenAreIgnored() {
        #expect(Ingest.apply(event("k", 500, kind: .keepalive), to: topic, in: context) == .ignored)
        #expect(Ingest.apply(event("o", 500, kind: .open), to: topic, in: context) == .ignored)
        #expect(topic.cursor == 0)
    }

    @Test func pruneKeepsNewestAndSaved() throws {
        for i in 1...10 {
            Ingest.apply(event("m\(i)", i), to: topic, in: context)
        }
        try messages().first { $0.messageID == "m1" }?.isSaved = true
        Ingest.prune(topicID: topic.id, keep: 3, in: context)
        let left = try messages().filter { !$0.isHidden }.map(\.messageID)
        #expect(left == ["m1", "m8", "m9", "m10"])
        #expect(try messages().count == 10)
        #expect(try messages().filter(\.isHidden).allSatisfy(\.isRead))
    }

    @Test func pruneIgnoresDeletedMessages() throws {
        for i in 1...6 {
            Ingest.apply(event("m\(i)", i), to: topic, in: context)
        }
        try messages().first { $0.messageID == "m6" }?.isHidden = true
        Ingest.prune(topicID: topic.id, keep: 5, in: context)
        #expect(try messages().filter { !$0.isHidden }.count == 5)
    }

    @Test func purgeRemovesOnlyOldHiddenMessages() throws {
        for i in 1...10 {
            Ingest.apply(event("m\(i)", i), to: topic, in: context)
        }
        Ingest.prune(topicID: topic.id, keep: 3, in: context)
        Ingest.purgeHidden(keep: 3, in: context)
        #expect(try messages().map(\.messageID) == ["m5", "m6", "m7", "m8", "m9", "m10"])
    }

    @Test func messagesAreIsolatedPerTopic() throws {
        let other = Topic(serverID: topic.serverID, name: "other")
        context.insert(other)
        Ingest.apply(event("same", 100), to: topic, in: context)
        #expect(Ingest.apply(event("same", 100), to: other, in: context) == .inserted)
        #expect(try messages().count == 2)
    }
}
