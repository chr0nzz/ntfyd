import AppKit
import SwiftData
import SwiftUI

struct MessageDetail: View {
    let key: String?
    @Environment(AppModel.self) private var app
    @Query private var matches: [StoredMessage]
    @Query private var topics: [Topic]
    @Query private var servers: [Server]

    init(key: String?) {
        self.key = key
        let value = key ?? ""
        _matches = Query(filter: #Predicate<StoredMessage> { $0.key == value && !$0.isHidden })
    }

    var body: some View {
        if let message = matches.first {
            content(message)
        } else {
            ContentUnavailableView("No Message Selected", systemImage: "text.bubble")
        }
    }

    private func content(_ message: StoredMessage) -> some View {
        let topic = topics.first { $0.id == message.topicID }
        let server = servers.first { $0.id == message.serverID }
        return ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .top, spacing: 14) {
                    GlyphTile(symbol: topic?.glyph ?? Topic.defaultGlyph, priority: message.priority, size: 44)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(message.displayTitle(topic: topic))
                            .font(.title2.weight(.semibold))
                            .textSelection(.enabled)
                        HStack(spacing: 6) {
                            PriorityPill(priority: message.priority)
                            Text("#\(topic?.name ?? "")")
                            Text("·")
                            Text(server?.name ?? "")
                            Text("·")
                            Text(message.time, format: .dateTime.weekday().month().day().hour().minute())
                        }
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    }
                }
                let plainTags = Emoji.plainTags(message.tags)
                if !plainTags.isEmpty {
                    HStack(spacing: 6) {
                        ForEach(plainTags, id: \.self) { tag in
                            Text(tag)
                                .font(.caption)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 2)
                                .background(.quaternary, in: .rect(cornerRadius: 6))
                        }
                    }
                }
                Group {
                    if message.isMarkdown {
                        MarkdownView(text: message.body)
                    } else {
                        Text(message.body)
                    }
                }
                .textSelection(.enabled)
                .environment(\.openURL, OpenURLAction { url in
                    SafeURL.open(url.absoluteString) == nil ? .discarded : .systemAction
                })
                if let attachment = message.attachment {
                    AttachmentCard(attachment: attachment)
                }
                ActionRow(message: message)
                    .id(message.key)
                DetailFields(message: message, topic: topic, server: server)
            }
            .padding(28)
            .frame(maxWidth: 780, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .toolbar {
            ToolbarItemGroup {
                Button(message.isRead ? "Mark as Unread" : "Mark as Read", systemImage: message.isRead ? "envelope.badge" : "envelope.open") {
                    app.library.toggleRead(message)
                }
                Button(message.isSaved ? "Remove from Saved" : "Save", systemImage: message.isSaved ? "star.fill" : "star") {
                    app.library.toggleSaved(message)
                }
                Button("Copy", systemImage: "doc.on.doc") {
                    Clipboard.copy(Clipboard.text(of: message))
                }
                Button("Delete", systemImage: "trash") {
                    app.library.delete(message)
                }
            }
        }
        .task(id: message.key) {
            app.library.setRead(message, true)
        }
    }
}

private struct DetailFields: View {
    let message: StoredMessage
    let topic: Topic?
    let server: Server?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Divider().padding(.bottom, 14)
            Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 6) {
                row("Server", server?.baseURL ?? "")
                row("Topic", topic?.name ?? "")
                row("Priority", "\(message.priority), \(PriorityName.name(message.priority))")
                row("Received", message.time.formatted(date: .complete, time: .standard))
                row("Message ID", message.messageID, mono: true)
                if message.sequenceID != message.messageID {
                    row("Sequence", message.sequenceID, mono: true)
                }
                if !message.click.isEmpty {
                    row("Click", message.click, mono: true)
                }
                if let expires = message.expires {
                    row("Expires", expires.formatted(date: .abbreviated, time: .shortened))
                }
            }
            .font(.callout)
        }
        .frame(maxWidth: 560, alignment: .leading)
    }

    private func row(_ name: String, _ value: String, mono: Bool = false) -> some View {
        GridRow {
            Text(name).foregroundStyle(.secondary)
            Text(value)
                .font(mono ? .system(.callout, design: .monospaced) : .callout)
                .textSelection(.enabled)
                .lineLimit(2)
        }
    }
}
