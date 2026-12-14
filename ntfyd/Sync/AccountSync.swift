import Foundation
import SwiftData

struct SyncPlan: Equatable {
    struct Add: Equatable {
        var topic: String
        var displayName: String
    }

    var add: [Add] = []
    var remove: [String] = []
    var push: [String] = []
    var rename: [String: String] = [:]
    var reservations: [String: String] = [:]
}

struct LocalTopic: Equatable {
    var name: String
    var displayName: String
    var fromAccount: Bool
}

enum Reservation {
    static let options: [(value: String, title: String)] = [
        ("read-only", "Only I can publish"),
        ("deny-all", "Private"),
    ]

    static func title(_ everyone: String) -> String {
        switch everyone {
        case "read-only": "Only you can publish"
        case "deny-all": "Private to you"
        case "write-only": "Others can publish, only you can read"
        case "read-write": "Reserved, open to everyone"
        default: "Reserved"
        }
    }
}

enum AccountSync {
    static func sameBase(_ a: String, _ b: String) -> Bool {
        guard let left = Endpoint.normalize(a), let right = Endpoint.normalize(b) else { return false }
        return left.absoluteString.lowercased() == right.absoluteString.lowercased()
    }

    static func plan(account: NtfyAccount, base: String, local: [LocalTopic], pushLocal: Bool) -> SyncPlan {
        var plan = SyncPlan()
        let remote = (account.subscriptions ?? []).filter { sameBase($0.baseURL, base) && Endpoint.isValidTopic($0.topic) }
        let remoteNames = Set(remote.map(\.topic))
        let localByName = Dictionary(local.map { ($0.name, $0) }, uniquingKeysWith: { first, _ in first })
        var seen = Set<String>()
        for subscription in remote where seen.insert(subscription.topic).inserted {
            let name = subscription.displayName ?? ""
            if let existing = localByName[subscription.topic] {
                if !name.isEmpty && existing.displayName != name { plan.rename[subscription.topic] = name }
            } else {
                plan.add.append(.init(topic: subscription.topic, displayName: name))
            }
        }
        for topic in local where !remoteNames.contains(topic.name) {
            if topic.fromAccount {
                plan.remove.append(topic.name)
            } else if pushLocal {
                plan.push.append(topic.name)
            }
        }
        for reservation in account.reservations ?? [] {
            plan.reservations[reservation.topic] = reservation.everyone
        }
        return plan
    }
}

@MainActor
final class AccountSyncer {
    private let container: ModelContainer
    private let hub: ConnectionHub
    private var running: Set<UUID> = []
    private var again: Set<UUID> = []

    init(container: ModelContainer, hub: ConnectionHub) {
        self.container = container
        self.hub = hub
    }

    private var context: ModelContext { container.mainContext }

    func syncAll() async {
        let servers = (try? context.fetch(FetchDescriptor<Server>())) ?? []
        for server in servers where server.auth != .none {
            await sync(server.id)
        }
    }

    func sync(_ id: UUID) async {
        guard running.insert(id).inserted else {
            again.insert(id)
            return
        }
        defer { running.remove(id) }
        repeat {
            again.remove(id)
            await run(id)
        } while again.contains(id)
    }

    private func server(_ id: UUID) -> Server? {
        var descriptor = FetchDescriptor<Server>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        return try? context.fetch(descriptor).first
    }

    private func topics(_ serverID: UUID) -> [Topic] {
        (try? context.fetch(FetchDescriptor<Topic>(predicate: #Predicate { $0.serverID == serverID }, sortBy: [SortDescriptor(\.order)]))) ?? []
    }

    private func run(_ id: UUID) async {
        guard let server = server(id), server.auth != .none, let base = try? Endpoint.server(server.baseURL) else { return }
        let credentials = Library.credentials(for: server)
        let wasSyncTopic = server.syncTopic
        do {
            if let config = try? await NtfyClient.config(base: base) {
                server.reservationsEnabled = config.enableReservations == true
            }
            let account = try await NtfyClient.account(base: base, credentials: credentials)
            server.role = account.role ?? ""
            server.syncTopic = server.syncSubscriptions ? (account.syncTopic ?? "") : ""
            let current = topics(id)
            let plan = AccountSync.plan(
                account: account,
                base: server.baseURL,
                local: current.map { LocalTopic(name: $0.name, displayName: $0.displayName, fromAccount: $0.fromAccount) },
                pushLocal: server.syncSubscriptions
            )
            if server.syncSubscriptions {
                var order = current.count
                for add in plan.add {
                    let topic = Topic(serverID: id, name: add.topic, displayName: add.displayName, history: "12h", order: order)
                    topic.fromAccount = true
                    context.insert(topic)
                    order += 1
                }
                for name in plan.remove {
                    if let topic = current.first(where: { $0.name == name }) {
                        let topicID = topic.id
                        try? context.delete(model: StoredMessage.self, where: #Predicate { $0.topicID == topicID })
                        context.delete(topic)
                    }
                }
                for (name, display) in plan.rename {
                    current.first { $0.name == name }?.displayName = display
                }
                for name in plan.push {
                    guard let topic = current.first(where: { $0.name == name }) else { continue }
                    try await NtfyClient.addSubscription(base: base, topic: name, displayName: topic.displayName, credentials: credentials)
                    topic.fromAccount = true
                }
            }
            for topic in topics(id) {
                topic.reservation = plan.reservations[topic.name] ?? ""
            }
            server.syncError = ""
            try? context.save()
            if !plan.add.isEmpty || !plan.remove.isEmpty || server.syncTopic != wasSyncTopic {
                hub.restart(id)
            }
        } catch {
            server.syncError = error.localizedDescription
            try? context.save()
        }
    }

    func subscribed(_ topic: Topic) async {
        guard let server = server(topic.serverID), server.syncSubscriptions, let base = try? Endpoint.server(server.baseURL) else { return }
        do {
            try await NtfyClient.addSubscription(base: base, topic: topic.name, displayName: topic.displayName, credentials: Library.credentials(for: server))
            topic.fromAccount = true
            try? context.save()
        } catch {
            server.syncError = error.localizedDescription
        }
    }

    func renamed(_ topic: Topic) async {
        guard let server = server(topic.serverID), server.syncSubscriptions, topic.fromAccount, let base = try? Endpoint.server(server.baseURL) else { return }
        do {
            try await NtfyClient.renameSubscription(base: base, topic: topic.name, displayName: topic.displayName, credentials: Library.credentials(for: server))
        } catch {
            server.syncError = error.localizedDescription
        }
    }

    func unsubscribed(serverID: UUID, name: String) async {
        guard let server = server(serverID), server.syncSubscriptions, let base = try? Endpoint.server(server.baseURL) else { return }
        do {
            try await NtfyClient.removeSubscription(base: base, topic: name, credentials: Library.credentials(for: server))
        } catch {
            server.syncError = error.localizedDescription
        }
    }

    func reserve(_ topic: Topic, everyone: String?) async throws {
        guard let server = server(topic.serverID), let base = try? Endpoint.server(server.baseURL) else { throw ClientError.invalidURL }
        let credentials = Library.credentials(for: server)
        if let everyone {
            try await NtfyClient.reserve(base: base, topic: topic.name, everyone: everyone, credentials: credentials)
            topic.reservation = everyone
        } else {
            try await NtfyClient.unreserve(base: base, topic: topic.name, credentials: credentials)
            topic.reservation = ""
        }
        try? context.save()
    }

    func markedRead(_ messages: [StoredMessage]) {
        let servers = Dictionary(((try? context.fetch(FetchDescriptor<Server>())) ?? []).map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let topics = Dictionary(((try? context.fetch(FetchDescriptor<Topic>())) ?? []).map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var jobs: [(UUID, URL, Credentials, String, String)] = []
        for message in messages.prefix(50) {
            guard let server = servers[message.serverID], server.syncRead, let topic = topics[message.topicID], let base = try? Endpoint.server(server.baseURL) else { continue }
            jobs.append((server.id, base, Library.credentials(for: server), topic.name, message.sequenceID))
        }
        guard !jobs.isEmpty else { return }
        Task {
            for (serverID, base, credentials, topic, sequence) in jobs {
                do {
                    try await NtfyClient.clear(base: base, topic: topic, sequence: sequence, credentials: credentials)
                } catch let error as ClientError {
                    readSyncFailed(serverID, error)
                    if error.statusCode == 429 || error.isAuthFailure || error.statusCode == 404 { return }
                } catch {
                    return
                }
            }
        }
    }

    private func readSyncFailed(_ serverID: UUID, _ error: ClientError) {
        guard let server = server(serverID) else { return }
        switch error.statusCode {
        case 401, 403:
            server.syncRead = false
            server.syncError = "Read sync stopped: no write access to this topic."
        case 404:
            server.syncRead = false
            server.syncError = "Read sync stopped: the server needs ntfy 2.16 or newer."
        case 429:
            server.syncError = "Read sync rate limited by the server."
        default:
            server.syncError = "Read sync failed: \(error.localizedDescription)"
        }
        try? context.save()
    }
}
