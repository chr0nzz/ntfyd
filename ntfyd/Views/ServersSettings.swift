import SwiftData
import SwiftUI

struct ServersSettings: View {
    @Environment(AppModel.self) private var app
    @Query(sort: [SortDescriptor(\Server.order), SortDescriptor(\Server.createdAt)]) private var servers: [Server]
    @State private var selection: UUID?
    @State private var adding = false
    @State private var confirmRemove = false

    var body: some View {
        ScrollView {
            panes
                .frame(height: 440)
        }
        .scrollDisabled(true)
        .frame(height: 440)
        .onAppear { selection = selection ?? servers.first?.id }
        .sheet(isPresented: $adding) {
            AddServerSheet { id in selection = id }
                .environment(app)
        }
        .confirmationDialog("Remove \(servers.first { $0.id == selection }?.name ?? "server")?", isPresented: $confirmRemove) {
            Button("Remove Server", role: .destructive) {
                if let selection { app.library.removeServer(selection) }
                selection = servers.first { $0.id != selection }?.id
            }
        } message: {
            Text("Its topics and messages are removed from this Mac, and the sign in is deleted from the Keychain.")
        }
    }

    private var panes: some View {
        HStack(alignment: .top, spacing: 0) {
            VStack(spacing: 0) {
                List(selection: $selection) {
                    ForEach(Array(servers.enumerated()), id: \.element.id) { index, server in
                        HStack(spacing: 10) {
                            ServerAvatar(name: server.name, index: index, size: 28)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(server.name).fontWeight(.semibold).lineLimit(1)
                                HStack(spacing: 5) {
                                    StatusDot(state: app.hub.state(for: server.id))
                                    Text("\(server.host) · \(server.auth == .none ? "Anonymous" : server.username)")
                                        .lineLimit(1)
                                }
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            }
                        }
                        .padding(.vertical, 4)
                        .tag(server.id)
                    }
                }
                .listStyle(.bordered)
                .scrollContentBackground(.hidden)
                .background(.background.secondary)
                ListButtonBar(
                    onAdd: { adding = true },
                    onRemove: { confirmRemove = true },
                    canRemove: selection != nil
                )
            }
            .clipShape(.rect(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(.separator))
            .frame(width: 230)
            .padding([.leading, .vertical], 20)
            Group {
                if let server = servers.first(where: { $0.id == selection }), let index = servers.firstIndex(where: { $0.id == selection }) {
                    ServerDetail(server: server, index: index)
                        .id(server.id)
                } else {
                    ContentUnavailableView("No Server Selected", systemImage: "server.rack", description: Text(servers.isEmpty ? "Add ntfy.sh or your own server." : "Pick a server on the left."))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.top, 20)
        }
    }
}

struct ServerAvatar: View {
    let name: String
    let index: Int
    var size: CGFloat = 30

    static let palette: [Color] = [.blue, .purple, .orange, .teal, .pink, .indigo, .green, .brown]

    static func color(_ index: Int) -> Color {
        palette[((index % palette.count) + palette.count) % palette.count]
    }

    var body: some View {
        Text(name.first.map { String($0).uppercased() } ?? "?")
            .font(.system(size: size * 0.45, weight: .bold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(Self.color(index).gradient, in: .rect(cornerRadius: size * 0.27))
    }
}

private struct ServerDetail: View {
    @Bindable var server: Server
    let index: Int
    @Environment(AppModel.self) private var app
    @Query private var topics: [Topic]
    @State private var name = ""
    @State private var signingIn = false
    @State private var signingOut = false

    init(server: Server, index: Int) {
        self.server = server
        self.index = index
        let id = server.id
        _topics = Query(filter: #Predicate<Topic> { $0.serverID == id })
    }

    var body: some View {
        Form {
            Section {
                HStack(spacing: 10) {
                    ServerAvatar(name: server.name, index: index, size: 26)
                    TextField("Name", text: $name)
                        .textFieldStyle(.plain)
                        .font(.headline)
                        .onSubmit { app.library.rename(server, name) }
                }
                LabeledContent("URL") {
                    Text(server.baseURL).textSelection(.enabled)
                }
                LabeledContent("Signed in as") {
                    HStack {
                        if server.auth == .none {
                            Text("Anonymous").foregroundStyle(.secondary)
                            Button("Sign In…") { signingIn = true }
                        } else {
                            Text(server.role.isEmpty ? server.username : "\(server.username) · \(server.role)")
                                .foregroundStyle(.secondary)
                            Button("Change…") { signingIn = true }
                            Button("Sign Out") { signOut() }
                                .disabled(signingOut)
                        }
                    }
                }
                LabeledContent("Topics") {
                    let reserved = topics.filter { !$0.reservation.isEmpty }.count
                    Text(reserved > 0 ? "\(topics.count) subscribed · \(reserved) reserved" : "\(topics.count) subscribed")
                        .foregroundStyle(.secondary)
                }
            }
            if server.auth != .none {
                Section {
                    Toggle(isOn: Binding(get: { server.syncSubscriptions }, set: { app.library.setSyncSubscriptions(server, $0) })) {
                        Text("Sync subscriptions with account")
                        Text("Topics added in the ntfy web or phone apps show up here.")
                    }
                    Toggle(isOn: Binding(get: { server.syncRead }, set: { app.library.setSyncRead(server, $0) })) {
                        Text("Sync read state")
                        Text("Marking read clears the message on the server. Needs ntfy 2.16 or newer.")
                    }
                    if !server.syncError.isEmpty {
                        Label(server.syncError, systemImage: "exclamationmark.triangle.fill")
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }
                }
            }
            Section {
                LabeledContent("Connection") {
                    HStack {
                        StatusDot(state: app.hub.state(for: server.id))
                        Text(connection).foregroundStyle(.secondary).lineLimit(2)
                        Button("Reconnect") { app.hub.restart(server.id) }
                    }
                }
            }
        }
        .formStyle(.grouped)
        .contentMargins(.top, 0, for: .scrollContent)
        .onAppear { name = server.name }
        .onDisappear { app.library.rename(server, name) }
        .sheet(isPresented: $signingIn) {
            SignInSheet(server: server)
                .environment(app)
        }
    }

    private var connection: String {
        switch app.hub.state(for: server.id) {
        case let .connected(since): "Connected " + since.formatted(.relative(presentation: .named))
        case .connecting: "Connecting"
        case .idle: "No topics"
        case let .waiting(_, reason): reason
        case let .failed(reason): reason
        }
    }

    private func signOut() {
        signingOut = true
        Task {
            await app.library.signOut(server)
            signingOut = false
        }
    }
}

struct SignInSheet: View {
    let server: Server
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var auth: AuthKind = .basic
    @State private var username = ""
    @State private var password = ""
    @State private var token = ""
    @State private var working = false
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Sign In to \(server.name)").font(.headline)
                Text(server.baseURL).foregroundStyle(.secondary)
            }
            .padding([.horizontal, .top], 20)
            Form {
                Picker("Sign in", selection: $auth) {
                    Text("Password").tag(AuthKind.basic)
                    Text("Token").tag(AuthKind.token)
                }
                .pickerStyle(.segmented)
                if auth == .basic {
                    TextField("Username", text: $username)
                        .textContentType(.username)
                    SecureField("Password", text: $password)
                        .textContentType(.password)
                } else {
                    SecureField("Access token", text: $token, prompt: Text("tk_"))
                }
                if let error {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red)
                }
            }
            .formStyle(.grouped)
            .disabled(working)
            HStack {
                if working { ProgressView().controlSize(.small) }
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Sign In", action: signIn)
                    .buttonStyle(.glassProminent)
                    .keyboardShortcut(.defaultAction)
                    .disabled(working || (auth == .basic ? username.isEmpty || password.isEmpty : token.isEmpty))
            }
            .padding(20)
        }
        .frame(width: 420)
        .onAppear { username = server.username }
    }

    private func signIn() {
        guard let base = try? Endpoint.server(server.baseURL) else { return }
        working = true
        error = nil
        let probe = ServerProbe(base: base, auth: auth, username: username.trimmingCharacters(in: .whitespaces), password: password, token: token.trimmingCharacters(in: .whitespacesAndNewlines), label: "ntfyd on \(Host.current().localizedName ?? "Mac")")
        Task {
            defer { working = false }
            do {
                let result = try await probe.run()
                if server.auth == .token, server.issuedToken, let old = Keychain.get(server.id), old != result.secret {
                    try? await NtfyClient.revokeToken(base: base, token: old)
                }
                try app.library.signIn(server, result)
                let id = server.id
                Task { await app.syncer.sync(id) }
                dismiss()
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}

struct ListButtonBar: View {
    var onAdd: () -> Void
    var onRemove: () -> Void
    var canRemove: Bool

    var body: some View {
        HStack(spacing: 0) {
            Button(action: onAdd) {
                Image(systemName: "plus").frame(width: 28, height: 24)
            }
            .help("Add Server")
            Divider().frame(height: 16)
            Button(action: onRemove) {
                Image(systemName: "minus").frame(width: 28, height: 24)
            }
            .help("Remove Server")
            .disabled(!canRemove)
            Spacer()
        }
        .buttonStyle(.borderless)
        .contentShape(.rect)
        .background(.background.secondary)
        .overlay(alignment: .top) { Divider() }
    }
}
