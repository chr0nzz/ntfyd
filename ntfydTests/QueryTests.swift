import Foundation
import Testing
@testable import ntfyd

struct QueryTests {
    var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Toronto")!
        calendar.locale = Locale(identifier: "en_US")
        return calendar
    }

    var now: Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 13, hour: 18, minute: 40))!
    }

    private func date(_ day: Int, _ hour: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour))!
    }

    @Test func dayTitles() {
        #expect(DayGroup.title(for: date(13, 0), now: now, calendar: calendar) == "Today")
        #expect(DayGroup.title(for: date(12, 23), now: now, calendar: calendar) == "Yesterday")
        #expect(DayGroup.title(for: date(10), now: now, calendar: calendar) == "Thursday")
        #expect(DayGroup.title(for: date(1), now: now, calendar: calendar) == "Dec 1, 2026")
    }

    @Test func sectionsKeepOrder() {
        let dates = [date(13, 9), date(13, 8), date(12), date(10), date(10, 1)]
        let sections = DayGroup.sections(dates, date: { $0 }, now: now, calendar: calendar)
        #expect(sections.map(\.title) == ["Today", "Yesterday", "Thursday"])
        #expect(sections.map(\.items.count) == [2, 1, 2])
    }

    @Test func filter() {
        #expect(MessageFilter.matches(title: "Disk almost full", body: "", tags: [], topic: "alerts", query: ""))
        #expect(MessageFilter.matches(title: "Disk almost full", body: "", tags: [], topic: nil, query: "DISK"))
        #expect(MessageFilter.matches(title: "", body: "pipeline failed", tags: [], topic: nil, query: "pipe"))
        #expect(MessageFilter.matches(title: "", body: "", tags: ["gatekeeper"], topic: nil, query: "gate"))
        #expect(MessageFilter.matches(title: "", body: "", tags: [], topic: "doorbell", query: "door"))
        #expect(MessageFilter.matches(title: "Café", body: "", tags: [], topic: nil, query: "cafe"))
        #expect(!MessageFilter.matches(title: "a", body: "b", tags: ["c"], topic: "d", query: "zzz"))
    }

    @Test func safeURLs() {
        #expect(SafeURL.open("https://ci.example.com/42") != nil)
        #expect(SafeURL.open("mailto:a@example.com") != nil)
        #expect(SafeURL.open("geo:0,0") != nil)
        #expect(SafeURL.open("file:///etc/passwd") == nil)
        #expect(SafeURL.open("javascript:alert(1)") == nil)
        #expect(SafeURL.open("https://") == nil)
        #expect(SafeURL.open("") == nil)
        #expect(SafeURL.open("no scheme") == nil)
        #expect(SafeURL.web("mailto:a@example.com") == nil)
        #expect(SafeURL.web("http://10.0.0.5:8080/x") != nil)
    }

    @Test func priorityNames() {
        #expect(PriorityName.name(5) == "urgent")
        #expect(PriorityName.name(3) == "default")
        #expect(PriorityName.name(1) == "min")
    }
}
