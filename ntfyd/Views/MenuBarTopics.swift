import SwiftData
import SwiftUI

enum PopoverLayout: String, CaseIterable, Identifiable {
    case grid
    case rail

    var id: String { rawValue }

    var title: String {
        switch self {
        case .grid: "Grid"
        case .rail: "Rail"
        }
    }

    static let key = "popoverLayout"
    static let unreadOnlyKey = "popoverUnreadOnly"
}

struct TopicCounts {
    var unread: [UUID: Int] = [:]
    var urgent: Set<UUID> = []

    init(_ messages: [StoredMessage]) {
        for message in messages {
            unread[message.topicID, default: 0] += 1
            if message.priority >= 5 { urgent.insert(message.topicID) }
        }
    }

    var total: Int { unread.values.reduce(0, +) }
    var anyUrgent: Bool { !urgent.isEmpty }
}

struct TopicGrid: View {
    let topics: [Topic]
    let counts: TopicCounts
    @Binding var selected: UUID?
    let subscribe: () -> Void
    @State private var showMore = false

    static let slots = 6

    var body: some View {
        let fits = topics.count <= Self.slots
        let shown = fits ? topics : Array(topics.prefix(Self.slots))
        let rest = fits ? [] : Array(topics.dropFirst(Self.slots))
        let pickedRest = rest.first { $0.id == selected }
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 6) {
            TopicTile(title: "All", symbol: "tray.full", count: counts.total, urgent: counts.anyUrgent, selected: selected == nil) {
                selected = nil
            }
            ForEach(shown) { topic in
                TopicTile(
                    title: topic.title,
                    symbol: topic.glyph,
                    count: counts.unread[topic.id] ?? 0,
                    urgent: counts.urgent.contains(topic.id),
                    muted: topic.isMuted,
                    selected: selected == topic.id
                ) {
                    selected = selected == topic.id ? nil : topic.id
                }
                .contextMenu { TopicNotificationsMenu(topic: topic) }
            }
            if rest.isEmpty {
                TopicTile(title: "Subscribe", symbol: "plus", selected: false, action: subscribe)
            } else {
                TopicTile(
                    title: pickedRest?.title ?? "\(rest.count) more",
                    symbol: pickedRest?.glyph ?? "chevron.down",
                    count: rest.reduce(0) { $0 + (counts.unread[$1.id] ?? 0) },
                    urgent: rest.contains { counts.urgent.contains($0.id) },
                    selected: pickedRest != nil
                ) {
                    showMore = true
                }
                .popover(isPresented: $showMore, arrowEdge: .bottom) {
                    VStack(alignment: .leading, spacing: 1) {
                        ForEach(rest) { topic in
                            Button {
                                selected = topic.id
                                showMore = false
                            } label: {
                                HStack(spacing: 8) {
                                    Image(systemName: topic.glyph).frame(width: 18)
                                    Text(topic.title).lineLimit(1)
                                    Spacer(minLength: 6)
                                    if let count = counts.unread[topic.id], count > 0 {
                                        CountBadge(count: count, urgent: counts.urgent.contains(topic.id))
                                    }
                                }
                            }
                            .buttonStyle(RowButtonStyle())
                        }
                        Divider().padding(.vertical, 4)
                        Button {
                            showMore = false
                            subscribe()
                        } label: {
                            Label("Subscribe…", systemImage: "plus")
                        }
                        .buttonStyle(RowButtonStyle())
                    }
                    .padding(.vertical, 6)
                    .frame(width: 240)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 8)
    }
}

struct TopicTile: View {
    let title: String
    let symbol: String
    var count = 0
    var urgent = false
    var muted = false
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: symbol)
                    .font(.system(size: 14))
                    .frame(height: 18)
                Text(title)
                    .font(.caption2)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 7)
            .padding(.horizontal, 4)
            .foregroundStyle(selected ? AnyShapeStyle(.onTint) : AnyShapeStyle(.primary))
            .background(selected ? AnyShapeStyle(.tint) : AnyShapeStyle(.quaternary), in: .rect(cornerRadius: 9))
            .overlay(alignment: .topTrailing) {
                if count > 0 {
                    TileBadge(count: count, urgent: urgent).padding(3)
                }
            }
            .overlay(alignment: .topLeading) {
                if muted {
                    Image(systemName: "bell.slash")
                        .font(.system(size: 8))
                        .foregroundStyle(.secondary)
                        .padding(5)
                }
            }
            .contentShape(.rect(cornerRadius: 9))
        }
        .buttonStyle(.plain)
        .help(title)
    }
}

struct TopicRail: View {
    let topics: [Topic]
    let counts: TopicCounts
    @Binding var selected: UUID?
    let subscribe: () -> Void

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(spacing: 8) {
                RailItem(title: "All topics", symbol: nil, count: counts.total, urgent: counts.anyUrgent, selected: selected == nil) {
                    selected = nil
                }
                ForEach(topics) { topic in
                    RailItem(
                        title: topic.isMuted ? "\(topic.title), muted" : topic.title,
                        symbol: topic.glyph,
                        count: counts.unread[topic.id] ?? 0,
                        urgent: counts.urgent.contains(topic.id),
                        muted: topic.isMuted,
                        selected: selected == topic.id
                    ) {
                        selected = selected == topic.id ? nil : topic.id
                    }
                    .contextMenu { TopicNotificationsMenu(topic: topic) }
                }
                RailItem(title: "Subscribe to topic", symbol: "plus", selected: false, action: subscribe)
                    .foregroundStyle(.secondary)
            }
            .padding(.top, 10)
            .padding(.bottom, 6)
            .frame(maxWidth: .infinity)
        }
        .frame(width: 52)
    }
}

struct RailHover {
    let title: String
    let anchor: Anchor<CGRect>
}

struct RailHoverKey: PreferenceKey {
    static let defaultValue: RailHover? = nil

    static func reduce(value: inout RailHover?, nextValue: () -> RailHover?) {
        value = value ?? nextValue()
    }
}

struct RailHoverLabel: ViewModifier {
    func body(content: Content) -> some View {
        content.overlayPreferenceValue(RailHoverKey.self) { hover in
            GeometryReader { proxy in
                if let hover {
                    let rect = proxy[hover.anchor]
                    Text(hover.title)
                        .font(.callout.weight(.medium))
                        .lineLimit(1)
                        .fixedSize()
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(.regularMaterial, in: .rect(cornerRadius: 7))
                        .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(.separator, lineWidth: 0.5))
                        .shadow(color: .black.opacity(0.18), radius: 6, y: 2)
                        .frame(height: rect.height)
                        .offset(x: rect.maxX + 8, y: rect.minY)
                        .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
                        .allowsHitTesting(false)
                }
            }
        }
    }
}

private struct RailItem: View {
    let title: String
    let symbol: String?
    var count = 0
    var urgent = false
    var muted = false
    let selected: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Group {
                if let symbol {
                    Image(systemName: symbol).font(.system(size: 14))
                } else {
                    Text("All").font(.caption.weight(.bold))
                }
            }
            .frame(width: 34, height: 34)
            .foregroundStyle(selected ? AnyShapeStyle(.onTint) : AnyShapeStyle(.primary))
            .background(selected ? AnyShapeStyle(.tint) : AnyShapeStyle(.quaternary), in: .rect(cornerRadius: 9))
            .opacity(muted && !selected ? 0.6 : 1)
            .overlay(alignment: .topTrailing) {
                if count > 0 {
                    TileBadge(count: count, urgent: urgent).offset(x: 7, y: -4)
                }
            }
            .contentShape(.rect(cornerRadius: 9))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .anchorPreference(key: RailHoverKey.self, value: .bounds) { hovering ? RailHover(title: title, anchor: $0) : nil }
        .accessibilityLabel(title)
    }
}

private struct TileBadge: View {
    let count: Int
    let urgent: Bool

    var body: some View {
        Text(count > 99 ? "99+" : "\(count)")
            .font(.system(size: 9.5, weight: .bold))
            .monospacedDigit()
            .padding(.horizontal, 4)
            .frame(minWidth: 15, minHeight: 14)
            .foregroundStyle(urgent ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
            .background(urgent ? AnyShapeStyle(.red) : AnyShapeStyle(.regularMaterial), in: .capsule)
    }
}

struct PopoverFeed: View {
    @Query private var messages: [StoredMessage]
    let topics: [UUID: Topic]
    let unreadOnly: Bool
    let open: (StoredMessage) -> Void

    static let limit = 150

    init(topicID: UUID?, serverID: UUID?, unreadOnly: Bool, topics: [UUID: Topic], open: @escaping (StoredMessage) -> Void) {
        let anyTopic = topicID == nil
        let topic = topicID ?? UUID()
        let anyServer = serverID == nil
        let server = serverID ?? UUID()
        var descriptor = FetchDescriptor<StoredMessage>(
            predicate: #Predicate { message in
                !message.isHidden
                    && (!unreadOnly || !message.isRead)
                    && (anyTopic || message.topicID == topic)
                    && (anyServer || message.serverID == server)
            },
            sortBy: [SortDescriptor(\.time, order: .reverse)]
        )
        descriptor.fetchLimit = Self.limit
        _messages = Query(descriptor)
        self.topics = topics
        self.unreadOnly = unreadOnly
        self.open = open
    }

    var body: some View {
        if messages.isEmpty {
            Text(unreadOnly ? "No unread messages" : "No messages")
                .font(.callout)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(messages, id: \.key) { message in
                        Button {
                            open(message)
                        } label: {
                            CompactMessageRow(message: message, topic: topics[message.topicID])
                                .contentShape(.rect)
                        }
                        .buttonStyle(RowButtonStyle())
                        .contextMenu { MessageMenu(message: message) }
                    }
                }
                .padding(.bottom, 4)
            }
            .scrollIndicators(.automatic)
        }
    }
}

struct CompactMessageRow: View {
    let message: StoredMessage
    let topic: Topic?

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Circle()
                .fill(message.isRead ? AnyShapeStyle(.clear) : AnyShapeStyle(.tint))
                .frame(width: 6, height: 6)
                .padding(.top, 9)
            GlyphTile(symbol: topic?.glyph ?? Topic.defaultGlyph, priority: message.priority, size: 24)
                .opacity(message.isRead ? 0.6 : 1)
            VStack(alignment: .leading, spacing: 1) {
                Text(message.displayTitle(topic: topic))
                    .font(.callout)
                    .fontWeight(message.isRead ? .regular : .semibold)
                    .foregroundStyle(message.isRead ? .secondary : .primary)
                    .lineLimit(1)
                if !message.body.isEmpty {
                    Text(message.previewBody)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                HStack(spacing: 4) {
                    Text(message.time, format: .relative(presentation: .numeric, unitsStyle: .abbreviated))
                        .monospacedDigit()
                    Text("·")
                    Text("#\(topic?.name ?? "")")
                        .lineLimit(1)
                    if message.priority >= 4 {
                        Text("·")
                        Text(message.priority >= 5 ? "Urgent" : "High")
                            .fontWeight(.semibold)
                            .foregroundStyle(message.priority >= 5 ? Color.red : Color.orange)
                    }
                    if message.attachment != nil {
                        Image(systemName: "paperclip")
                    }
                    if message.isSaved {
                        Image(systemName: "star.fill")
                    }
                }
                .font(.caption2)
                .foregroundStyle(.tertiary)
            }
        }
        .padding(.vertical, 2)
    }
}
