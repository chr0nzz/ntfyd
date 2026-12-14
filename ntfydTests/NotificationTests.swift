import Foundation
import Testing
import UserNotifications
@testable import ntfyd

struct NotificationTests {
    let topicID = UUID()

    private func snapshot(title: String = "Build failed", body: String = "pipeline #42", priority: Int = 3, tags: [String] = [], markdown: Bool = false, actions: [NtfyAction] = [], sequence: String = "seq") -> MessageSnapshot {
        MessageSnapshot(key: "k", topicID: topicID, sequence: sequence, title: title, body: body, priority: priority, tags: tags, isMarkdown: markdown, actions: actions, attachment: nil)
    }

    private func action(_ kind: String, _ label: String, url: String? = "https://example.com", value: String? = nil) -> NtfyAction {
        NtfyAction(action: kind, label: label, url: url, method: nil, headers: nil, body: nil, value: value, clear: nil)
    }

    @Test func policy() {
        let now = Date(timeIntervalSince1970: 1000)
        #expect(NotificationPolicy.shouldNotify(priority: 3, minPriority: 1, topicMutedUntil: nil, appMuted: false, enabled: true, now: now))
        #expect(!NotificationPolicy.shouldNotify(priority: 3, minPriority: 4, topicMutedUntil: nil, appMuted: false, enabled: true, now: now))
        #expect(NotificationPolicy.shouldNotify(priority: 4, minPriority: 4, topicMutedUntil: nil, appMuted: false, enabled: true, now: now))
        #expect(!NotificationPolicy.shouldNotify(priority: 5, minPriority: 1, topicMutedUntil: nil, appMuted: true, enabled: true, now: now))
        #expect(!NotificationPolicy.shouldNotify(priority: 5, minPriority: 1, topicMutedUntil: nil, appMuted: false, enabled: false, now: now))
        #expect(!NotificationPolicy.shouldNotify(priority: 5, minPriority: 1, topicMutedUntil: now.addingTimeInterval(1), appMuted: false, enabled: true, now: now))
        #expect(NotificationPolicy.shouldNotify(priority: 5, minPriority: 1, topicMutedUntil: now.addingTimeInterval(-1), appMuted: false, enabled: true, now: now))
        #expect(NotificationPolicy.shouldNotify(priority: 1, minPriority: 0, topicMutedUntil: nil, appMuted: false, enabled: true, now: now))
    }

    @Test func levels() {
        #expect(NotificationPolicy.level(for: 5) == .timeSensitive)
        #expect(NotificationPolicy.level(for: 4) == .active)
        #expect(NotificationPolicy.level(for: 3) == .active)
        #expect(NotificationPolicy.level(for: 2) == .passive)
        #expect(NotificationPolicy.level(for: 1) == .passive)
    }

    @Test func titlesAndSubtitles() {
        let plan = NotificationPolicy.plan(snapshot(tags: ["x", "ci"]), topicTitle: "Deploys", serverName: "ntfy.sh", allowHttp: false)
        #expect(plan.title == "❌ Build failed")
        #expect(plan.subtitle == "ntfy.sh · Deploys")
        #expect(plan.identifier == "\(topicID.uuidString)/seq")
        #expect(plan.thread == topicID.uuidString)
        let untitled = NotificationPolicy.plan(snapshot(title: ""), topicTitle: "Deploys", serverName: nil, allowHttp: false)
        #expect(untitled.title == "Deploys")
        #expect(untitled.subtitle == "")
        let empty = NotificationPolicy.plan(snapshot(body: ""), topicTitle: "Deploys", serverName: nil, allowHttp: false)
        #expect(empty.body == "New message")
    }

    @Test func soundFollowsPriority() {
        #expect(NotificationPolicy.plan(snapshot(priority: 2), topicTitle: "t", serverName: nil, allowHttp: false).sound == false)
        #expect(NotificationPolicy.plan(snapshot(priority: 3), topicTitle: "t", serverName: nil, allowHttp: false).sound)
    }

    @Test func markdownBodyIsPlain() {
        let plan = NotificationPolicy.plan(snapshot(body: "# Done\n**42** tests\n- a\n- b", markdown: true), topicTitle: "t", serverName: nil, allowHttp: false)
        #expect(plan.body == "Done\n42 tests\n• a\n• b")
        let raw = NotificationPolicy.plan(snapshot(body: "**42**"), topicTitle: "t", serverName: nil, allowHttp: false)
        #expect(raw.body == "**42**")
    }

    @Test func actionsKeepIndexesAndRespectHttpSetting() {
        let actions = [action("http", "Retry"), action("broadcast", "Android"), action("view", "Open job"), action("copy", "Copy code", url: nil, value: "1234")]
        let blocked = NotificationPolicy.plan(snapshot(actions: actions), topicTitle: "t", serverName: nil, allowHttp: false)
        #expect(blocked.actions == [PlannedAction(index: 2, title: "Open job"), PlannedAction(index: 3, title: "Copy code")])
        let allowed = NotificationPolicy.plan(snapshot(actions: actions), topicTitle: "t", serverName: nil, allowHttp: true)
        #expect(allowed.actions.map(\.index) == [0, 2, 3])
    }

    @Test func categories() {
        #expect(NotificationPolicy.category(for: []) == "msg")
        let one = NotificationPolicy.category(for: [PlannedAction(index: 0, title: "Open")])
        #expect(one == NotificationPolicy.category(for: [PlannedAction(index: 0, title: "Open")]))
        #expect(one != NotificationPolicy.category(for: [PlannedAction(index: 1, title: "Open")]))
    }
}

@MainActor
struct TopicRuleTests {
    @Test func muteAndMinPriority() {
        let container = AppStore.makeContainer(inMemory: true)
        let library = Library(container: container, hub: ConnectionHub(container: container))
        let topic = Topic(serverID: UUID(), name: "alerts")
        container.mainContext.insert(topic)
        library.setMinPriority(topic, 9)
        #expect(topic.minPriority == 5)
        library.setMinPriority(topic, 0)
        #expect(topic.minPriority == 1)
        library.muteTopic(topic, .hour)
        #expect(topic.isMuted)
        library.muteTopic(topic, nil)
        #expect(!topic.isMuted)
        library.muteTopic(topic, .forever)
        #expect(topic.mutedUntil == .distantFuture)
    }
}
