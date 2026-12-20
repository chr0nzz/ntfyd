import SwiftData
import SwiftUI

struct MenuBarLabel: View {
    @Environment(AppModel.self) private var app
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings
    @AppStorage(Prefs.menuBarCount) private var showCount = true
    @Query(filter: #Predicate<StoredMessage> { !$0.isRead && !$0.isHidden }) private var unread: [StoredMessage]

    var body: some View {
        HStack(spacing: 3) {
            Image(app.isMuted ? "MenuBarIconMuted" : "MenuBarIcon")
            if showCount && !unread.isEmpty {
                Text(unread.count, format: .number)
                    .monospacedDigit()
            }
        }
        .accessibilityLabel(unread.isEmpty ? "ntfyd" : "ntfyd, \(unread.count) unread")
        .onAppear {
            app.openMain = { DockPolicy.present(.main) { openWindow(id: WindowID.main) } }
            app.openSettings = { DockPolicy.present(.settings) { openSettings() } }
        }
    }
}

struct MenuBarContent: View {
    @Environment(\.openWindow) private var openWindow
    @Environment(\.dismissWindow) private var dismissWindow
    @Environment(AppModel.self) private var app
    @Query(sort: [SortDescriptor(\Server.order), SortDescriptor(\Server.createdAt)]) private var servers: [Server]
    @Query(sort: [SortDescriptor(\Topic.order), SortDescriptor(\Topic.createdAt)]) private var topics: [Topic]
    @Query(filter: #Predicate<StoredMessage> { !$0.isRead && !$0.isHidden }, sort: \StoredMessage.time, order: .reverse) private var unread: [StoredMessage]
    @State private var filter: UUID?
    @State private var draft = ""
    @State private var sending = false
    @State private var sendError: String?
    @AppStorage("quickSendTopic") private var targetRaw = ""
    @AppStorage(PopoverLayout.key) private var layoutRaw = PopoverLayout.grid.rawValue
    @AppStorage(PopoverLayout.unreadOnlyKey) private var unreadOnly = false
    @State private var selected: UUID?

    var body: some View {
        VStack(spacing: 0) {
            header
            if servers.isEmpty {
                EmptyServers(compact: true, onUseNtfySh: { open(.useNtfySh) }, onAddServer: { open(.addServer) })
                    .padding(.bottom, 10)
            } else {
                if servers.count > 1 { chips }
                problems
                if PopoverLayout(rawValue: layoutRaw) == .rail {
                    Divider()
                    HStack(spacing: 0) {
                        TopicRail(topics: sortedTopics, counts: TopicCounts(visibleUnread), selected: $selected, subscribe: subscribe)
                        Divider()
                        VStack(spacing: 0) {
                            feedBar
                            feed
                        }
                    }
                    .modifier(RailHoverLabel())
                } else {
                    TopicGrid(topics: sortedTopics, counts: TopicCounts(visibleUnread), selected: $selected, subscribe: subscribe)
                    Divider()
                    feedBar
                    feed
                }
                if !visibleTopics.isEmpty {
                    Divider()
                    quickSend
                }
            }
        }
        .frame(width: 360, height: servers.isEmpty ? nil : 600)
        .onChange(of: filter) { selected = nil }
    }

    private enum Intent {
        case window(AppModel.Route?)
        case useNtfySh
        case addServer
    }

    private var visibleTopics: [Topic] {
        topics.filter { filter == nil || $0.serverID == filter }
    }

    private var visibleUnread: [StoredMessage] {
        unread.filter { filter == nil || $0.serverID == filter }
    }

    private var sortedTopics: [Topic] {
        Topic.byRecent(visibleTopics)
    }

    private var selectedTopic: Topic? {
        guard let selected else { return nil }
        return visibleTopics.first { $0.id == selected }
    }

    private var scopedUnread: [StoredMessage] {
        guard let topic = selectedTopic else { return visibleUnread }
        return visibleUnread.filter { $0.topicID == topic.id }
    }

    private func subscribe() {
        open(.window(nil))
        app.sheet = .subscribe(serverID: filter)
    }

    private var feedBar: some View {
        HStack(spacing: 8) {
            Text(selectedTopic?.title ?? "All topics")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Spacer(minLength: 4)
            Picker("Show", selection: $unreadOnly) {
                Text("All").tag(false)
                Text("Unread").tag(true)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .controlSize(.small)
            .fixedSize()
        }
        .padding(.horizontal, 14)
        .padding(.top, 8)
        .padding(.bottom, 4)
    }

    private var feed: some View {
        PopoverFeed(
            topicID: selectedTopic?.id,
            serverID: filter,
            unreadOnly: unreadOnly,
            topics: Dictionary(topics.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        ) { message in
            open(.window(.init(item: .topic(message.topicID), message: message.key)))
        }
        .frame(maxHeight: .infinity)
    }

    private var serverNames: [UUID: String] {
        Dictionary(servers.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })
    }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 2) {
                Text("ntfyd").font(.headline)
                HStack(spacing: 5) {
                    Circle().fill(statusColor).frame(width: 7, height: 7)
                    Text(statusText)
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            Spacer()
            HStack(spacing: 2) {
                Button {
                    app.sheet = .compose(topicID: target?.id, text: draft)
                    draft = ""
                    open(.window(nil))
                } label: {
                    Label {
                        Text("New Message")
                    } icon: {
                        Image(systemName: "square.and.pencil")
                            .offset(y: -1.5)
                    }
                }
                .disabled(topics.isEmpty)
                .help("New message")
                Button("Mark All Read", systemImage: "checkmark.circle") {
                    app.library.markAllRead(scopedUnread)
                }
                .disabled(scopedUnread.isEmpty)
                .help(selectedTopic == nil ? "Mark all read" : "Mark \(selectedTopic?.title ?? "") read")
                Menu {
                    if app.isMuted {
                        Button("Unmute") { app.unmute() }
                        Divider()
                    }
                    ForEach(MuteOption.allCases) { option in
                        Button(option.title) { app.mute(option) }
                    }
                } label: {
                    Image(systemName: app.isMuted ? "bell.slash.fill" : "bell")
                        .foregroundStyle(app.isMuted ? AnyShapeStyle(.orange) : AnyShapeStyle(.primary))
                }
                .menuIndicator(.hidden)
                .fixedSize()
                .help(app.isMuted ? "Muted" : "Mute notifications")
                Button("Open ntfyd", systemImage: "macwindow") { open(.window(nil)) }
                    .help("Open ntfyd")
                Button("Settings", systemImage: "gearshape") { app.openSettings?() }
                    .help("Settings")
                Button("Quit", systemImage: "power") { NSApp.terminate(nil) }
                    .help("Quit ntfyd")
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
            .font(.system(size: 14))
        }
        .padding(.horizontal, 14)
        .padding(.top, 12)
        .padding(.bottom, 10)
    }

    private var failing: [Server] {
        servers.filter { app.hub.state(for: $0.id).problem != nil }
    }

    private var statusColor: Color {
        if app.isMuted { return .orange }
        if servers.isEmpty { return .gray }
        return failing.isEmpty ? .green : .orange
    }

    private var statusText: String {
        var parts: [String] = []
        if let until = app.mutedUntil, app.isMuted {
            parts.append(MuteOption.describe(until))
        }
        if servers.isEmpty {
            parts.append("No servers")
        } else if !failing.isEmpty {
            parts.append(failing.count == 1 ? "1 server offline" : "\(failing.count) servers offline")
        } else if !app.isMuted {
            parts.append(servers.count == 1 ? "1 server" : "\(servers.count) servers")
            parts.append(topics.count == 1 ? "1 topic" : "\(topics.count) topics")
        }
        if !app.isMuted || failing.isEmpty {
            parts.append("\(unread.count) unread")
        }
        return parts.joined(separator: " · ")
    }

    private var chips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                Chip(title: "All", state: nil, selected: filter == nil) { filter = nil }
                ForEach(servers) { server in
                    Chip(title: server.name, state: app.hub.state(for: server.id), selected: filter == server.id) {
                        filter = server.id
                    }
                }
            }
            .padding(.horizontal, 12)
        }
        .padding(.bottom, 8)
    }

    @ViewBuilder
    private var problems: some View {
        ForEach(failing.filter { filter == nil || $0.id == filter }) { server in
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                Text("\(server.name): \(app.hub.state(for: server.id).problem ?? "")")
                    .lineLimit(2)
                Spacer(minLength: 4)
                Button("Retry") { app.hub.restart(server.id) }
                    .buttonStyle(.borderless)
                    .fontWeight(.semibold)
            }
            .font(.caption)
            .foregroundStyle(.red)
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(.red.opacity(0.1), in: .rect(cornerRadius: 8))
            .padding(.horizontal, 10)
            .padding(.bottom, 6)
        }
    }

    private var target: Topic? {
        selectedTopic ?? visibleTopics.first { $0.id.uuidString == targetRaw } ?? visibleTopics.first
    }

    private var quickSend: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                if let topic = selectedTopic {
                    Text("#\(topic.name)")
                        .fontWeight(.medium)
                        .lineLimit(1)
                        .fixedSize()
                } else {
                    Menu {
                        ForEach(visibleTopics) { topic in
                            Button(servers.count > 1 ? "\(topic.title) · \(serverNames[topic.serverID] ?? "")" : topic.title) {
                                targetRaw = topic.id.uuidString
                            }
                        }
                    } label: {
                        Text("#\(target?.name ?? "")")
                            .fontWeight(.medium)
                            .lineLimit(1)
                    }
                    .menuStyle(.button)
                    .buttonStyle(.borderless)
                    .fixedSize()
                }
                TextField("Send a message", text: $draft)
                    .textFieldStyle(.plain)
                    .onSubmit(send)
                    .disabled(sending)
                Button(action: send) {
                    Group {
                        if sending {
                            ProgressView().controlSize(.small)
                        } else {
                            Image(systemName: "arrow.up.circle.fill").font(.title2)
                        }
                    }
                    .frame(width: 24, height: 24)
                }
                .buttonStyle(.borderless)
                .foregroundStyle(.tint)
                .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || sending)
                .keyboardShortcut(.defaultAction)
                .help("Send")
            }
            .padding(.leading, 10)
            .padding(.trailing, 4)
            .padding(.vertical, 4)
            .background(.quaternary.opacity(0.6), in: .rect(cornerRadius: 10))
            if let sendError {
                Text(sendError)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .padding(.horizontal, 4)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    private func send() {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, let topic = target, !sending else { return }
        sending = true
        sendError = nil
        Task {
            defer { sending = false }
            do {
                try await app.library.publish(topicID: topic.id, message: text)
                draft = ""
            } catch {
                sendError = error.localizedDescription
            }
        }
    }

    private func open(_ intent: Intent) {
        switch intent {
        case let .window(route):
            if let route { app.route = route }
        case .useNtfySh:
            app.useNtfySh()
        case .addServer:
            app.sheet = .addServer
        }
        if let openMain = app.openMain {
            openMain()
        } else {
            DockPolicy.present(.main) { openWindow(id: WindowID.main) }
        }
    }
}

private struct Chip: View {
    let title: String
    let state: ConnectionHub.State?
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if let state { StatusDot(state: state) }
                Text(title).lineLimit(1)
            }
            .font(.caption)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .foregroundStyle(selected ? AnyShapeStyle(.onTint) : AnyShapeStyle(.primary))
            .background(selected ? AnyShapeStyle(.tint) : AnyShapeStyle(.quaternary), in: .capsule)
        }
        .buttonStyle(.plain)
    }
}

struct CountBadge: View {
    let count: Int
    var urgent = false

    var body: some View {
        Text(count, format: .number)
            .font(.caption.weight(.semibold))
            .monospacedDigit()
            .padding(.horizontal, 6)
            .padding(.vertical, 1)
            .foregroundStyle(urgent ? AnyShapeStyle(.white) : AnyShapeStyle(.onTint))
            .background(urgent ? AnyShapeStyle(.red) : AnyShapeStyle(.tint), in: .capsule)
    }
}

struct RowButtonStyle: ButtonStyle {
    @State private var hovering = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(.rect(cornerRadius: 8))
            .background(.quaternary.opacity(hovering || configuration.isPressed ? 1 : 0), in: .rect(cornerRadius: 8))
            .padding(.horizontal, 4)
            .onHover { hovering = $0 }
    }
}
