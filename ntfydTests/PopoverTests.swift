import AppKit
import Foundation
import SwiftData
import SwiftUI
import Testing
@testable import ntfyd

@MainActor
@Suite(.serialized)
struct PopoverTests {
    let app = AppModel()
    let window: NSWindow

    init() throws {
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 360, height: 600), styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.alphaValue = 0
        let server = Server(name: "Demo", baseURL: "https://ntfy.example.com", auth: .none)
        app.container.mainContext.insert(server)
        for name in ["busy", "quiet"] {
            app.container.mainContext.insert(Topic(serverID: server.id, name: name))
        }
        try app.container.mainContext.save()
    }

    private func topic(_ name: String) throws -> Topic {
        try #require(try app.container.mainContext.fetch(FetchDescriptor<Topic>(predicate: #Predicate { $0.name == name })).first)
    }

    private func receive(_ range: ClosedRange<Int>, on topic: Topic, keep: Int = 500) throws {
        for i in range {
            let event = try JSONDecoder().decode(NtfyEvent.self, from: Data(#"{"id":"\#(topic.name)\#(i)","time":\#(1_700_000_000 + i),"event":"message","topic":"\#(topic.name)","message":"m\#(i)"}"#.utf8))
            Ingest.apply(event, to: topic, in: app.container.mainContext)
            Ingest.prune(topicID: topic.id, keep: keep, in: app.container.mainContext)
            try app.container.mainContext.save()
        }
    }

    private func settle() async throws {
        try await Task.sleep(for: .milliseconds(300))
    }

    private func open() async throws {
        if window.contentView is NSHostingView<AnyView> == false {
            window.contentView = NSHostingView(rootView: AnyView(MenuBarContent().environment(app).modelContainer(app.container)))
        }
        _ = window.contentView?.acceptsFirstResponder
        window.orderFrontRegardless()
        window.contentView?.layoutSubtreeIfNeeded()
        try await settle()
    }

    private func close() async throws {
        window.orderOut(nil)
        try await settle()
    }

    @Test func opensAfterOldMessagesArePruned() async throws {
        let busy = try topic("busy")
        try receive(1...20, on: busy, keep: 20)
        try await open()
        try await close()
        try receive(21...40, on: busy, keep: 20)
        try await open()
        #expect(app.library.unreadCount() == 20)
        try await close()
    }

    @Test func opensRightAfterPruning() async throws {
        let busy = try topic("busy")
        try receive(1...20, on: busy, keep: 20)
        try await open()
        window.orderOut(nil)
        try receive(21...40, on: busy, keep: 20)
        try await open()
        try await close()
    }

    @Test func opensAfterUnsubscribing() async throws {
        try receive(1...5, on: try topic("busy"))
        try receive(1...5, on: try topic("quiet"))
        try await open()
        try await close()
        app.library.removeTopic(try topic("busy").id)
        try await open()
        #expect(app.library.unreadCount() == 5)
        try await close()
    }

    @Test func opensAfterRemovingTheServer() async throws {
        let busy = try topic("busy")
        try receive(1...5, on: busy)
        try await open()
        try await close()
        app.library.removeServer(busy.serverID)
        try await open()
        #expect(app.library.unreadCount() == 0)
        try await close()
    }
}
