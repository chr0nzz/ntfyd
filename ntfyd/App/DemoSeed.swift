#if DEBUG
import Foundation
import SwiftData

enum DemoSeed {
    private struct Seed: Decodable {
        struct SeedServer: Decodable {
            var name: String
            var url: String
            var topics: [SeedTopic]
        }

        struct SeedTopic: Decodable {
            var name: String
            var title: String
            var glyph: String
        }

        var servers: [SeedServer]
    }

    @MainActor
    static func apply(to context: ModelContext) {
        guard
            let data = ProcessInfo.processInfo.environment["NTFYD_DEMO"]?.data(using: .utf8),
            let seed = try? JSONDecoder().decode(Seed.self, from: data),
            ((try? context.fetchCount(FetchDescriptor<Server>())) ?? 0) == 0
        else { return }
        for (serverIndex, entry) in seed.servers.enumerated() {
            let server = Server(name: entry.name, baseURL: entry.url, auth: .none, order: serverIndex)
            context.insert(server)
            for (topicIndex, topic) in entry.topics.enumerated() {
                context.insert(Topic(serverID: server.id, name: topic.name, displayName: topic.title, glyph: topic.glyph, history: "all", order: topicIndex))
            }
        }
        try? context.save()
    }
}
#endif
