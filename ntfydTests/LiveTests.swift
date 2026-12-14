import Foundation
import SwiftData
import Testing
@testable import ntfyd

enum LiveEnv {
    static var server: URL? {
        ProcessInfo.processInfo.environment["NTFYD_LIVE_SERVER"].flatMap(Endpoint.normalize)
    }

    static var user: String { ProcessInfo.processInfo.environment["NTFYD_LIVE_USER"] ?? "" }
    static var password: String { ProcessInfo.processInfo.environment["NTFYD_LIVE_PASSWORD"] ?? "" }
}

@MainActor
@Suite(.serialized, .enabled(if: LiveEnv.server != nil))
struct LiveTests {
    static var server: URL? { LiveEnv.server }
    static var user: String { LiveEnv.user }
    static var password: String { LiveEnv.password }

    private static func randomTopic() -> String {
        "ntfyd-test-" + UUID().uuidString.prefix(12).lowercased()
    }

    private func waitFor(_ timeout: Duration = .seconds(15), _ condition: () throws -> Bool) async throws -> Bool {
        let clock = ContinuousClock()
        let deadline = clock.now + timeout
        while clock.now < deadline {
            if try condition() { return true }
            try await Task.sleep(for: .milliseconds(200))
        }
        return try condition()
    }

    @Test(.enabled(if: !LiveEnv.user.isEmpty)) func probeIssuesTokenAndReadsAccount() async throws {
        let probe = ServerProbe(base: Self.server!, auth: .basic, username: Self.user, password: Self.password, token: "", label: "ntfyd tests")
        let result = try await probe.run()
        #expect(result.auth == .token)
        #expect(result.secret?.hasPrefix("tk_") == true)
        #expect(result.account == Self.user)
    }

    @Test(.enabled(if: !LiveEnv.user.isEmpty)) func probeRejectsWrongPassword() async throws {
        let probe = ServerProbe(base: Self.server!, auth: .basic, username: Self.user, password: "wrong-password", token: "", label: "ntfyd tests")
        await #expect(throws: ProbeError.self) { try await probe.run() }
    }

    @Test func probeRejectsBadToken() async throws {
        let probe = ServerProbe(base: Self.server!, auth: .token, username: "", password: "", token: "tk_000000000000000000000000000ab", label: "")
        await #expect(throws: ProbeError.self) { try await probe.run() }
    }

    @Test func streamReceivesCatchesUpAndAppliesSequences() async throws {
        let base = Self.server!
        let container = AppStore.makeContainer(inMemory: true)
        let hub = ConnectionHub(container: container)
        let library = Library(container: container, hub: hub)
        var credentials = Credentials.none
        var server: Server
        if Self.user.isEmpty {
            server = try library.addServer(name: "live", base: base, auth: .none, username: "", secret: nil)
        } else {
            let result = try await ServerProbe(base: base, auth: .basic, username: Self.user, password: Self.password, token: "", label: "ntfyd tests").run()
            server = try library.addServer(name: "live", base: base, auth: result.auth, username: result.username, secret: result.secret)
            credentials = Library.credentials(for: server)
        }
        defer { library.removeServer(server.id) }
        let name = Self.randomTopic()
        _ = try await NtfyClient.publish(base: base, topic: name, message: "before subscribe", credentials: credentials)
        let topic = try library.addTopic(serverID: server.id, name: name, displayName: "", glyph: Topic.defaultGlyph, history: "all")
        let context = container.mainContext
        let topicID = topic.id
        func stored() throws -> [StoredMessage] {
            try context.fetch(FetchDescriptor<StoredMessage>(predicate: #Predicate { $0.topicID == topicID && !$0.isHidden }, sortBy: [SortDescriptor(\.time)]))
        }

        #expect(try await waitFor { try stored().contains { $0.body == "before subscribe" } })
        #expect(try await waitFor { hub.state(for: server.id).isConnected })

        _ = try await NtfyClient.publish(base: base, topic: name, message: "live one", title: "Hello", credentials: credentials)
        #expect(try await waitFor { try stored().contains { $0.body == "live one" && $0.title == "Hello" && !$0.isRead } })

        hub.stop(server.id)
        _ = try await NtfyClient.publish(base: base, topic: name, message: "while offline", credentials: credentials)
        hub.restart(server.id)
        #expect(try await waitFor { try stored().contains { $0.body == "while offline" && !$0.isRead } })

        _ = try await NtfyClient.publish(base: base, topic: name, message: "10%", sequenceID: "dl", credentials: credentials)
        #expect(try await waitFor { try stored().contains { $0.body == "10%" } })
        _ = try await NtfyClient.publish(base: base, topic: name, message: "100%", sequenceID: "dl", credentials: credentials)
        #expect(try await waitFor { try stored().contains { $0.body == "100%" } })
        #expect(try stored().filter { $0.sequenceID == "dl" }.count == 1)

        var clear = NtfyClient.request(Endpoint.topic(base: base, name).appending(path: "dl").appending(path: "clear"), method: "PUT", credentials: credentials)
        clear.httpBody = Data()
        _ = try await NtfyClient.send(clear)
        #expect(try await waitFor { try stored().first { $0.sequenceID == "dl" }?.isRead == true })

        let delete = NtfyClient.request(Endpoint.topic(base: base, name).appending(path: "dl"), method: "DELETE", credentials: credentials)
        _ = try await NtfyClient.send(delete)
        #expect(try await waitFor { try !stored().contains { $0.sequenceID == "dl" } })

        let count = try stored().count
        hub.restart(server.id)
        #expect(try await waitFor { hub.state(for: server.id).isConnected })
        try await Task.sleep(for: .seconds(1))
        #expect(try stored().count == count)
        hub.stopAll()
    }
}
