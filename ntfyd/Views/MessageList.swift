import AppKit
import SwiftData
import SwiftUI

struct MessageList: View {
    let scope: SidebarItem
    let query: String
    @Binding var selection: String?
    @Environment(AppModel.self) private var app
    @Query private var messages: [StoredMessage]
    @Query private var topics: [Topic]
    @State private var pinned: Set<String> = []

    init(scope: SidebarItem, query: String, selection: Binding<String?>) {
        self.scope = scope
        self.query = query
        _selection = selection
        let predicate: Predicate<StoredMessage>
        switch scope {
        case .inbox(.all), .inbox(.unread):
            predicate = #Predicate { !$0.isHidden }
        case .inbox(.high):
            predicate = #Predicate { !$0.isHidden && $0.priority >= 4 }
        case .inbox(.saved):
            predicate = #Predicate { !$0.isHidden && $0.isSaved }
        case let .topic(id):
            predicate = #Predicate { !$0.isHidden && $0.topicID == id }
        }
        _messages = Query(filter: predicate, sort: \StoredMessage.time, order: .reverse)
    }

    var body: some View {
        let byID = Dictionary(topics.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let visible = messages.filter { message in
            if scope == .inbox(.unread), message.isRead, !pinned.contains(message.key) { return false }
            return MessageFilter.matches(title: message.title, body: message.body, tags: message.tags, topic: byID[message.topicID]?.name, query: query)
        }
        let keys = visible.map(\.key)
        Group {
            if visible.isEmpty {
                if query.trimmingCharacters(in: .whitespaces).isEmpty {
                    ContentUnavailableView("No Messages", systemImage: "tray", description: Text(emptyHint))
                } else {
                    ContentUnavailableView.search(text: query)
                }
            } else {
                List(selection: $selection) {
                    ForEach(DayGroup.sections(visible, date: \.time)) { section in
                        Section(section.title) {
                            ForEach(section.items, id: \.key) { message in
                                MessageRow(message: message, topic: byID[message.topicID])
                                    .tag(message.key as String?)
                                    .contextMenu { MessageMenu(message: message) }
                            }
                        }
                    }
                }
                .onDeleteCommand {
                    if let selection, let message = visible.first(where: { $0.key == selection }) {
                        app.library.delete(message)
                    }
                }
            }
        }
        .navigationTitle(title(byID))
        .navigationSubtitle("\(visible.filter { !$0.isRead }.count) unread")
        .toolbar {
            if case let .topic(id) = scope {
                ToolbarItem {
                    Button("Edit Topic", systemImage: "slider.horizontal.3") {
                        app.sheet = .editTopic(id)
                    }
                    .help("Edit topic")
                }
            }
            ToolbarItem {
                Button("Mark All Read", systemImage: "checkmark.circle") {
                    app.library.markAllRead(visible)
                }
                .disabled(!visible.contains { !$0.isRead })
            }
        }
        .navigationSplitViewColumnWidth(min: 300, ideal: 380)
        .onChange(of: selection) { _, key in
            if let key { pinned.insert(key) }
        }
        .onChange(of: keys) { old, new in
            reselect(old: old, new: new)
        }
    }

    private func reselect(old: [String], new: [String]) {
        guard let current = selection, !new.contains(current), let index = old.firstIndex(of: current) else { return }
        let present = Set(new)
        let after = old[(index + 1)...].first { present.contains($0) }
        let before = old[..<index].reversed().first { present.contains($0) }
        selection = after ?? before
    }

    private var emptyHint: String {
        switch scope {
        case .topic: "Messages sent to this topic show up here."
        case .inbox(.saved): "Save a message to keep it here."
        case .inbox(.unread): "You are all caught up."
        default: "Nothing here yet."
        }
    }

    private func title(_ topics: [UUID: Topic]) -> String {
        switch scope {
        case let .inbox(inbox): inbox.title
        case let .topic(id): topics[id]?.title ?? "Topic"
        }
    }
}

struct MessageMenu: View {
    let message: StoredMessage
    @Environment(AppModel.self) private var app

    var body: some View {
        Button(message.isRead ? "Mark as Unread" : "Mark as Read") { app.library.toggleRead(message) }
        Button(message.isSaved ? "Remove from Saved" : "Save") { app.library.toggleSaved(message) }
        Button("Copy Message") { Clipboard.copy(Clipboard.text(of: message)) }
        if let url = SafeURL.open(message.click) {
            Button("Open Link") { NSWorkspace.shared.open(url) }
        }
        Divider()
        Button("Delete", role: .destructive) { app.library.delete(message) }
    }
}

struct MessageRow: View {
    let message: StoredMessage
    let topic: Topic?
    @AppStorage(Prefs.previewLines) private var previewLines = 2

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Circle()
                .fill(message.isRead ? AnyShapeStyle(.clear) : AnyShapeStyle(.tint))
                .frame(width: 6, height: 6)
                .padding(.top, 11)
            GlyphTile(symbol: topic?.glyph ?? Topic.defaultGlyph, priority: message.priority)
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline) {
                    Text(message.displayTitle(topic: topic))
                        .fontWeight(message.isRead ? .regular : .semibold)
                        .lineLimit(1)
                    Spacer(minLength: 6)
                    Text(message.time, format: .relative(presentation: .numeric, unitsStyle: .abbreviated))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                if !message.body.isEmpty {
                    Text(message.previewBody)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .lineLimit(previewLines)
                }
                HStack(spacing: 6) {
                    PriorityPill(priority: message.priority)
                    Text("#\(topic?.name ?? "")")
                    if message.attachment != nil {
                        Image(systemName: "paperclip")
                    }
                    if message.isSaved {
                        Image(systemName: "star.fill")
                    }
                }
                .font(.caption)
                .foregroundStyle(.tertiary)
            }
        }
        .padding(.vertical, 4)
    }
}

struct GlyphTile: View {
    let symbol: String
    let priority: Int
    var size: CGFloat = 28

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.5))
            .foregroundStyle(tint)
            .frame(width: size, height: size)
            .background(tint.opacity(priority >= 4 ? 0.15 : 0.1), in: .rect(cornerRadius: size * 0.28))
    }

    private var tint: Color {
        switch priority {
        case 5: .red
        case 4: .orange
        default: .secondary
        }
    }
}

struct PriorityPill: View {
    let priority: Int

    var body: some View {
        if let label {
            Text(label)
                .font(.system(size: 9.5, weight: .bold))
                .padding(.horizontal, 5)
                .padding(.vertical, 1)
                .foregroundStyle(color)
                .background(color.opacity(0.15), in: .rect(cornerRadius: 4))
        }
    }

    private var label: String? {
        switch priority {
        case 5: "URGENT"
        case 4: "HIGH"
        case 1, 2: "LOW"
        default: nil
        }
    }

    private var color: Color {
        switch priority {
        case 5: .red
        case 4: .orange
        default: .secondary
        }
    }
}

extension StoredMessage {
    func displayTitle(topic: Topic?) -> String {
        let base = title.isEmpty ? (topic?.title ?? "Message") : title
        let emoji = Emoji.prefix(for: tags)
        return emoji.isEmpty ? base : "\(emoji) \(base)"
    }
}
