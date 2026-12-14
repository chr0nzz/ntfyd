import SwiftData
import SwiftUI

struct MenuBarContent: View {
    @Environment(\.openWindow) private var openWindow
    @Environment(AppModel.self) private var app
    @Query(sort: [SortDescriptor(\Server.order), SortDescriptor(\Server.createdAt)]) private var servers: [Server]
    @Query(sort: [SortDescriptor(\Topic.order), SortDescriptor(\Topic.createdAt)]) private var topics: [Topic]
    @Query(filter: #Predicate<StoredMessage> { !$0.isRead && !$0.isHidden }) private var unread: [StoredMessage]

    var body: some View {
        VStack(spacing: 0) {
            header
            if servers.isEmpty {
                EmptyServers(compact: true, onUseNtfySh: { show(.useNtfySh) }, onAddServer: { show(.addServer) })
            } else {
                topicList
            }
            Divider()
            footer
        }
        .frame(width: 360)
    }

    private enum Intent {
        case open, useNtfySh, addServer
    }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 2) {
                Text("ntfyd")
                    .font(.headline)
                Text(summary)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button("Open ntfyd", systemImage: "macwindow") { show(.open) }
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .help("Open ntfyd")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
    }

    private var summary: String {
        if servers.isEmpty { return "No servers" }
        let connected = servers.filter { app.hub.state(for: $0.id).isConnected }.count
        return "\(connected) of \(servers.count) connected · \(topics.count) topics · \(unread.count) unread"
    }

    private var topicList: some View {
        let counts = Dictionary(grouping: unread, by: \.topicID).mapValues(\.count)
        let names = Dictionary(servers.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })
        return VStack(spacing: 1) {
            ForEach(topics.prefix(8)) { topic in
                HStack(spacing: 9) {
                    Image(systemName: topic.glyph)
                        .frame(width: 22, height: 22)
                        .background(.quaternary, in: .rect(cornerRadius: 6))
                    Text(topic.title)
                    Text(names[topic.serverID] ?? "")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    if let count = counts[topic.id], count > 0 {
                        Text("\(count)")
                            .font(.caption.weight(.semibold))
                            .monospacedDigit()
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1)
                            .background(.tint, in: .capsule)
                            .foregroundStyle(.background)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 4)
            }
        }
        .padding(.bottom, 8)
    }

    private var footer: some View {
        HStack(spacing: 4) {
            Button("Open ntfyd", systemImage: "macwindow") { show(.open) }
            SettingsLink {
                Label("Settings", systemImage: "gearshape")
            }
            Button("Quit", systemImage: "power") {
                NSApp.terminate(nil)
            }
        }
        .buttonStyle(FooterButtonStyle())
        .padding(6)
    }

    private func show(_ intent: Intent) {
        switch intent {
        case .open: break
        case .useNtfySh: app.useNtfySh()
        case .addServer: app.sheet = .addServer
        }
        openWindow(id: WindowID.main)
        DockPolicy.bringForward()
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
