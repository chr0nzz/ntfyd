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
                        Label(topic.title, systemImage: topic.glyph)
                            .badge(counts[topic.id] ?? 0)
                            .tag(SidebarItem.topic(topic.id))
                            .contextMenu {
                                Button("Unsubscribe", role: .destructive) {
                                    if selection == .topic(topic.id) { selection = .inbox(.all) }
                                    app.library.removeTopic(topic.id)
                                }
                            }
                    }
                } header: {
                    ServerHeader(server: server, state: app.hub.state(for: server.id))
                        .contextMenu {
                            Button("Subscribe to Topic…") { app.sheet = .subscribe(serverID: server.id) }
                            Button("Reconnect") { app.hub.restart(server.id) }
                            Divider()
                            Button("Remove Server", role: .destructive) {
                                selection = .inbox(.all)
                                app.library.removeServer(server.id)
                            }
                        }
                }
            }
        }
        .navigationSplitViewColumnWidth(min: 210, ideal: 248, max: 320)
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
