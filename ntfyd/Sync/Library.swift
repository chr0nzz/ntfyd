import Foundation
import SwiftData

@MainActor
struct Library {
    let container: ModelContainer
    let hub: ConnectionHub
    var notifier: Notifier?
    var syncer: AccountSyncer?

    init(container: ModelContainer, hub: ConnectionHub, notifier: Notifier? = nil, syncer: AccountSyncer? = nil) {
        self.container = container
        self.hub = hub
        self.notifier = notifier
        self.syncer = syncer
    }

    private func readOnServer(_ messages: [StoredMessage]) {
        syncer?.markedRead(messages)
    }

    private func dismiss(_ messages: [StoredMessage]) {
        notifier?.remove(messages.map { NotificationPolicy.identifier(topicID: $0.topicID, sequence: $0.sequenceID) })
    }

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
    func addServer(name: String, base: URL, auth: AuthKind, username: String, secret: String?, syncSubscriptions: Bool = false) throws -> Server {
        let count = (try? context.fetchCount(FetchDescriptor<Server>())) ?? 0
        let server = Server(name: name, baseURL: base.absoluteString, auth: auth, username: username, order: count)
        server.syncSubscriptions = syncSubscriptions && auth != .none
        if let secret, auth != .none {
            try Keychain.set(secret, for: server.id)
        }
        context.insert(server)
        try context.save()
        return server
    }

    func removeServer(_ id: UUID) {
        hub.stop(id)
        let topicIDs = (try? context.fetch(FetchDescriptor<Topic>(predicate: #Predicate { $0.serverID == id })))?.map(\.id) ?? []
        notifier?.removeThreads(Set(topicIDs))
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
    func addTopic(serverID: UUID, name: String, displayName: String, glyph: String, history: String, minPriority: Int = 1) throws -> Topic {
        let count = (try? context.fetchCount(FetchDescriptor<Topic>(predicate: #Predicate { $0.serverID == serverID }))) ?? 0
        let topic = Topic(serverID: serverID, name: name, displayName: displayName, glyph: glyph, history: history, order: count)
        topic.minPriority = min(max(minPriority, 1), 5)
        context.insert(topic)
        try context.save()
        hub.restart(serverID)
        if let syncer {
            Task { await syncer.subscribed(topic) }
        }
        return topic
    }

    func removeTopic(_ id: UUID) {
        var descriptor = FetchDescriptor<Topic>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        guard let topic = try? context.fetch(descriptor).first else { return }
        let serverID = topic.serverID
        let name = topic.name
        if let syncer {
            Task { await syncer.unsubscribed(serverID: serverID, name: name) }
        }
        notifier?.removeThreads([id])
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
        if read {
            dismiss([message])
            readOnServer([message])
        }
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
        dismiss([message])
    }

    func unreadCount() -> Int {
        (try? context.fetchCount(FetchDescriptor<StoredMessage>(predicate: #Predicate { !$0.isRead && !$0.isHidden }))) ?? 0
    }

    func markEverythingRead() {
        markAllRead((try? context.fetch(FetchDescriptor<StoredMessage>(predicate: #Predicate { !$0.isRead && !$0.isHidden }))) ?? [])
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
        notifier?.removeThreads([topicID])
    }

    func setMinPriority(_ topic: Topic, _ priority: Int) {
        topic.minPriority = min(max(priority, 1), 5)
        try? context.save()
    }

    func muteTopic(_ topic: Topic, _ option: MuteOption?) {
        topic.mutedUntil = option?.until()
        try? context.save()
    }

    func markAllRead(_ messages: [StoredMessage]) {
        let changed = messages.filter { !$0.isRead }
        for message in changed {
            message.isRead = true
        }
        try? context.save()
        dismiss(changed)
        readOnServer(changed)
    }

    func publish(topicID: UUID, message: String, title: String? = nil) async throws {
        var draft = PublishDraft(topic: "")
        draft.message = message
        draft.title = title ?? ""
        try await publish(draft, topicID: topicID)
    }

    func target(_ topicID: UUID) throws -> (topic: Topic, server: Server, base: URL) {
        var topicQuery = FetchDescriptor<Topic>(predicate: #Predicate { $0.id == topicID })
        topicQuery.fetchLimit = 1
        guard let topic = try? context.fetch(topicQuery).first else { throw DraftError.topic }
        let serverID = topic.serverID
        var serverQuery = FetchDescriptor<Server>(predicate: #Predicate { $0.id == serverID })
        serverQuery.fetchLimit = 1
        guard let server = try? context.fetch(serverQuery).first else { throw DraftError.topic }
        return (topic, server, try Endpoint.server(server.baseURL))
    }

    @discardableResult
    func publish(_ input: PublishDraft, topicID: UUID) async throws -> NtfyEvent {
        let (topic, server, base) = try target(topicID)
        var draft = input
        draft.topic = topic.name
        try PublishRequest.validate(draft)
        let credentials = Self.credentials(for: server)
        let own = draft.delivery == .now
        if own {
            hub.expectOwn(topicID: topic.id, message: draft.expectedMessage, title: draft.title)
        }
        let data: Data
        if let file = draft.file {
            let scoped = file.startAccessingSecurityScopedResource()
            defer { if scoped { file.stopAccessingSecurityScopedResource() } }
            data = try await NtfyClient.upload(PublishRequest.uploadRequest(draft, base: base, credentials: credentials), file: file)
        } else {
            data = try await NtfyClient.send(PublishRequest.jsonRequest(draft, base: base, credentials: credentials))
        }
        let event = try NtfyClient.decode(NtfyEvent.self, from: data)
        if own { hub.expectOwn(id: event.id) }
        return event
    }

    func setSyncSubscriptions(_ server: Server, _ on: Bool) {
        server.syncSubscriptions = on && server.auth != .none
        if !on { server.syncTopic = "" }
        try? context.save()
        let id = server.id
        if let syncer, on {
            Task { await syncer.sync(id) }
        } else {
            hub.restart(id)
        }
    }

    func setSyncRead(_ server: Server, _ on: Bool) {
        server.syncRead = on && server.auth != .none
        if on { server.syncError = "" }
        try? context.save()
    }

    func rename(_ server: Server, _ name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return }
        server.name = trimmed
        try? context.save()
    }

    func signIn(_ server: Server, _ result: ServerProbe.Result) throws {
        if let secret = result.secret, result.auth != .none {
            try Keychain.set(secret, for: server.id)
        } else {
            Keychain.delete(server.id)
        }
        server.auth = result.auth
        server.username = result.username
        server.role = result.role
        server.issuedToken = result.issued
        server.syncError = ""
        try context.save()
        hub.restart(server.id)
    }

    func signOut(_ server: Server) async {
        if server.auth == .token, server.issuedToken, let token = Keychain.get(server.id), let base = try? Endpoint.server(server.baseURL) {
            try? await NtfyClient.revokeToken(base: base, token: token)
        }
        Keychain.delete(server.id)
        server.auth = .none
        server.username = ""
        server.role = ""
        server.issuedToken = false
        server.syncSubscriptions = false
        server.syncRead = false
        server.syncTopic = ""
        server.syncError = ""
        try? context.save()
        hub.restart(server.id)
    }

    func clearEverything() {
        let all = (try? context.fetch(FetchDescriptor<StoredMessage>(predicate: #Predicate { !$0.isHidden }))) ?? []
        for message in all {
            message.isHidden = true
            message.isRead = true
            message.isSaved = false
        }
        try? context.save()
        notifier?.removeThreads(Set(all.map(\.topicID)))
    }

    func updateTopic(_ topic: Topic, displayName: String, glyph: String, minPriority: Int) {
        let name = displayName.trimmingCharacters(in: .whitespaces)
        let renamed = name != topic.displayName
        topic.displayName = name
        topic.glyph = glyph
        topic.minPriority = min(max(minPriority, 1), 5)
        try? context.save()
        if renamed, let syncer {
            Task { await syncer.renamed(topic) }
        }
    }
}
