import Foundation
import SwiftData
import Testing
@testable import ntfyd

@MainActor
struct SettingsTests {
    let container = AppStore.makeContainer(inMemory: true)
    let library: Library

    init() {
        library = Library(container: container, hub: ConnectionHub(container: container))
    }

    @Test func signInStoresSecretAndSignOutForgetsEverything() async throws {
        let server = try library.addServer(name: "Homelab", base: URL(string: "https://ntfy.example.com")!, auth: .none, username: "", secret: nil)
        defer { library.removeServer(server.id) }
        try library.signIn(server, ServerProbe.Result(auth: .token, username: "phil", secret: "tk_test_secret", account: "phil", role: "admin", issued: false))
        #expect(server.auth == .token)
        #expect(server.role == "admin")
        #expect(Keychain.get(server.id) == "tk_test_secret")
        library.setSyncSubscriptions(server, true)
        library.setSyncRead(server, true)
        await library.signOut(server)
        #expect(server.auth == .none)
        #expect(server.username == "")
        #expect(!server.syncSubscriptions && !server.syncRead)
        #expect(Keychain.get(server.id) == nil)
    }

    @Test func syncNeedsSignIn() throws {
        let server = try library.addServer(name: "Open", base: URL(string: "https://ntfy.sh")!, auth: .none, username: "", secret: nil, syncSubscriptions: true)
        defer { library.removeServer(server.id) }
        #expect(!server.syncSubscriptions)
        library.setSyncRead(server, true)
        #expect(!server.syncRead)
    }

    @Test func renameIgnoresBlank() throws {
        let server = try library.addServer(name: "A", base: URL(string: "https://ntfy.sh")!, auth: .none, username: "", secret: nil)
        defer { library.removeServer(server.id) }
        library.rename(server, "  ")
        #expect(server.name == "A")
        library.rename(server, " Home ")
        #expect(server.name == "Home")
    }

    @Test func clearEverythingHidesAll() throws {
        let topic = Topic(serverID: UUID(), name: "t")
        container.mainContext.insert(topic)
        Ingest.apply(NtfyEvent(id: "a", time: 1, topic: "t", message: "a"), to: topic, in: container.mainContext)
        let saved = try #require(Ingest.latest(sequence: "a", topicID: topic.id, in: container.mainContext))
        library.toggleSaved(saved)
        library.clearEverything()
        #expect(saved.isHidden && !saved.isSaved)
    }

    @Test func avatarColorsWrap() {
        #expect(ServerAvatar.color(0) == ServerAvatar.color(ServerAvatar.palette.count))
        #expect(ServerAvatar.color(-1) == ServerAvatar.palette.last)
    }

    @Test func themes() {
        #expect(Theme(rawValue: "dark") == .dark)
        #expect(Theme.allCases.count == 3)
    }

    @Test func updateTopicClampsAndTrims() {
        let topic = Topic(serverID: UUID(), name: "alerts")
        container.mainContext.insert(topic)
        library.updateTopic(topic, displayName: "  Alerts  ", glyph: "bell", minPriority: 9)
        #expect(topic.displayName == "Alerts")
        #expect(topic.glyph == "bell")
        #expect(topic.minPriority == 5)
        library.updateTopic(topic, displayName: "", glyph: "bell", minPriority: 0)
        #expect(topic.title == "alerts")
        #expect(topic.minPriority == 1)
    }
}
