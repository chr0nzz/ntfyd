import AppKit
import Foundation
import Network
import SwiftData

@MainActor
@Observable
final class ConnectionHub {
    enum State: Equatable {
        case idle
        case connecting
        case connected(since: Date)
        case waiting(retryAt: Date, reason: String)
        case failed(String)

        var isConnected: Bool {
            if case .connected = self { return true }
            return false
        }

        var problem: String? {
            switch self {
            case let .waiting(_, reason), let .failed(reason): reason
            default: nil
            }
        }
    }

    private(set) var states: [UUID: State] = [:]
    var onIngest: ((StoredMessage?, Ingest.Outcome, Bool) -> Void)?
    var onAccountEvent: ((UUID) -> Void)?

    @ObservationIgnored private let container: ModelContainer
    @ObservationIgnored private var tasks: [UUID: Task<Void, Never>] = [:]
    @ObservationIgnored private var observers: [Task<Void, Never>] = []
    @ObservationIgnored private var monitor: NWPathMonitor?
    @ObservationIgnored private var online = true
    @ObservationIgnored private var asleep = false
    @ObservationIgnored private var ownPending: [OwnMessage] = []
    @ObservationIgnored private var ownIDs: [String] = []

    func expectOwn(id: String) {
        guard !id.isEmpty, !ownIDs.contains(id) else { return }
        ownIDs.append(id)
        if ownIDs.count > 200 { ownIDs.removeFirst(ownIDs.count - 200) }
    }

    struct OwnMessage {
        var topicID: UUID
        var message: String
        var title: String
        var at: Date
    }

    func expectOwn(topicID: UUID, message: String, title: String, now: Date = .now) {
        ownPending.append(OwnMessage(topicID: topicID, message: message, title: title, at: now))
    }

    func consumeOwn(_ event: NtfyEvent, topicID: UUID, now: Date = .now) -> Bool {
        ownPending.removeAll { now.timeIntervalSince($0.at) > 60 }
        if let index = ownIDs.firstIndex(of: event.id) {
            ownIDs.remove(at: index)
            if let pending = ownPending.firstIndex(where: { $0.topicID == topicID && $0.message == (event.message ?? "") && $0.title == (event.title ?? "") }) {
                ownPending.remove(at: pending)
            }
            return true
        }
        guard let index = ownPending.firstIndex(where: {
            $0.topicID == topicID && $0.message == (event.message ?? "") && $0.title == (event.title ?? "")
        }) else { return false }
        ownPending.remove(at: index)
        if !event.id.isEmpty { ownIDs.append(event.id) }
        return true
    }

    static let keepDefault = 500

    static var keep: Int {
        UserDefaults.standard.object(forKey: Prefs.keepMessages) as? Int ?? keepDefault
    }

    init(container: ModelContainer) {
        self.container = container
    }

    private var context: ModelContext { container.mainContext }

    func state(for id: UUID) -> State {
        states[id] ?? .idle
    }

    func startAll() {
        guard !asleep else { return }
        for server in (try? context.fetch(FetchDescriptor<Server>())) ?? [] {
            if tasks[server.id] == nil { start(server.id) }
        }
    }

    func stopAll() {
        for id in Array(tasks.keys) { stop(id) }
    }

    func restart(_ id: UUID) {
        stop(id)
        start(id)
    }

    func restartAll() {
        stopAll()
        startAll()
    }

    func stop(_ id: UUID) {
        tasks[id]?.cancel()
        tasks[id] = nil
        states[id] = nil
    }

    private func start(_ id: UUID) {
        guard !asleep else { return }
        tasks[id] = Task { [weak self] in
            await self?.run(id)
        }
    }

    func observeSystem() {
        let center = NSWorkspace.shared.notificationCenter
        observers.append(Task { [weak self] in
            for await _ in center.notifications(named: NSWorkspace.willSleepNotification).map({ _ in () }) {
                self?.asleep = true
                self?.stopAll()
            }
        })
        observers.append(Task { [weak self] in
            for await _ in center.notifications(named: NSWorkspace.didWakeNotification).map({ _ in () }) {
                self?.asleep = false
                try? await Task.sleep(for: .seconds(2))
                self?.startAll()
            }
        })
        let monitor = NWPathMonitor()
        monitor.pathUpdateHandler = { [weak self] path in
            let satisfied = path.status == .satisfied
            Task { @MainActor in
                self?.networkChanged(satisfied)
            }
        }
        monitor.start(queue: DispatchQueue(label: "dev.xyzlab.ntfyd.path"))
        self.monitor = monitor
    }

    private func networkChanged(_ satisfied: Bool) {
        defer { online = satisfied }
        if satisfied && !online {
            restartAll()
        }
    }

    private func run(_ id: UUID) async {
        var attempt = 0
        while !Task.isCancelled {
            guard let server = server(id) else {
                states[id] = nil
                return
            }
            let topics = topics(for: id)
            let syncTopic = server.syncSubscriptions && Endpoint.isValidTopic(server.syncTopic) && !topics.contains(where: { $0.name == server.syncTopic }) ? server.syncTopic : ""
            guard !topics.isEmpty || !syncTopic.isEmpty else {
                states[id] = .idle
                return
            }
            guard let base = try? Endpoint.server(server.baseURL) else {
                states[id] = .failed((Endpoint.normalize(server.baseURL) == nil ? ClientError.invalidURL : ClientError.insecure).localizedDescription)
                return
            }
            let credentials = Library.credentials(for: server)
            let names = Dictionary(topics.map { ($0.name, $0.id) }, uniquingKeysWith: { first, _ in first })
            let connectAt = Int(Date().timeIntervalSince1970)
            var liveFrom = Dictionary(topics.map { ($0.id, $0.cursor > 0 ? $0.cursor : connectAt - 5) }, uniquingKeysWith: { first, _ in first })
            states[id] = .connecting
            do {
                for topic in topics where topic.cursor == 0 {
                    try await backfill(topic: topic.id, base: base, credentials: credentials)
                    liveFrom[topic.id] = self.topic(topic.id)?.cursor ?? connectAt
                }
                try Task.checkCancellation()
                let since = Since.stream(cursors: self.topics(for: id).map(\.cursor))
                let streamTopics = topics.map(\.name) + (syncTopic.isEmpty ? [] : [syncTopic])
                let url = Endpoint.subscribe(base: base, topics: streamTopics, since: since)
                for try await event in NtfyClient.stream(NtfyClient.request(url, credentials: credentials)) {
                    if event.event == .open {
                        states[id] = .connected(since: .now)
                        attempt = 0
                        if server.auth != .none { onAccountEvent?(id) }
                        continue
                    }
                    if !syncTopic.isEmpty && event.topic == syncTopic {
                        if event.event == .message && event.time >= connectAt - 5 { onAccountEvent?(id) }
                        continue
                    }
                    guard let topicID = names[event.topic], let topic = topic(topicID) else { continue }
                    let outcome = Ingest.apply(event, to: topic, in: context)
                    guard outcome != .ignored else { continue }
                    let own = event.event == .message && consumeOwn(event, topicID: topicID)
                    let live = event.time >= (liveFrom[topicID] ?? connectAt) && !own
                    finish(outcome: outcome, event: event, topic: topic, live: live)
                }
            } catch is CancellationError {
                return
            } catch {
                if Task.isCancelled { return }
                attempt += 1
                let client = error as? ClientError
                let reason = client?.localizedDescription ?? error.localizedDescription
                let delay = client?.isAuthFailure == true ? Backoff.authRetry : Backoff.delay(attempt: attempt)
                let seconds = Double(delay.components.seconds) + Double(delay.components.attoseconds) / 1e18
                states[id] = .waiting(retryAt: Date(timeIntervalSinceNow: seconds), reason: reason)
                do {
                    try await Task.sleep(for: delay)
                } catch {
                    return
                }
            }
        }
    }

    private func backfill(topic id: UUID, base: URL, credentials: Credentials) async throws {
        guard let topic = topic(id) else { return }
        let floor = Int(Date().timeIntervalSince1970) - 60
        guard let since = Since.backfill(topic.history) else {
            topic.cursor = floor
            return
        }
        let events = try await NtfyClient.poll(base: base, topic: topic.name, since: since, credentials: credentials)
        guard let fresh = self.topic(id) else { return }
        for event in events {
            let outcome = Ingest.apply(event, to: fresh, in: context)
            if outcome != .ignored {
                finish(outcome: outcome, event: event, topic: fresh, live: false)
            }
        }
        if fresh.cursor == 0 { fresh.cursor = floor }
        save(pruning: fresh.id)
    }

    private func finish(outcome: Ingest.Outcome, event: NtfyEvent, topic: Topic, live: Bool) {
        if !live, outcome == .inserted || outcome == .updated {
            Ingest.latest(sequence: event.sequence, topicID: topic.id, in: context)?.isRead = true
        }
        save(pruning: topic.id)
        let stored = Ingest.latest(sequence: event.sequence, topicID: topic.id, in: context)
        onIngest?(stored, outcome, live)
    }

    private func save(pruning topicID: UUID) {
        Ingest.prune(topicID: topicID, keep: Self.keep, in: context)
        try? context.save()
    }

    private func server(_ id: UUID) -> Server? {
        var descriptor = FetchDescriptor<Server>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        return try? context.fetch(descriptor).first
    }

    private func topic(_ id: UUID) -> Topic? {
        var descriptor = FetchDescriptor<Topic>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        return try? context.fetch(descriptor).first
    }

    private func topics(for serverID: UUID) -> [Topic] {
        let descriptor = FetchDescriptor<Topic>(predicate: #Predicate { $0.serverID == serverID }, sortBy: [SortDescriptor(\.order), SortDescriptor(\.createdAt)])
        return (try? context.fetch(descriptor)) ?? []
    }
}
