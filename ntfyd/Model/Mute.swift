import Foundation

enum MuteOption: String, CaseIterable, Identifiable {
    case hour, eightHours, tomorrow, forever

    var id: Self { self }

    var title: String {
        switch self {
        case .hour: "For 1 Hour"
        case .eightHours: "For 8 Hours"
        case .tomorrow: "Until Tomorrow Morning"
        case .forever: "Until I Turn It Back On"
        }
    }

    func until(now: Date = .now, calendar: Calendar = .current) -> Date {
        switch self {
        case .hour:
            return now.addingTimeInterval(3600)
        case .eightHours:
            return now.addingTimeInterval(8 * 3600)
        case .tomorrow:
            let start = calendar.startOfDay(for: now)
            let next = calendar.date(byAdding: .day, value: 1, to: start) ?? now
            return calendar.date(bySettingHour: 8, minute: 0, second: 0, of: next) ?? next
        case .forever:
            return .distantFuture
        }
    }

    static func describe(_ until: Date, now: Date = .now, calendar: Calendar = .current) -> String {
        if until >= .distantFuture.addingTimeInterval(-86400) { return "Muted" }
        if calendar.isDate(until, inSameDayAs: now) {
            return "Muted until " + until.formatted(date: .omitted, time: .shortened)
        }
        return "Muted until " + until.formatted(.dateTime.weekday(.abbreviated).hour().minute())
    }
}
