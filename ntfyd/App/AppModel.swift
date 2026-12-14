import Foundation
import SwiftData

@MainActor
@Observable
final class AppModel {
    enum Sheet: Identifiable, Equatable {
        case addServer
        case subscribe(serverID: UUID?)

        var id: String {
            switch self {
            case .addServer: "addServer"
            case let .subscribe(serverID): "subscribe-\(serverID?.uuidString ?? "")"
            }
        }
    }

    let container: ModelContainer
    let hub: ConnectionHub
    let library: Library
    var sheet: Sheet?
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
        hub = ConnectionHub(container: container)
        library = Library(container: container, hub: hub)
        if !testing {
            hub.observeSystem()
            hub.startAll()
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
}
