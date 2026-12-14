import Foundation
import SwiftData

@MainActor
struct Library {
    let container: ModelContainer
    let hub: ConnectionHub

    private var context: ModelContext { container.mainContext }

    static func credentials(for server: Server) -> Credentials {
        switch server.auth {
        case .none:
            .none
        case .basic:
            .basic(username: server.username, password: Keychain.get(server.id) ?? "")
        case .token:
            .token(Keychain.get(server.id) ?? "")
        }
    }

    @discardableResult
    func addServer(name: String, base: URL, auth: AuthKind, username: String, secret: String?) throws -> Server {
        let count = (try? context.fetchCount(FetchDescriptor<Server>())) ?? 0
        let server = Server(name: name, baseURL: base.absoluteString, auth: auth, username: username, order: count)
        if let secret, auth != .none {
            try Keychain.set(secret, for: server.id)
        }
        context.insert(server)
        try context.save()
        return server
    }

    func removeServer(_ id: UUID) {
        hub.stop(id)
        try? context.delete(model: StoredMessage.self, where: #Predicate { $0.serverID == id })
        try? context.delete(model: Topic.self, where: #Predicate { $0.serverID == id })
        try? context.delete(model: Server.self, where: #Predicate { $0.id == id })
        Keychain.delete(id)
        try? context.save()
    }

    func hasTopic(_ name: String, serverID: UUID) -> Bool {
        let descriptor = FetchDescriptor<Topic>(predicate: #Predicate { $0.serverID == serverID && $0.name == name })
        return ((try? context.fetchCount(descriptor)) ?? 0) > 0
    }

    @discardableResult
    func addTopic(serverID: UUID, name: String, displayName: String, glyph: String, history: String) throws -> Topic {
        let count = (try? context.fetchCount(FetchDescriptor<Topic>(predicate: #Predicate { $0.serverID == serverID }))) ?? 0
        let topic = Topic(serverID: serverID, name: name, displayName: displayName, glyph: glyph, history: history, order: count)
        context.insert(topic)
        try context.save()
        hub.restart(serverID)
        return topic
    }

    func removeTopic(_ id: UUID) {
        var descriptor = FetchDescriptor<Topic>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        guard let topic = try? context.fetch(descriptor).first else { return }
        let serverID = topic.serverID
        try? context.delete(model: StoredMessage.self, where: #Predicate { $0.topicID == id })
        context.delete(topic)
        try? context.save()
        hub.restart(serverID)
    }

    func message(key: String) -> StoredMessage? {
        var descriptor = FetchDescriptor<StoredMessage>(predicate: #Predicate { $0.key == key && !$0.isHidden })
        descriptor.fetchLimit = 1
        return try? context.fetch(descriptor).first
    }

    func setRead(_ message: StoredMessage, _ read: Bool) {
        guard message.isRead != read else { return }
        message.isRead = read
        try? context.save()
    }

    func toggleRead(_ message: StoredMessage) {
        setRead(message, !message.isRead)
    }

    func toggleSaved(_ message: StoredMessage) {
        message.isSaved.toggle()
        try? context.save()
    }

    func delete(_ message: StoredMessage) {
        message.isHidden = true
        message.isRead = true
        message.isSaved = false
        try? context.save()
    }

    func markAllRead(topicID: UUID) {
        let descriptor = FetchDescriptor<StoredMessage>(predicate: #Predicate { $0.topicID == topicID && !$0.isRead })
        markAllRead((try? context.fetch(descriptor)) ?? [])
    }

    func clearTopic(_ topicID: UUID) {
        let descriptor = FetchDescriptor<StoredMessage>(predicate: #Predicate { $0.topicID == topicID && !$0.isHidden })
        for message in (try? context.fetch(descriptor)) ?? [] {
            message.isHidden = true
            message.isRead = true
            message.isSaved = false
        }
        try? context.save()
    }

    func markAllRead(_ messages: [StoredMessage]) {
        for message in messages where !message.isRead {
            message.isRead = true
        }
        try? context.save()
    }

    func publish(topicID: UUID, message: String, title: String? = nil) async throws {
        var topicQuery = FetchDescriptor<Topic>(predicate: #Predicate { $0.id == topicID })
        topicQuery.fetchLimit = 1
        guard let topic = try? context.fetch(topicQuery).first else { throw ClientError.invalidURL }
        let serverID = topic.serverID
        var serverQuery = FetchDescriptor<Server>(predicate: #Predicate { $0.id == serverID })
        serverQuery.fetchLimit = 1
        guard let server = try? context.fetch(serverQuery).first, let base = Endpoint.normalize(server.baseURL) else { throw ClientError.invalidURL }
        hub.expectOwn(topicID: topic.id, message: message, title: title ?? "")
        _ = try await NtfyClient.publish(base: base, topic: topic.name, message: message, title: title, credentials: Self.credentials(for: server))
    }
}
