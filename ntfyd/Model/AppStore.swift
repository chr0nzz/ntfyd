import Foundation
import SwiftData

@MainActor
enum AppStore {
    static let schema = Schema([Server.self, Topic.self, StoredMessage.self])

    static func makeContainer(inMemory: Bool) -> ModelContainer {
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: inMemory)
        do {
            return try ModelContainer(for: schema, configurations: configuration)
        } catch {
            fatalError("Could not open the message store: \(error)")
        }
    }
}
