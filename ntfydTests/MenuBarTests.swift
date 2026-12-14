import Foundation
import Testing
@testable import ntfyd

struct MuteTests {
    var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Toronto")!
        calendar.locale = Locale(identifier: "en_US")
        return calendar
    }

    var now: Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 13, hour: 18, minute: 42))!
    }

    @Test func durations() {
        #expect(MuteOption.hour.until(now: now, calendar: calendar) == now.addingTimeInterval(3600))
        #expect(MuteOption.eightHours.until(now: now, calendar: calendar) == now.addingTimeInterval(28800))
        #expect(MuteOption.forever.until(now: now, calendar: calendar) == .distantFuture)
    }

    @Test func tomorrowMorning() {
        let until = MuteOption.tomorrow.until(now: now, calendar: calendar)
        #expect(until == calendar.date(from: DateComponents(year: 2026, month: 12, day: 14, hour: 8)))
        let lateNight = calendar.date(from: DateComponents(year: 2026, month: 12, day: 13, hour: 23, minute: 59))!
        #expect(MuteOption.tomorrow.until(now: lateNight, calendar: calendar) == until)
    }

    @Test func descriptions() {
        #expect(MuteOption.describe(.distantFuture, now: now, calendar: calendar) == "Muted")
        #expect(MuteOption.describe(now.addingTimeInterval(3600), now: now, calendar: calendar).hasPrefix("Muted until "))
    }
}

@MainActor
struct OwnMessageTests {
    let hub = ConnectionHub(container: AppStore.makeContainer(inMemory: true))
    let topic = UUID()

    private func event(_ message: String, title: String? = nil) -> NtfyEvent {
        NtfyEvent(id: UUID().uuidString, time: 1, topic: "t", title: title, message: message)
    }

    @Test func matchesOnceByTopicMessageAndTitle() {
        hub.expectOwn(topicID: topic, message: "hi", title: "")
        #expect(!hub.consumeOwn(event("hi"), topicID: UUID()))
        #expect(!hub.consumeOwn(event("hi", title: "T"), topicID: topic))
        #expect(hub.consumeOwn(event("hi"), topicID: topic))
        #expect(!hub.consumeOwn(event("hi"), topicID: topic))
    }

    @Test func expiresAfterAMinute() {
        let start = Date(timeIntervalSince1970: 1000)
        hub.expectOwn(topicID: topic, message: "hi", title: "", now: start)
        #expect(!hub.consumeOwn(event("hi"), topicID: topic, now: start.addingTimeInterval(61)))
    }

    @Test func duplicatesNeedTwoExpectations() {
        hub.expectOwn(topicID: topic, message: "same", title: "")
        hub.expectOwn(topicID: topic, message: "same", title: "")
        #expect(hub.consumeOwn(event("same"), topicID: topic))
        #expect(hub.consumeOwn(event("same"), topicID: topic))
        #expect(!hub.consumeOwn(event("same"), topicID: topic))
    }
}

@MainActor
struct RecentTopicTests {
    @Test func newestMessageFirstThenAddedOrder() {
        let server = UUID()
        let a = Topic(serverID: server, name: "a")
        let b = Topic(serverID: server, name: "b")
        let c = Topic(serverID: server, name: "c")
        let d = Topic(serverID: server, name: "d")
        b.lastMessageAt = Date(timeIntervalSince1970: 100)
        d.lastMessageAt = Date(timeIntervalSince1970: 200)
        #expect(Topic.byRecent([a, b, c, d]).map(\.name) == ["d", "b", "a", "c"])
    }
}

@MainActor
struct TopicCountTests {
    @Test func countsUnreadAndUrgentPerTopic() {
        let a = Topic(serverID: UUID(), name: "a")
        let b = Topic(serverID: UUID(), name: "b")
        let messages = [
            StoredMessage(event: NtfyEvent(id: "1", time: 1, topic: "a", message: "x"), topic: a),
            StoredMessage(event: NtfyEvent(id: "2", time: 2, topic: "a", message: "y"), topic: a),
            StoredMessage(event: NtfyEvent(id: "3", time: 3, topic: "b", message: "z"), topic: b)
        ]
        messages[2].priority = 5
        let counts = TopicCounts(messages)
        #expect(counts.unread[a.id] == 2)
        #expect(counts.unread[b.id] == 1)
        #expect(counts.total == 3)
        #expect(counts.urgent == [b.id])
        #expect(counts.anyUrgent)
    }
}
