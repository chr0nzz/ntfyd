import SwiftData
import SwiftUI

struct AddServerSheet: View {
    var onAdded: (UUID) -> Void
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var address = ""
    @State private var auth: AuthKind = .none
    @State private var username = ""
    @State private var password = ""
    @State private var token = ""
    @State private var importSubscriptions = true
    @State private var working = false
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Add Server").font(.headline)
                Text("ntfy.sh or any self hosted ntfy server.")
                    .foregroundStyle(.secondary)
            }
            .padding([.horizontal, .top], 20)
            Form {
                TextField("Name", text: $name, prompt: Text(Endpoint.normalize(address)?.host() ?? "Homelab"))
                TextField("Server URL", text: $address, prompt: Text("https://ntfy.example.com"))
                    .textContentType(.URL)
                Picker("Sign in", selection: $auth) {
                    Text("None").tag(AuthKind.none)
                    Text("Password").tag(AuthKind.basic)
                    Text("Token").tag(AuthKind.token)
                }
                .pickerStyle(.segmented)
                if auth == .basic {
                    TextField("Username", text: $username)
                        .textContentType(.username)
                    SecureField("Password", text: $password)
                        .textContentType(.password)
                }
                if auth == .token {
                    SecureField("Access token", text: $token, prompt: Text("tk_"))
                }
                if auth != .none {
                    Toggle(isOn: $importSubscriptions) {
                        Text("Sync subscriptions with this account")
                        Text("Imports your topics now and keeps them in step with the ntfy web app and phone apps.")
                    }
                    Text(auth == .basic ? "Your password is swapped for an access token, stored in the Keychain." : "Stored in the Keychain.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                if let error {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red)
                }
            }
            .formStyle(.grouped)
            .disabled(working)
            HStack {
                if working {
                    ProgressView().controlSize(.small)
                    Text("Connecting…").foregroundStyle(.secondary)
                }
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Add Server", action: add)
                    .buttonStyle(.glassProminent)
                    .keyboardShortcut(.defaultAction)
                    .disabled(!canAdd || working)
            }
            .padding(20)
        }
        .frame(width: 460)
    }

    private var canAdd: Bool {
        guard Endpoint.normalize(address) != nil else { return false }
        switch auth {
        case .none: return true
        case .basic: return !username.isEmpty && !password.isEmpty
        case .token: return !token.isEmpty
        }
    }

    private func add() {
        let base: URL
        do {
            base = try Endpoint.server(address)
        } catch {
            self.error = error.localizedDescription
            return
        }
        error = nil
        working = true
        let probe = ServerProbe(
            base: base,
            auth: auth,
            username: username.trimmingCharacters(in: .whitespaces),
            password: password,
            token: token.trimmingCharacters(in: .whitespacesAndNewlines),
            label: "ntfyd on \(Host.current().localizedName ?? "Mac")"
        )
        Task {
            defer { working = false }
            do {
                let result = try await probe.run()
                let title = name.trimmingCharacters(in: .whitespaces)
                let server = try app.library.addServer(
                    name: title.isEmpty ? (base.host() ?? base.absoluteString) : title,
                    base: base,
                    auth: result.auth,
                    username: result.username,
                    secret: result.secret,
                    syncSubscriptions: importSubscriptions
                )
                server.role = result.role
                server.issuedToken = result.issued
                await app.syncer.sync(server.id)
                let serverID = server.id
                let imported = (try? app.container.mainContext.fetchCount(FetchDescriptor<Topic>(predicate: #Predicate { $0.serverID == serverID }))) ?? 0
                dismiss()
                if imported == 0 { onAdded(server.id) }
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}
