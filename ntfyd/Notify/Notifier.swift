import AppKit
import Foundation
import UserNotifications

@MainActor
@Observable
final class Notifier: NSObject, UNUserNotificationCenterDelegate {
    private(set) var status: UNAuthorizationStatus = .notDetermined
    var onResponse: ((String, String) -> Void)?

    @ObservationIgnored private var categories: [String: UNNotificationCategory] = [:]
    @ObservationIgnored private var categoryOrder: [String] = []
    @ObservationIgnored private var started = false

    private var center: UNUserNotificationCenter { .current() }

    func start() {
        guard !started else { return }
        started = true
        center.delegate = self
        register(NotificationPolicy.baseCategory, actions: [])
        Task { await refreshStatus() }
    }

    func refreshStatus() async {
        status = await center.notificationSettings().authorizationStatus
    }

    func requestAuthorization() async {
        guard started else { return }
        _ = try? await center.requestAuthorization(options: [.alert, .sound])
        await refreshStatus()
    }

    func post(_ plan: NotificationPlan, attachment: NtfyAttachment?) async {
        guard started else { return }
        let content = UNMutableNotificationContent()
        content.title = plan.title
        content.subtitle = plan.subtitle
        content.body = plan.body
        content.threadIdentifier = plan.thread
        content.interruptionLevel = plan.level
        content.sound = plan.sound ? .default : nil
        content.categoryIdentifier = plan.category
        content.userInfo = ["key": plan.key]
        content.relevanceScore = plan.level == .timeSensitive ? 1 : 0.5
        register(plan.category, actions: plan.actions)
        if let attachment, let file = await Self.notificationImage(attachment) {
            if let item = try? UNNotificationAttachment(identifier: "image", url: file) {
                content.attachments = [item]
            }
        }
        let request = UNNotificationRequest(identifier: plan.identifier, content: content, trigger: nil)
        try? await center.add(request)
    }

    func remove(_ identifiers: [String]) {
        guard started, !identifiers.isEmpty else { return }
        center.removeDeliveredNotifications(withIdentifiers: identifiers)
    }

    func removeThreads(_ topicIDs: Set<UUID>) {
        guard started, !topicIDs.isEmpty else { return }
        let threads = Set(topicIDs.map(\.uuidString))
        Task {
            let delivered = await center.deliveredNotifications()
            let ids = delivered.filter { threads.contains($0.request.content.threadIdentifier) }.map(\.request.identifier)
            center.removeDeliveredNotifications(withIdentifiers: ids)
        }
    }

    private func register(_ id: String, actions: [PlannedAction]) {
        guard categories[id] == nil else { return }
        var items = actions.map {
            UNNotificationAction(identifier: NotificationPolicy.actionPrefix + String($0.index), title: $0.title, options: [])
        }
        items.append(UNNotificationAction(identifier: NotificationPolicy.readAction, title: "Mark as Read", options: []))
        categories[id] = UNNotificationCategory(identifier: id, actions: items, intentIdentifiers: [], options: [])
        categoryOrder.append(id)
        while categoryOrder.count > 64 {
            let oldest = categoryOrder.removeFirst()
            if oldest != NotificationPolicy.baseCategory { categories[oldest] = nil }
        }
        center.setNotificationCategories(Set(categories.values))
    }

    private nonisolated static func notificationImage(_ attachment: NtfyAttachment) async -> URL? {
        guard
            AttachmentLoader.isImage(attachment),
            !AttachmentLoader.isExpired(attachment),
            (attachment.size ?? 0) <= 10 * 1024 * 1024,
            let url = SafeURL.web(attachment.url),
            let data = try? await AttachmentLoader.data(url, limit: 10 * 1024 * 1024)
        else { return nil }
        var ext = (attachment.name as NSString).pathExtension.lowercased()
        if !AttachmentLoader.imageExtensions.contains(ext) {
            ext = attachment.type?.split(separator: "/").last.map(String.init) ?? "png"
        }
        let dir = FileManager.default.temporaryDirectory.appending(path: "notify", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let file = dir.appending(path: UUID().uuidString + "." + ext)
        do {
            try data.write(to: file)
            return file
        } catch {
            return nil
        }
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let key = response.notification.request.content.userInfo["key"] as? String ?? ""
        let action = response.actionIdentifier
        await handle(key: key, action: action)
    }

    private func handle(key: String, action: String) {
        onResponse?(key, action)
    }
}
