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
        }
    }

    func useNtfySh() {
        let base = URL(string: "https://ntfy.sh")!
        let existing = (try? container.mainContext.fetch(FetchDescriptor<Server>()))?.first { $0.baseURL == base.absoluteString && $0.auth == .none }
        let server = existing ?? (try? library.addServer(name: "ntfy.sh", base: base, auth: .none, username: "", secret: nil))
        sheet = .subscribe(serverID: server?.id)
    }
}
