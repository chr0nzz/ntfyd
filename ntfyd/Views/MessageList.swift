import SwiftData
import SwiftUI

struct MessageList: View {
    let scope: SidebarItem
    @Binding var selection: String?
    @Environment(AppModel.self) private var app
    @Query private var messages: [StoredMessage]
    @Query private var topics: [Topic]

    init(scope: SidebarItem, selection: Binding<String?>) {
        self.scope = scope
        _selection = selection
        let predicate: Predicate<StoredMessage>
        switch scope {
        case .inbox(.all):
            predicate = #Predicate { !$0.isHidden }
        case .inbox(.unread):
            predicate = #Predicate { !$0.isHidden && !$0.isRead }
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
        Group {
            if messages.isEmpty {
                ContentUnavailableView("No Messages", systemImage: "tray", description: Text(emptyHint))
            } else {
                List(messages, id: \.key, selection: $selection) { message in
                    MessageRow(message: message, topic: byID[message.topicID])
                }
            }
        }
        .navigationTitle(title(byID))
        .navigationSubtitle("\(messages.filter { !$0.isRead }.count) unread")
        .toolbar {
            ToolbarItem {
                Button("Mark All Read", systemImage: "checkmark.circle") {
                    app.library.markAllRead(messages)
                }
                .disabled(!messages.contains { !$0.isRead })
            }
        }
        .navigationSplitViewColumnWidth(min: 300, ideal: 380)
    }

    private var emptyHint: String {
        if case .topic = scope { return "Messages sent to this topic show up here." }
        return "Nothing here yet."
    }

    private func title(_ topics: [UUID: Topic]) -> String {
        switch scope {
        case let .inbox(inbox): inbox.title
        case let .topic(id): topics[id]?.title ?? "Topic"
        }
    }
}

struct MessageRow: View {
    let message: StoredMessage
    let topic: Topic?

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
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
                    Text(message.body)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
                HStack(spacing: 6) {
                    PriorityPill(priority: message.priority)
                    Text("#\(topic?.name ?? "")")
                }
                .font(.caption)
                .foregroundStyle(.tertiary)
            }
        }
        .padding(.vertical, 4)
        .overlay(alignment: .leading) {
            if !message.isRead {
                Circle().fill(.tint).frame(width: 6, height: 6).offset(x: -9)
            }
        }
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
