import SwiftData
import SwiftUI
import UniformTypeIdentifiers

struct ComposeSheet: View {
    var preferred: UUID?
    var initialText = ""
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @Query(sort: [SortDescriptor(\Server.order), SortDescriptor(\Server.createdAt)]) private var servers: [Server]
    @Query(sort: [SortDescriptor(\Topic.order), SortDescriptor(\Topic.createdAt)]) private var topics: [Topic]
    @State private var topicID: UUID?
    @State private var draft = PublishDraft(topic: "")
    @State private var delivery = DeliveryChoice.now
    @State private var customDate = Date().addingTimeInterval(3600)
    @State private var importing = false
    @State private var sending = false
    @State private var error: String?
    @State private var copied = false

    enum DeliveryChoice: String, CaseIterable, Identifiable {
        case now, thirty, hour, three, morning, custom

        var id: Self { self }

        var title: String {
            switch self {
            case .now: "Now"
            case .thirty: "In 30 minutes"
            case .hour: "In 1 hour"
            case .three: "In 3 hours"
            case .morning: "Tomorrow at 9 AM"
            case .custom: "Pick a time…"
            }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 3) {
                Text("New Message").font(.headline)
                Text("Sent with the server's sign in.").foregroundStyle(.secondary)
            }
            .padding([.horizontal, .top], 20)
            Form {
                Section {
                    Picker("To", selection: $topicID) {
                        ForEach(servers) { server in
                            Section(server.name) {
                                ForEach(topics.filter { $0.serverID == server.id }) { topic in
                                    Text(topic.title == topic.name ? "#\(topic.name)" : "\(topic.title) · #\(topic.name)").tag(Optional(topic.id))
                                }
                            }
                        }
                    }
                    TextField("Title", text: $draft.title, prompt: Text("Optional"))
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Message")
                        TextEditor(text: $draft.message)
                            .font(.body)
                            .frame(minHeight: 80, maxHeight: 160)
                            .scrollContentBackground(.hidden)
                            .padding(6)
                            .background(.background.secondary, in: .rect(cornerRadius: 8))
                        Toggle("Markdown", isOn: $draft.markdown)
                            .toggleStyle(.checkbox)
                    }
                    Picker("Priority", selection: $draft.priority) {
                        Text("Min").tag(1)
                        Text("Low").tag(2)
                        Text("Default").tag(3)
                        Text("High").tag(4)
                        Text("Urgent").tag(5)
                    }
                    .pickerStyle(.segmented)
                    TextField("Tags", text: $draft.tags, prompt: Text("warning, backup"))
                    TextField("Click URL", text: $draft.click, prompt: Text("https://"))
                }
                Section("Attachment") {
                    if let file = draft.file {
                        HStack {
                            Label(file.lastPathComponent, systemImage: "doc")
                                .lineLimit(1)
                                .truncationMode(.middle)
                            Spacer()
                            Button("Remove", systemImage: "xmark.circle.fill") { draft.file = nil }
                                .labelStyle(.iconOnly)
                                .buttonStyle(.borderless)
                        }
                    } else {
                        HStack {
                            TextField("URL", text: $draft.attachURL, prompt: Text("https://example.com/file.jpg"))
                            Button("Choose File…") { importing = true }
                        }
                    }
                    if draft.file != nil || !draft.attachURL.isEmpty {
                        TextField("File name", text: $draft.filename, prompt: Text(draft.file?.lastPathComponent ?? "Optional"))
                    }
                }
                Section("Delivery") {
                    Picker("Deliver", selection: $delivery) {
                        ForEach(DeliveryChoice.allCases) { choice in
                            Text(choice.title).tag(choice)
                        }
                    }
                    if delivery == .custom {
                        DatePicker("Time", selection: $customDate, in: Date().addingTimeInterval(60)...Date().addingTimeInterval(3 * 86400))
                    }
                }
                Section {
                    ForEach($draft.actions) { $action in
                        ActionEditor(action: $action) {
                            draft.actions.removeAll { $0.id == action.id }
                        }
                    }
                    if draft.actions.count < 3 {
                        Button("Add Action Button", systemImage: "plus") {
                            draft.actions.append(DraftAction())
                        }
                        .buttonStyle(.borderless)
                    }
                } header: {
                    Text("Action Buttons")
                }
            }
            .formStyle(.grouped)
            .disabled(sending)
            if let error {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 20)
                    .padding(.top, 12)
            }
            HStack {
                Button(copied ? "Copied" : "Copy as curl", systemImage: copied ? "checkmark" : "terminal", action: copyCurl)
                    .buttonStyle(.borderless)
                    .disabled(topicID == nil)
                Spacer()
                if sending { ProgressView().controlSize(.small) }
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Send", action: send)
                    .buttonStyle(.glassProminent)
                    .keyboardShortcut(.return, modifiers: .command)
                    .disabled(topicID == nil || sending)
            }
            .padding(20)
        }
        .frame(width: 540, height: 680)
        .fileImporter(isPresented: $importing, allowedContentTypes: [.item]) { result in
            if case let .success(url) = result {
                draft.file = url
                draft.attachURL = ""
            }
        }
        .onAppear {
            topicID = preferred ?? topics.first?.id
            if draft.message.isEmpty { draft.message = initialText }
        }
    }

    private var prepared: PublishDraft {
        var result = draft
        result.topic = topics.first { $0.id == topicID }?.name ?? ""
        result.delivery = switch delivery {
        case .now: .now
        case .thirty: .after("30m")
        case .hour: .after("1h")
        case .three: .after("3h")
        case .morning: .at(MuteOption.tomorrow.until().addingTimeInterval(3600))
        case .custom: .at(customDate)
        }
        return result
    }

    private func copyCurl() {
        guard let topicID, let target = try? app.library.target(topicID) else { return }
        Clipboard.copy(PublishRequest.curl(prepared, base: target.base, auth: target.server.auth, username: target.server.username))
        copied = true
        Task {
            try? await Task.sleep(for: .seconds(2))
            copied = false
        }
    }

    private func send() {
        guard let topicID else { return }
        let draft = prepared
        error = nil
        do {
            try PublishRequest.validate(draft)
        } catch {
            self.error = error.localizedDescription
            return
        }
        sending = true
        Task {
            defer { sending = false }
            do {
                try await app.library.publish(draft, topicID: topicID)
                dismiss()
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}

private struct ActionEditor: View {
    @Binding var action: DraftAction
    var onRemove: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Picker("Type", selection: $action.kind) {
                    Text("Open link").tag(ActionKind.view)
                    Text("HTTP request").tag(ActionKind.http)
                    Text("Copy text").tag(ActionKind.copy)
                }
                .labelsHidden()
                .fixedSize()
                TextField("Label", text: $action.label, prompt: Text("Label"))
                Button("Remove", systemImage: "minus.circle.fill", action: onRemove)
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                    .foregroundStyle(.secondary)
            }
            switch action.kind {
            case .copy:
                TextField("Text", text: $action.value, prompt: Text("Text to copy"))
            case .http:
                HStack {
                    Picker("Method", selection: $action.method) {
                        ForEach(["POST", "PUT", "GET", "DELETE"], id: \.self) { Text($0).tag($0) }
                    }
                    .labelsHidden()
                    .fixedSize()
                    TextField("URL", text: $action.url, prompt: Text("https://"))
                }
                TextField("Body", text: $action.body, prompt: Text("Optional"))
            default:
                TextField("URL", text: $action.url, prompt: Text("https://"))
            }
            Toggle("Mark read after use", isOn: $action.clear)
                .toggleStyle(.checkbox)
                .font(.caption)
        }
        .padding(.vertical, 4)
    }
}

struct QuickComposeBar: View {
    let topicID: UUID
    @Environment(AppModel.self) private var app
    @Query private var matches: [Topic]
    @State private var text = ""
    @State private var sending = false
    @State private var error: String?

    init(topicID: UUID) {
        self.topicID = topicID
        _matches = Query(filter: #Predicate<Topic> { $0.id == topicID })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let error {
                Text(error).font(.caption).foregroundStyle(.red).padding(.horizontal, 14)
            }
            HStack(spacing: 8) {
                Button("More Options", systemImage: "plus") {
                    app.sheet = .compose(topicID: topicID, text: text)
                    text = ""
                }
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .help("Title, priority, attachment and more")
                TextField("Message #\(matches.first?.name ?? "")", text: $text)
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
                    .frame(width: 26, height: 26)
                }
                .buttonStyle(.borderless)
                .foregroundStyle(.tint)
                .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || sending)
                .help("Send")
            }
            .padding(.leading, 14)
            .padding(.trailing, 6)
            .padding(.vertical, 5)
            .glassEffect(.regular, in: .capsule)
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 16)
    }

    private func send() {
        let message = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !message.isEmpty, !sending else { return }
        sending = true
        error = nil
        Task {
            defer { sending = false }
            do {
                try await app.library.publish(topicID: topicID, message: message)
                text = ""
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}
