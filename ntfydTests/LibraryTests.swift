import Foundation
import SwiftData
import Testing
@testable import ntfyd

@MainActor
struct LibraryTests {
    let container = AppStore.makeContainer(inMemory: true)
    let library: Library
    let topic: Topic

    init() {
        library = Library(container: container, hub: ConnectionHub(container: container))
        topic = Topic(serverID: UUID(), name: "alerts")
        container.mainContext.insert(topic)
    }

    private var context: ModelContext { container.mainContext }

    @discardableResult
    private func add(_ id: String, _ time: Int) -> StoredMessage {
        Ingest.apply(NtfyEvent(id: id, time: time, topic: "alerts", message: id), to: topic, in: context)
        return Ingest.latest(sequence: id, topicID: topic.id, in: context)!
    }

    @Test func deleteHidesUnsavesAndSurvivesReplay() {
        let message = add("a", 100)
        library.toggleSaved(message)
        library.delete(message)
        #expect(message.isHidden && message.isRead && !message.isSaved)
        #expect(library.message(key: message.key) == nil)
        #expect(Ingest.apply(NtfyEvent(id: "a", time: 100, topic: "alerts", message: "a"), to: topic, in: context) == .ignored)
        #expect(message.isHidden)
    }

    @Test func toggles() {
        let message = add("a", 100)
        library.toggleRead(message)
        #expect(message.isRead)
        library.toggleRead(message)
        #expect(!message.isRead)
        library.setRead(message, true)
        #expect(message.isRead)
        library.toggleSaved(message)
        #expect(message.isSaved)
        #expect(library.message(key: message.key) === message)
    }

    @Test func clearAndMarkAllReadAreScopedToTopic() throws {
        let other = Topic(serverID: topic.serverID, name: "other")
        context.insert(other)
        add("a", 100)
        add("b", 101)
        Ingest.apply(NtfyEvent(id: "c", time: 102, topic: "other", message: "c"), to: other, in: context)
        library.markAllRead(topicID: topic.id)
        let all = try context.fetch(FetchDescriptor<StoredMessage>())
        #expect(all.filter { $0.topicID == topic.id }.allSatisfy { $0.isRead })
        #expect(all.first { $0.topicID == other.id }?.isRead == false)
        library.clearTopic(topic.id)
        #expect(all.filter { $0.topicID == topic.id }.allSatisfy { $0.isHidden })
        #expect(all.first { $0.topicID == other.id }?.isHidden == false)
    }

    @Test func markEverythingRead() {
        add("a", 100)
        add("b", 101)
        #expect(library.unreadCount() == 2)
        library.markEverythingRead()
        #expect(library.unreadCount() == 0)
    }
}
