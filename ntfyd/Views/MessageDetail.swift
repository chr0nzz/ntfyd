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
        _matches = Query(filter: #Predicate<StoredMessage> { $0.key == value })
    }

    var body: some View {
        if let message = matches.first {
            let topic = topics.first { $0.id == message.topicID }
            let server = servers.first { $0.id == message.serverID }
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(alignment: .top, spacing: 14) {
                        GlyphTile(symbol: topic?.glyph ?? Topic.defaultGlyph, priority: message.priority, size: 44)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(message.displayTitle(topic: topic))
                                .font(.title2.weight(.semibold))
                                .textSelection(.enabled)
                            HStack(spacing: 6) {
                                PriorityPill(priority: message.priority)
                                Text("#\(topic?.name ?? "")")
                                Text(server?.name ?? "")
                                Text(message.time, format: .dateTime.weekday().hour().minute())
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
                    body(of: message)
                        .textSelection(.enabled)
                    if let url = URL(string: message.click), !message.click.isEmpty {
                        Link(destination: url) {
                            Label("Open Link", systemImage: "link")
                        }
                        .buttonStyle(.glass)
                    }
                }
                .padding(28)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .onAppear { app.library.markRead(message) }
            .onChange(of: message.key) { app.library.markRead(message) }
        } else {
            ContentUnavailableView("No Message Selected", systemImage: "text.bubble")
        }
    }

    @ViewBuilder
    private func body(of message: StoredMessage) -> some View {
        if message.isMarkdown, let attributed = try? AttributedString(markdown: message.body, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)) {
            Text(attributed)
        } else {
            Text(message.body)
        }
    }
}
