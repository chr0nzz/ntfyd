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

    var body: some View {
        VStack(spacing: 0) {
            header
            if servers.isEmpty {
                EmptyServers(compact: true, onUseNtfySh: { open(.useNtfySh) }, onAddServer: { open(.addServer) })
            } else {
                if servers.count > 1 { chips }
                problems
                topicSection
                latestSection
                if !visibleTopics.isEmpty { quickSend }
            }
            Divider()
            footer
        }
        .frame(width: 360)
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
                Button("New Message", systemImage: "square.and.pencil") {
                    app.sheet = .compose(topicID: target?.id, text: draft)
                    draft = ""
                    open(.window(nil))
                }
                .disabled(topics.isEmpty)
                .help("New message")
                Button("Mark All Read", systemImage: "checkmark.circle") {
                    app.library.markAllRead(visibleUnread)
                }
                .disabled(visibleUnread.isEmpty)
                .help("Mark all read")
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

    private var topicSection: some View {
        let counts = Dictionary(grouping: unread, by: \.topicID).mapValues(\.count)
        let sorted = visibleTopics.sorted { (counts[$0.id] ?? 0) > (counts[$1.id] ?? 0) }
        let shown = Array(sorted.prefix(5))
        let names = serverNames
        return VStack(alignment: .leading, spacing: 1) {
            SectionTitle(title: "Topics") {
                Button("Subscribe", systemImage: "plus") { open(.window(nil)); app.sheet = .subscribe(serverID: filter) }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                    .help("Subscribe to topic")
            }
            if shown.isEmpty {
                Text("No topics yet")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 4)
            }
            ForEach(shown) { topic in
                Button {
                    open(.window(.init(item: .topic(topic.id))))
                } label: {
                    HStack(spacing: 9) {
                        Image(systemName: topic.glyph)
                            .font(.system(size: 12))
                            .frame(width: 22, height: 22)
                            .background(.quaternary, in: .rect(cornerRadius: 6))
                        Text(topic.title)
                            .lineLimit(1)
                        if servers.count > 1 {
                            Text(names[topic.serverID] ?? "")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        Spacer(minLength: 4)
                        if topic.isMuted {
                            Image(systemName: "bell.slash").font(.caption).foregroundStyle(.secondary)
                        }
                        if let count = counts[topic.id], count > 0 {
                            CountBadge(count: count, urgent: unread.contains { $0.topicID == topic.id && $0.priority >= 5 })
                        }
                    }
                }
                .buttonStyle(RowButtonStyle())
            }
            if sorted.count > shown.count {
                Button {
                    open(.window(nil))
                } label: {
                    HStack(spacing: 9) {
                        Image(systemName: "ellipsis")
                            .frame(width: 22, height: 22)
                            .background(.quaternary, in: .rect(cornerRadius: 6))
                        Text("\(sorted.count - shown.count) more topics")
                        Spacer()
                        Image(systemName: "chevron.right").font(.caption)
                    }
                    .foregroundStyle(.secondary)
                }
                .buttonStyle(RowButtonStyle())
            }
        }
        .padding(.bottom, 6)
    }

    private var latestSection: some View {
        let latest = Array(visibleUnread.prefix(3))
        let byID = Dictionary(topics.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return VStack(alignment: .leading, spacing: 1) {
            SectionTitle(title: "Latest") {
                if !latest.isEmpty {
                    Button("Mark all read") { app.library.markAllRead(visibleUnread) }
                        .buttonStyle(.borderless)
                        .font(.caption)
                }
            }
            if latest.isEmpty {
                Text("No unread messages")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 4)
            }
            ForEach(latest, id: \.key) { message in
                Button {
                    open(.window(.init(item: .topic(message.topicID), message: message.key)))
                } label: {
                    MessageRow(message: message, topic: byID[message.topicID])
                        .contentShape(.rect)
                }
                .buttonStyle(RowButtonStyle())
                .contextMenu { MessageMenu(message: message) }
            }
        }
        .padding(.bottom, 8)
    }

    private var target: Topic? {
        visibleTopics.first { $0.id.uuidString == targetRaw } ?? visibleTopics.first
    }

    private var quickSend: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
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
        .padding(.bottom, 10)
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

    private var footer: some View {
        HStack(spacing: 4) {
            Button("Open ntfyd", systemImage: "macwindow") { open(.window(nil)) }
            Button("Settings", systemImage: "gearshape") { app.openSettings?() }
            Button("Quit", systemImage: "power") {
                NSApp.terminate(nil)
            }
        }
        .buttonStyle(FooterButtonStyle())
        .padding(6)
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

private struct SectionTitle<Trailing: View>: View {
    let title: String
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            Spacer()
            trailing
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 14)
        .padding(.top, 4)
        .padding(.bottom, 2)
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
            .foregroundStyle(selected ? AnyShapeStyle(.background) : AnyShapeStyle(.primary))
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
            .foregroundStyle(urgent ? AnyShapeStyle(.white) : AnyShapeStyle(.background))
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

struct FooterButtonStyle: ButtonStyle {
    @State private var hovering = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.callout)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 7)
            .contentShape(.rect(cornerRadius: 8))
            .background(
                .quaternary.opacity(hovering || configuration.isPressed ? 1 : 0),
                in: .rect(cornerRadius: 8)
            )
            .onHover { hovering = $0 }
    }
}
