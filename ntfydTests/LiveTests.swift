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
        let account = try await NtfyClient.account(base: Self.server!, credentials: .token(result.secret ?? ""))
        let issued = try #require(account.tokens?.first { $0.token == result.secret })
        #expect((issued.expires ?? 0) > Int(Date().timeIntervalSince1970) + 9 * 365 * 86400)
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

    private func credentials(base: URL) async throws -> Credentials {
        guard !Self.user.isEmpty else { return .none }
        let result = try await ServerProbe(base: base, auth: .basic, username: Self.user, password: Self.password, token: "", label: "ntfyd tests").run()
        return result.secret.map(Credentials.token) ?? .none
    }

    @Test func httpActionPublishes() async throws {
        let base = Self.server!
        let credentials = try await credentials(base: base)
        let name = Self.randomTopic()
        var headers = ["Title": "From action"]
        if let authorization = credentials.authorization { headers["Authorization"] = authorization }
        let action = NtfyAction(action: "http", label: "Send", url: Endpoint.topic(base: base, name).absoluteString, method: nil, headers: headers, body: "action body", value: nil, clear: true)
        try await ActionRunner.run(action)
        var found = false
        for _ in 0..<20 where !found {
            let events = try await NtfyClient.poll(base: base, topic: name, since: "all", credentials: credentials)
            found = events.contains { $0.message == "action body" && $0.title == "From action" }
            if !found { try await Task.sleep(for: .milliseconds(500)) }
        }
        #expect(found)
    }

    @Test func attachmentRoundTrip() async throws {
        let base = Self.server!
        let credentials = try await credentials(base: base)
        let name = Self.randomTopic()
        let payload = Data((0..<4096).map { UInt8($0 % 251) })
        var upload = NtfyClient.request(Endpoint.topic(base: base, name), method: "PUT", credentials: credentials)
        upload.setValue("../report final.bin", forHTTPHeaderField: "Filename")
        upload.httpBody = payload
        let event = try NtfyClient.decode(NtfyEvent.self, from: await NtfyClient.send(upload))
        let attachment = try #require(event.attachment)
        #expect(attachment.size == payload.count)
        let url = try #require(SafeURL.web(attachment.url))
        #expect(try await AttachmentLoader.data(url) == payload)
        await #expect(throws: ClientError.self) { try await AttachmentLoader.data(url, limit: 100) }
        let dir = FileManager.default.temporaryDirectory.appending(path: "ntfyd-live-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let first = try await AttachmentLoader.save(attachment, to: dir)
        let second = try await AttachmentLoader.save(attachment, to: dir)
        #expect(first.deletingLastPathComponent().standardizedFileURL == dir.standardizedFileURL)
        #expect(first.lastPathComponent != second.lastPathComponent)
        #expect(try Data(contentsOf: second) == payload)
    }

    @Test func ownMessagesArriveRead() async throws {
        let base = Self.server!
        let container = AppStore.makeContainer(inMemory: true)
        let hub = ConnectionHub(container: container)
        let library = Library(container: container, hub: hub)
        let server: Server
        if Self.user.isEmpty {
            server = try library.addServer(name: "live", base: base, auth: .none, username: "", secret: nil)
        } else {
            let result = try await ServerProbe(base: base, auth: .basic, username: Self.user, password: Self.password, token: "", label: "ntfyd tests").run()
            server = try library.addServer(name: "live", base: base, auth: result.auth, username: result.username, secret: result.secret)
        }
        defer { library.removeServer(server.id) }
        let topic = try library.addTopic(serverID: server.id, name: Self.randomTopic(), displayName: "", glyph: Topic.defaultGlyph, history: "none")
        let topicID = topic.id
        let context = container.mainContext
        func stored() throws -> [StoredMessage] {
            try context.fetch(FetchDescriptor<StoredMessage>(predicate: #Predicate { $0.topicID == topicID }))
        }
        #expect(try await waitFor { hub.state(for: server.id).isConnected })
        try await library.publish(topicID: topicID, message: "from me")
        #expect(try await waitFor { try stored().contains { $0.body == "from me" && $0.isRead } })
        _ = try await NtfyClient.publish(base: base, topic: topic.name, message: "from elsewhere", credentials: Library.credentials(for: server))
        #expect(try await waitFor { try stored().contains { $0.body == "from elsewhere" && !$0.isRead } })
        hub.stopAll()
    }

    private func makeLibrary() async throws -> (Library, ConnectionHub, Server) {
        let base = Self.server!
        let container = AppStore.makeContainer(inMemory: true)
        let hub = ConnectionHub(container: container)
        let library = Library(container: container, hub: hub)
        let server: Server
        if Self.user.isEmpty {
            server = try library.addServer(name: "live", base: base, auth: .none, username: "", secret: nil)
        } else {
            let result = try await ServerProbe(base: base, auth: .basic, username: Self.user, password: Self.password, token: "", label: "ntfyd tests").run()
            server = try library.addServer(name: "live", base: base, auth: result.auth, username: result.username, secret: result.secret)
        }
        return (library, hub, server)
    }

    private func pollUntil(_ base: URL, _ topic: String, _ credentials: Credentials, scheduled: Bool = false, _ match: (NtfyEvent) -> Bool) async throws -> NtfyEvent? {
        for _ in 0..<20 {
            var url = Endpoint.subscribe(base: base, topics: [topic], since: "all", poll: true)
            if scheduled { url.append(queryItems: [URLQueryItem(name: "scheduled", value: "1")]) }
            let data = try await NtfyClient.send(NtfyClient.request(url, credentials: credentials))
            let events = data.split(separator: UInt8(ascii: "\n")).compactMap { try? JSONDecoder().decode(NtfyEvent.self, from: Data($0)) }
            if let found = events.first(where: match) { return found }
            try await Task.sleep(for: .milliseconds(500))
        }
        return nil
    }

    @Test func composeJsonWithEverything() async throws {
        let (library, hub, server) = try await makeLibrary()
        defer { library.removeServer(server.id); hub.stopAll() }
        let topic = try library.addTopic(serverID: server.id, name: Self.randomTopic(), displayName: "", glyph: Topic.defaultGlyph, history: "none")
        hub.stopAll()
        var draft = PublishDraft(topic: "")
        draft.title = "Café ☕ reboot"
        draft.message = "At **11 PM**"
        draft.markdown = true
        draft.priority = 5
        draft.tags = "warning,router"
        draft.click = "https://status.example.com"
        draft.attachURL = "https://ntfy.sh/static/img/ntfy.png"
        draft.actions = [DraftAction(kind: .view, label: "Status", url: "https://status.example.com"), DraftAction(kind: .copy, label: "Copy", value: "42")]
        let sent = try await library.publish(draft, topicID: topic.id)
        let credentials = Library.credentials(for: server)
        let event = try #require(try await pollUntil(Self.server!, topic.name, credentials) { $0.id == sent.id })
        #expect(event.title == "Café ☕ reboot")
        #expect(event.priority == 5)
        #expect(event.tags == ["warning", "router"])
        #expect(event.click == "https://status.example.com")
        #expect(event.contentType == "text/markdown")
        #expect(event.attachment?.url == "https://ntfy.sh/static/img/ntfy.png")
        #expect(event.actions?.map(\.label) == ["Status", "Copy"])
        #expect(event.actions?.last?.value == "42")
    }

    @Test func composeScheduled() async throws {
        let (library, hub, server) = try await makeLibrary()
        defer { library.removeServer(server.id); hub.stopAll() }
        let topic = try library.addTopic(serverID: server.id, name: Self.randomTopic(), displayName: "", glyph: Topic.defaultGlyph, history: "none")
        hub.stopAll()
        var draft = PublishDraft(topic: "")
        draft.message = "later"
        draft.delivery = .after("1h")
        let sent = try await library.publish(draft, topicID: topic.id)
        let credentials = Library.credentials(for: server)
        #expect(sent.time > Int(Date().timeIntervalSince1970) + 3000)
        #expect(try await pollUntil(Self.server!, topic.name, credentials, scheduled: true) { $0.id == sent.id } != nil)
    }

    @Test func composeFileUploadArrivesReadAsOwn() async throws {
        let (library, hub, server) = try await makeLibrary()
        defer { library.removeServer(server.id); hub.stopAll() }
        let topic = try library.addTopic(serverID: server.id, name: Self.randomTopic(), displayName: "", glyph: Topic.defaultGlyph, history: "none")
        let topicID = topic.id
        #expect(try await waitFor { hub.state(for: server.id).isConnected })
        let dir = FileManager.default.temporaryDirectory.appending(path: "ntfyd-up-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appending(path: "notes ü.txt")
        let payload = Data("hello attachment".utf8)
        try payload.write(to: file)
        var draft = PublishDraft(topic: "")
        draft.file = file
        draft.title = "Ünïcode title"
        draft.message = "line one\nline two"
        let sent = try await library.publish(draft, topicID: topicID)
        #expect(sent.title == "Ünïcode title")
        #expect(sent.message == "line one\nline two")
        #expect(sent.attachment?.name == "notes ü.txt")
        let url = try #require(SafeURL.web(sent.attachment?.url))
        #expect(try await AttachmentLoader.data(url) == payload)
        let context = library.container.mainContext
        #expect(try await waitFor {
            try context.fetch(FetchDescriptor<StoredMessage>(predicate: #Predicate { $0.topicID == topicID })).contains { $0.messageID == sent.id && $0.isRead }
        })
    }

    @Test(.enabled(if: !LiveEnv.user.isEmpty)) func accountSyncRoundTrip() async throws {
        let base = Self.server!
        let container = AppStore.makeContainer(inMemory: true)
        let hub = ConnectionHub(container: container)
        let syncer = AccountSyncer(container: container, hub: hub)
        let library = Library(container: container, hub: hub, syncer: syncer)
        hub.onAccountEvent = { id in Task { await syncer.sync(id) } }
        let result = try await ServerProbe(base: base, auth: .basic, username: Self.user, password: Self.password, token: "", label: "ntfyd tests").run()
        let credentials = Credentials.token(result.secret ?? "")
        let context = container.mainContext
        func remote() async throws -> NtfyAccount { try await NtfyClient.account(base: base, credentials: credentials) }
        func names(_ serverID: UUID) throws -> [String] {
            try context.fetch(FetchDescriptor<Topic>(predicate: #Predicate { $0.serverID == serverID })).map(\.name)
        }
        for stale in (try await remote().subscriptions ?? []) where stale.topic.hasPrefix("ntfyd-test-") {
            try await NtfyClient.removeSubscription(base: base, topic: stale.topic, credentials: credentials)
        }

        let first = Self.randomTopic()
        try await NtfyClient.addSubscription(base: base, topic: first, displayName: "Remote One", credentials: credentials)
        let server = try library.addServer(name: "live", base: base, auth: result.auth, username: result.username, secret: result.secret, syncSubscriptions: true)
        let serverID = server.id
        defer { hub.stopAll(); library.removeServer(serverID) }
        await syncer.sync(serverID)
        #expect(server.syncError == "")
        #expect(server.reservationsEnabled)
        #expect(!server.syncTopic.isEmpty)
        let imported = try #require(try context.fetch(FetchDescriptor<Topic>(predicate: #Predicate { $0.serverID == serverID })).first { $0.name == first })
        #expect(imported.displayName == "Remote One")
        #expect(imported.fromAccount)

        let local = try library.addTopic(serverID: serverID, name: Self.randomTopic(), displayName: "Local", glyph: Topic.defaultGlyph, history: "none")
        let localName = local.name
        var pushed = false
        for _ in 0..<30 where !pushed {
            pushed = try await remote().subscriptions?.contains { $0.topic == localName } ?? false
            if !pushed { try await Task.sleep(for: .milliseconds(300)) }
        }
        #expect(pushed)

        #expect(try await waitFor { hub.state(for: serverID).isConnected })
        let third = Self.randomTopic()
        try await NtfyClient.addSubscription(base: base, topic: third, displayName: nil, credentials: credentials)
        #expect(try await waitFor { try names(serverID).contains(third) })
        try await NtfyClient.removeSubscription(base: base, topic: first, credentials: credentials)
        #expect(try await waitFor { try !names(serverID).contains(first) })

        library.removeTopic(local.id)
        var removed = false
        for _ in 0..<30 where !removed {
            removed = try await !(remote().subscriptions?.contains { $0.topic == localName } ?? false)
            if !removed { try await Task.sleep(for: .milliseconds(300)) }
        }
        #expect(removed)

        let thirdTopic = try #require(try context.fetch(FetchDescriptor<Topic>(predicate: #Predicate { $0.serverID == serverID })).first { $0.name == third })
        try await syncer.reserve(thirdTopic, everyone: "deny-all")
        #expect(try await remote().reservations?.contains { $0.topic == third && $0.everyone == "deny-all" } == true)
        #expect(thirdTopic.reservation == "deny-all")

        library.setSyncRead(server, true)
        #expect(try await waitFor { hub.state(for: serverID).isConnected })
        let thirdID = thirdTopic.id
        _ = try await NtfyClient.publish(base: base, topic: third, message: "read me elsewhere", credentials: credentials)
        #expect(try await waitFor {
            try context.fetch(FetchDescriptor<StoredMessage>(predicate: #Predicate { $0.topicID == thirdID })).contains { $0.body == "read me elsewhere" && !$0.isRead }
        })
        let message = try #require(try context.fetch(FetchDescriptor<StoredMessage>(predicate: #Predicate { $0.topicID == thirdID })).first { $0.body == "read me elsewhere" })
        let sequence = message.sequenceID
        library.setRead(message, true)
        var cleared = false
        for _ in 0..<30 where !cleared {
            let events = try await NtfyClient.poll(base: base, topic: third, since: "all", credentials: credentials)
            cleared = events.contains { $0.event == .messageClear && $0.sequence == sequence }
            if !cleared { try await Task.sleep(for: .milliseconds(300)) }
        }
        #expect(cleared)
        #expect(server.syncError == "")

        try await syncer.reserve(thirdTopic, everyone: nil)
        #expect(try await remote().reservations?.contains { $0.topic == third } != true)
        try await NtfyClient.removeSubscription(base: base, topic: third, credentials: credentials)
    }

    @Test(.enabled(if: !LiveEnv.user.isEmpty)) func signOutRevokesOnlyIssuedTokens() async throws {
        let base = Self.server!
        let container = AppStore.makeContainer(inMemory: true)
        let library = Library(container: container, hub: ConnectionHub(container: container))
        let issued = try await ServerProbe(base: base, auth: .basic, username: Self.user, password: Self.password, token: "", label: "ntfyd tests").run()
        #expect(issued.issued)
        let server = try library.addServer(name: "live", base: base, auth: issued.auth, username: issued.username, secret: issued.secret)
        server.issuedToken = issued.issued
        defer { library.removeServer(server.id) }
        let issuedToken = try #require(issued.secret)
        _ = try await NtfyClient.account(base: base, credentials: .token(issuedToken))
        await library.signOut(server)
        await #expect(throws: ClientError.self) { try await NtfyClient.account(base: base, credentials: .token(issuedToken)) }

        let pasted = try await NtfyClient.issueToken(base: base, username: Self.user, password: Self.password, label: "pasted by hand")
        let manual = try await ServerProbe(base: base, auth: .token, username: "", password: "", token: pasted, label: "").run()
        #expect(!manual.issued)
        try library.signIn(server, manual)
        await library.signOut(server)
        let account = try await NtfyClient.account(base: base, credentials: .token(pasted))
        #expect(account.username == Self.user)
        try await NtfyClient.revokeToken(base: base, token: pasted)
    }

    @Test(.enabled(if: !LiveEnv.user.isEmpty)) func editedDisplayNameSyncsToAccount() async throws {
        let base = Self.server!
        let container = AppStore.makeContainer(inMemory: true)
        let hub = ConnectionHub(container: container)
        let syncer = AccountSyncer(container: container, hub: hub)
        let library = Library(container: container, hub: hub, syncer: syncer)
        let result = try await ServerProbe(base: base, auth: .basic, username: Self.user, password: Self.password, token: "", label: "ntfyd tests").run()
        let credentials = Credentials.token(result.secret ?? "")
        let server = try library.addServer(name: "live", base: base, auth: result.auth, username: result.username, secret: result.secret, syncSubscriptions: true)
        defer { hub.stopAll(); library.removeServer(server.id) }
        let topic = try library.addTopic(serverID: server.id, name: Self.randomTopic(), displayName: "", glyph: Topic.defaultGlyph, history: "none")
        let name = topic.name
        func remoteName() async throws -> String?? {
            try await NtfyClient.account(base: base, credentials: credentials).subscriptions?.first { $0.topic == name }.map(\.displayName)
        }
        var pushed = false
        for _ in 0..<30 where !pushed {
            pushed = try await remoteName() != nil
            if !pushed { try await Task.sleep(for: .milliseconds(300)) }
        }
        #expect(pushed)
        library.updateTopic(topic, displayName: "Renamed here", glyph: "bell", minPriority: 3)
        var renamed = false
        for _ in 0..<30 where !renamed {
            renamed = try await remoteName() == .some("Renamed here")
            if !renamed { try await Task.sleep(for: .milliseconds(300)) }
        }
        #expect(renamed)
        try await NtfyClient.removeSubscription(base: base, topic: name, credentials: credentials)
    }
}
