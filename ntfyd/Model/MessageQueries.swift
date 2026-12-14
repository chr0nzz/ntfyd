import AppKit
import Foundation

struct DaySection<Item>: Identifiable {
    var title: String
    var items: [Item]

    var id: String { title }
}

enum DayGroup {
    static func title(for date: Date, now: Date = .now, calendar: Calendar = .current) -> String {
        if calendar.isDate(date, inSameDayAs: now) { return "Today" }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now), calendar.isDate(date, inSameDayAs: yesterday) {
            return "Yesterday"
        }
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: date), to: calendar.startOfDay(for: now)).day ?? 0
        var style = Date.FormatStyle(date: .omitted, time: .omitted, locale: calendar.locale ?? .current, calendar: calendar, timeZone: calendar.timeZone)
        if days > 0 && days < 7 {
            style = style.weekday(.wide)
        } else {
            style = style.month(.abbreviated).day().year()
        }
        return date.formatted(style)
    }

    static func sections<Item>(_ items: [Item], date: (Item) -> Date, now: Date = .now, calendar: Calendar = .current) -> [DaySection<Item>] {
        var result: [DaySection<Item>] = []
        for item in items {
            let title = title(for: date(item), now: now, calendar: calendar)
            if result.last?.title == title {
                result[result.count - 1].items.append(item)
            } else {
                result.append(DaySection(title: title, items: [item]))
            }
        }
        return result
    }
}

enum MessageFilter {
    static func matches(title: String, body: String, tags: [String], topic: String?, query: String) -> Bool {
        let needle = query.trimmingCharacters(in: .whitespaces)
        guard !needle.isEmpty else { return true }
        return title.localizedStandardContains(needle)
            || body.localizedStandardContains(needle)
            || tags.contains { $0.localizedStandardContains(needle) }
            || (topic?.localizedStandardContains(needle) ?? false)
    }
}

enum SafeURL {
    static let blocked: Set<String> = ["file", "javascript", "data"]

    static func open(_ text: String?) -> URL? {
        guard
            let text = text?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty,
            let url = URL(string: text),
            let scheme = url.scheme?.lowercased(),
            !blocked.contains(scheme)
        else { return nil }
        if scheme == "http" || scheme == "https" {
            guard let host = url.host(), !host.isEmpty else { return nil }
        }
        return url
    }

    static func web(_ text: String?) -> URL? {
        guard let url = open(text), let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" else { return nil }
        return url
    }
}

@MainActor
enum Clipboard {
    static func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    static func text(of message: StoredMessage) -> String {
        message.title.isEmpty ? message.body : "\(message.title)\n\n\(message.body)"
    }
}

enum PriorityName {
    static func name(_ priority: Int) -> String {
        switch priority {
        case 1: "min"
        case 2: "low"
        case 4: "high"
        case 5: "urgent"
        default: "default"
        }
    }
}
