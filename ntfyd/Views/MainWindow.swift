import SwiftUI

struct MainWindow: View {
    @State private var selection: Inbox? = .all

    var body: some View {
        NavigationSplitView {
            List(selection: $selection) {
                Section {
                    ForEach(Inbox.allCases) { inbox in
                        Label(inbox.title, systemImage: inbox.symbol)
                            .tag(inbox)
                    }
                }
            }
            .navigationSplitViewColumnWidth(min: 200, ideal: 240, max: 320)
            .safeAreaInset(edge: .bottom) {
                Button("Subscribe to Topic", systemImage: "plus") {}
                    .buttonStyle(.borderless)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                    .disabled(true)
            }
        } content: {
            Text("No messages")
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .navigationTitle(selection?.title ?? "ntfyd")
                .navigationSplitViewColumnWidth(min: 300, ideal: 380)
        } detail: {
            EmptyServers()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(minWidth: 900, minHeight: 520)
    }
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
