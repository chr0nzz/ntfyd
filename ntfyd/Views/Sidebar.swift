import SwiftData
import SwiftUI

enum SidebarItem: Hashable {
    case inbox(Inbox)
    case topic(UUID)
}

enum Inbox: String, CaseIterable, Identifiable, Hashable {
    case all, unread, high, saved

    var id: Self { self }

    var title: String {
        switch self {
        case .all: "All Messages"
        case .unread: "Unread"
        case .high: "High Priority"
        case .saved: "Saved"
        }
    }

    var symbol: String {
        switch self {
        case .all: "tray"
        case .unread: "smallcircle.filled.circle"
        case .high: "bolt"
        case .saved: "star"
        }
    }
}

struct Sidebar: View {
    @Binding var selection: SidebarItem?
    @Environment(AppModel.self) private var app
    @Query(sort: [SortDescriptor(\Server.order), SortDescriptor(\Server.createdAt)]) private var servers: [Server]
    @Query(sort: [SortDescriptor(\Topic.order), SortDescriptor(\Topic.createdAt)]) private var topics: [Topic]
    @Query(filter: #Predicate<StoredMessage> { !$0.isRead && !$0.isHidden }) private var unread: [StoredMessage]
    @State private var confirm: Confirm?

    enum Confirm: Identifiable {
        case clear(UUID, String)
        case unsubscribe(UUID, String)
        case removeServer(UUID, String)

        var id: String {
            switch self {
            case let .clear(id, _): "clear-\(id)"
            case let .unsubscribe(id, _): "unsub-\(id)"
            case let .removeServer(id, _): "server-\(id)"
            }
        }
    }

    private var confirmTitle: String {
        switch confirm {
        case let .clear(_, name): "Clear all messages in \(name)?"
        case let .unsubscribe(_, name): "Unsubscribe from \(name)?"
        case let .removeServer(_, name): "Remove \(name)?"
        case nil: ""
        }
    }

    var body: some View {
        let counts = Dictionary(grouping: unread, by: \.topicID).mapValues(\.count)
        List(selection: $selection) {
            Section {
                ForEach(Inbox.allCases) { inbox in
                    Label(inbox.title, systemImage: inbox.symbol)
                        .badge(inbox == .unread || inbox == .all ? unread.count : 0)
                        .tag(SidebarItem.inbox(inbox))
                }
            }
            ForEach(servers) { server in
                Section {
                    if let problem = app.hub.state(for: server.id).problem {
                        Label(problem, systemImage: "exclamationmark.triangle")
                            .font(.caption)
                            .foregroundStyle(.red)
                            .lineLimit(2)
                            .selectionDisabled()
                    }
                    ForEach(topics.filter { $0.serverID == server.id }) { topic in
                        HStack {
                            Label(topic.title, systemImage: topic.glyph)
                                .foregroundStyle(topic.isMuted ? .secondary : .primary)
                            if topic.isMuted {
                                Spacer()
                                Image(systemName: "bell.slash").foregroundStyle(.tertiary)
                            }
                        }
                        .badge(counts[topic.id] ?? 0)
                        .tag(SidebarItem.topic(topic.id))
                        .contextMenu {
                            Button("Mark All Read") { app.library.markAllRead(topicID: topic.id) }
                            Menu("Notifications") {
                                Picker("Notify for", selection: Binding(get: { topic.minPriority }, set: { app.library.setMinPriority(topic, $0) })) {
                                    ForEach(PriorityLevel.all, id: \.value) { level in
                                        Text(level.title).tag(level.value)
                                    }
                                }
                                .pickerStyle(.inline)
                                Divider()
                                if topic.isMuted {
                                    Button("Unmute") { app.library.muteTopic(topic, nil) }
                                } else {
                                    ForEach(MuteOption.allCases) { option in
                                        Button("Mute \(option.title.prefix(1).lowercased())\(option.title.dropFirst())") { app.library.muteTopic(topic, option) }
                                    }
                                }
                            }
                            Button("Clear Messages…") { confirm = .clear(topic.id, topic.title) }
                            Divider()
                            Button("Unsubscribe…", role: .destructive) { confirm = .unsubscribe(topic.id, topic.title) }
                        }
                    }
                } header: {
                    ServerHeader(server: server, state: app.hub.state(for: server.id))
                        .contextMenu {
                            Button("Subscribe to Topic…") { app.sheet = .subscribe(serverID: server.id) }
                            Button("Reconnect") { app.hub.restart(server.id) }
                            Divider()
                            Button("Remove Server…", role: .destructive) {
                                confirm = .removeServer(server.id, server.name)
                            }
                        }
                }
            }
        }
        .navigationSplitViewColumnWidth(min: 210, ideal: 248, max: 320)
        .confirmationDialog(confirmTitle, isPresented: Binding(get: { confirm != nil }, set: { if !$0 { confirm = nil } }), presenting: confirm) { item in
            switch item {
            case let .clear(id, _):
                Button("Clear Messages", role: .destructive) { app.library.clearTopic(id) }
            case let .unsubscribe(id, _):
                Button("Unsubscribe", role: .destructive) {
                    if selection == .topic(id) { selection = .inbox(.all) }
                    app.library.removeTopic(id)
                }
            case let .removeServer(id, _):
                Button("Remove Server", role: .destructive) {
                    selection = .inbox(.all)
                    app.library.removeServer(id)
                }
            }
        } message: { item in
            switch item {
            case .clear: Text("Saved messages are cleared too.")
            case .unsubscribe: Text("Its messages are removed from this Mac.")
            case .removeServer: Text("Its topics and messages are removed from this Mac, and the sign in is deleted from the Keychain.")
            }
        }
        .safeAreaInset(edge: .bottom) {
            HStack {
                Button("Subscribe to Topic", systemImage: "plus") {
                    app.sheet = servers.isEmpty ? .addServer : .subscribe(serverID: nil)
                }
                Spacer()
                Button("Add Server", systemImage: "server.rack") {
                    app.sheet = .addServer
                }
                .labelStyle(.iconOnly)
                .help("Add Server")
            }
            .buttonStyle(.borderless)
            .padding(12)
        }
    }
}

struct ServerHeader: View {
    let server: Server
    let state: ConnectionHub.State

    var body: some View {
        HStack(spacing: 6) {
            StatusDot(state: state)
            Text(server.name)
            Text(server.host)
                .foregroundStyle(.tertiary)
                .lineLimit(1)
        }
    }
}

struct StatusDot: View {
    let state: ConnectionHub.State

    var body: some View {
        Circle()
            .fill(color)
            .frame(width: 7, height: 7)
            .help(help)
    }

    private var color: Color {
        switch state {
        case .connected: .green
        case .connecting, .idle: .gray
        case .waiting: .orange
        case .failed: .red
        }
    }

    private var help: String {
        switch state {
        case .connected: "Connected"
        case .connecting: "Connecting"
        case .idle: "No topics"
        case let .waiting(_, reason): reason
        case let .failed(reason): reason
        }
    }
}
