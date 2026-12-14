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

    func markRead(_ message: StoredMessage) {
        guard !message.isRead else { return }
        message.isRead = true
        try? context.save()
    }

    func markAllRead(_ messages: [StoredMessage]) {
        for message in messages where !message.isRead {
            message.isRead = true
        }
        try? context.save()
    }
}
