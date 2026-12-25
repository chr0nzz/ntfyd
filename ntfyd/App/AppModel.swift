import AppKit
import Foundation
import SwiftData
import UserNotifications

@MainActor
@Observable
final class AppModel {
    enum Sheet: Identifiable, Equatable {
        case addServer
        case subscribe(serverID: UUID?)
        case compose(topicID: UUID?, text: String)
        case editTopic(UUID)

        var id: String {
            switch self {
            case .addServer: "addServer"
            case let .subscribe(serverID): "subscribe-\(serverID?.uuidString ?? "")"
            case let .compose(topicID, _): "compose-\(topicID?.uuidString ?? "")"
            case let .editTopic(id): "edit-\(id.uuidString)"
            }
        }
    }

    let container: ModelContainer
    let hub: ConnectionHub
    let library: Library
    let notifier: Notifier
    let syncer: AccountSyncer
    var sheet: Sheet?
    @ObservationIgnored var openMain: (() -> Void)?
    @ObservationIgnored var openSettings: (() -> Void)?
    @ObservationIgnored private var statusMenu: StatusMenu?
    @ObservationIgnored private var hotKey: HotKey?

    func updateHotKey() {
        let enabled = UserDefaults.standard.object(forKey: Prefs.hotKey) as? Bool ?? true
        if enabled {
            if hotKey == nil {
                hotKey = HotKey { [weak self] in
                    self?.openMain?()
                    DockPolicy.bringForward()
                }
            }
            hotKey?.register()
        } else {
            hotKey?.unregister()
        }
    }
    var route: Route?
    private(set) var mutedUntil: Date?
    @ObservationIgnored private var unmuteTask: Task<Void, Never>?

    struct Route: Equatable {
        var item: SidebarItem
        var message: String?
    }

    static let mutedKey = "mutedUntil"

    var isMuted: Bool {
        guard let mutedUntil else { return false }
        return mutedUntil > .now
    }

    func mute(_ option: MuteOption) {
        setMuted(until: option.until())
    }

    func unmute() {
        setMuted(until: nil)
    }

    private func setMuted(until date: Date?) {
        unmuteTask?.cancel()
        let active = date.flatMap { $0 > .now ? $0 : nil }
        mutedUntil = active
        if let active {
            UserDefaults.standard.set(active.timeIntervalSince1970, forKey: Self.mutedKey)
            let seconds = active.timeIntervalSinceNow
            if seconds < 60 * 60 * 24 * 30 {
                unmuteTask = Task { [weak self] in
                    try? await Task.sleep(for: .seconds(seconds))
                    guard !Task.isCancelled else { return }
                    self?.setMuted(until: nil)
                }
            }
        } else {
            UserDefaults.standard.removeObject(forKey: Self.mutedKey)
        }
    }

    static var isTesting: Bool {
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    }

    init() {
        let testing = AppModel.isTesting
        container = AppStore.makeContainer(inMemory: testing)
        #if DEBUG
        DemoSeed.apply(to: container.mainContext)
        #endif
        Ingest.purgeHidden(keep: ConnectionHub.keep, in: container.mainContext)
        Ingest.backfillLastMessage(in: container.mainContext)
        hub = ConnectionHub(container: container)
        notifier = Notifier()
        syncer = AccountSyncer(container: container, hub: hub)
        library = Library(container: container, hub: hub, notifier: notifier, syncer: syncer)
        if !testing {
            notifier.start()
            notifier.onResponse = { [weak self] key, action in
                self?.respond(key: key, action: action)
            }
            hub.onIngest = { [weak self] stored, outcome, live in
                self?.ingested(stored, outcome: outcome, live: live)
            }
            if ((try? container.mainContext.fetchCount(FetchDescriptor<Topic>())) ?? 0) > 0 {
                Task { await notifier.requestAuthorization() }
            }
            hub.observeSystem()
            hub.startAll()
            statusMenu = StatusMenu(app: self)
            #if DIRECT
            _ = Updates.controller
            #endif
            updateHotKey()
            Theme.apply(UserDefaults.standard.string(forKey: Prefs.theme))
            hub.onAccountEvent = { [weak self] id in
                guard let self else { return }
                Task { await self.syncer.sync(id) }
            }
            Task { [weak self] in
                while !Task.isCancelled {
                    await self?.syncer.syncAll()
                    try? await Task.sleep(for: .seconds(900))
                }
            }
            let stored = UserDefaults.standard.double(forKey: Self.mutedKey)
            if stored > 0 { setMuted(until: Date(timeIntervalSince1970: stored)) }
        }
    }

    func useNtfySh() {
        let base = URL(string: "https://ntfy.sh")!
        let existing = (try? container.mainContext.fetch(FetchDescriptor<Server>()))?.first { $0.baseURL == base.absoluteString && $0.auth == .none }
        let server = existing ?? (try? library.addServer(name: "ntfy.sh", base: base, auth: .none, username: "", secret: nil))
        sheet = .subscribe(serverID: server?.id)
    }

    private func ingested(_ stored: StoredMessage?, outcome: Ingest.Outcome, live: Bool) {
        guard let stored else { return }
        switch outcome {
        case .inserted, .updated:
            guard live, !stored.isRead, !stored.isHidden else { return }
            notify(stored)
        case .cleared, .deleted:
            notifier.remove([NotificationPolicy.identifier(topicID: stored.topicID, sequence: stored.sequenceID)])
        case .ignored:
            break
        }
    }

    private func notify(_ message: StoredMessage) {
        let context = container.mainContext
        let topicID = message.topicID
        var topicQuery = FetchDescriptor<Topic>(predicate: #Predicate { $0.id == topicID })
        topicQuery.fetchLimit = 1
        guard let topic = try? context.fetch(topicQuery).first else { return }
        let defaults = UserDefaults.standard
        let enabled = defaults.object(forKey: Prefs.banners) as? Bool ?? true
        guard NotificationPolicy.shouldNotify(priority: message.priority, minPriority: topic.minPriority, topicMutedUntil: topic.mutedUntil, appMuted: isMuted, enabled: enabled) else { return }
        let servers = (try? context.fetch(FetchDescriptor<Server>())) ?? []
        let serverName = servers.count > 1 ? servers.first { $0.id == message.serverID }?.name : nil
        let plan = NotificationPolicy.plan(message.snapshot, topicTitle: topic.title, serverName: serverName, allowHttp: defaults.bool(forKey: Prefs.allowHttpActions))
        let attachment = message.attachment
        Task { await notifier.post(plan, attachment: attachment) }
    }

    func respond(key: String, action: String) {
        guard let message = library.message(key: key) else { return }
        switch action {
        case NotificationPolicy.readAction:
            library.setRead(message, true)
        case let id where id.hasPrefix(NotificationPolicy.actionPrefix):
            guard let index = Int(id.dropFirst(NotificationPolicy.actionPrefix.count)), message.actions.indices.contains(index) else { return }
            let ntfyAction = message.actions[index]
            Task { _ = try? await ActionPerformer.perform(ntfyAction, on: message, library: library) }
        case UNNotificationDefaultActionIdentifier:
            route = Route(item: .topic(message.topicID), message: message.key)
            openMain?()
            DockPolicy.bringForward()
        default:
            break
        }
    }
}
