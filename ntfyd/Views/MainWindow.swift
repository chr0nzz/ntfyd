import SwiftData
import SwiftUI

struct MainWindow: View {
    @Environment(AppModel.self) private var app
    @Query private var servers: [Server]
    @State private var selection: SidebarItem? = .inbox(.all)
    @State private var message: String?
    @State private var query = ""
    @State private var pendingMessage: String?

    private var contextTopic: UUID? {
        if case let .topic(id) = selection { return id }
        if let message, let stored = app.library.message(key: message) { return stored.topicID }
        return nil
    }

    private func applyRoute() {
        guard let route = app.route else { return }
        app.route = nil
        query = ""
        pendingMessage = route.message
        selection = route.item
        message = route.message
        Task { @MainActor in
            message = route.message
            pendingMessage = nil
        }
    }

    var body: some View {
        @Bindable var app = app
        NavigationSplitView {
            Sidebar(selection: $selection)
        } content: {
            MessageList(scope: selection ?? .inbox(.all), query: query, selection: $message)
                .id(selection)
        } detail: {
            if servers.isEmpty {
                EmptyServers(onUseNtfySh: app.useNtfySh, onAddServer: { app.sheet = .addServer })
            } else {
                MessageDetail(key: message)
                    .safeAreaInset(edge: .bottom) {
                        if let contextTopic {
                            QuickComposeBar(topicID: contextTopic)
                                .id(contextTopic)
                        }
                    }
            }
        }
        .frame(minWidth: 900, minHeight: 520)
        .searchable(text: $query, placement: .sidebar, prompt: "Search")
        .focusedSceneValue(\.messageKey, message)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("New Message", systemImage: "square.and.pencil") {
                    app.sheet = .compose(topicID: contextTopic, text: "")
                }
                .disabled(servers.isEmpty)
            }
            ToolbarItem(placement: .primaryAction) {
                Menu("Add", systemImage: "plus") {
                    Button("Subscribe to Topic…") { app.sheet = .subscribe(serverID: nil) }
                        .disabled(servers.isEmpty)
                    Button("Add Server…") { app.sheet = .addServer }
                }
            }
        }
        .sheet(item: $app.sheet) { sheet in
            switch sheet {
            case .addServer:
                AddServerSheet { id in
                    app.sheet = .subscribe(serverID: id)
                }
            case let .subscribe(serverID):
                SubscribeSheet(preferred: serverID) { topicID in
                    selection = .topic(topicID)
                }
            case let .compose(topicID, text):
                ComposeSheet(preferred: topicID ?? contextTopic, initialText: text)
            case let .editTopic(id):
                EditTopicSheet(topicID: id)
            }
        }
        .onChange(of: selection) {
            if pendingMessage == nil { message = nil }
        }
        .onAppear(perform: applyRoute)
        .onChange(of: app.route) { applyRoute() }
    }
}
