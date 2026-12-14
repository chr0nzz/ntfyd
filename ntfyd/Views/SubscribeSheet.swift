import SwiftData
import SwiftUI

struct SubscribeSheet: View {
    var preferred: UUID?
    var onSubscribed: (UUID) -> Void
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @Query(sort: [SortDescriptor(\Server.order), SortDescriptor(\Server.createdAt)]) private var servers: [Server]
    @State private var serverID: UUID?
    @State private var name = ""
    @State private var displayName = ""
    @State private var glyph = Topic.defaultGlyph
    @State private var history = UserDefaults.standard.string(forKey: Prefs.defaultHistory) ?? "all"
    @State private var minPriority = 1
    @State private var reserve = ""
    @State private var working = false
    @State private var error: String?


    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Subscribe to Topic").font(.headline)
                Text("Topics are public on servers without access control. Pick a name that is hard to guess.")
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding([.horizontal, .top], 20)
            Form {
                Picker("Server", selection: $serverID) {
                    ForEach(servers) { server in
                        Text(server.name).tag(Optional(server.id))
                    }
                }
                HStack {
                    TextField("Topic", text: $name, prompt: Text("alerts"))
                    Button("Random Name", systemImage: "dice", action: randomize)
                        .labelStyle(.iconOnly)
                        .buttonStyle(.borderless)
                        .help("Random name")
                }
                TextField("Display name", text: $displayName, prompt: Text("Optional"))
                LabeledContent("Icon") {
                    GlyphPicker(selection: $glyph)
                }
                Picker("History", selection: $history) {
                    Text("All").tag("all")
                    Text("Last 12 hours").tag("12h")
                    Text("Last 3 days").tag("3d")
                    Text("None").tag("none")
                }
                if let server = servers.first(where: { $0.id == serverID }), server.auth != .none, server.reservationsEnabled {
                    Picker("Reserve", selection: $reserve) {
                        Text("Don't reserve").tag("")
                        ForEach(Reservation.options, id: \.value) { option in
                            Text(option.title).tag(option.value)
                        }
                    }
                }
                Picker("Notify for", selection: $minPriority) {
                    ForEach(PriorityLevel.all, id: \.value) { level in
                        Text(level.title).tag(level.value)
                    }
                }
                if let error {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red)
                }
            }
            .formStyle(.grouped)
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                if working { ProgressView().controlSize(.small) }
                Button("Subscribe", action: subscribe)
                    .buttonStyle(.glassProminent)
                    .keyboardShortcut(.defaultAction)
                    .disabled(serverID == nil || name.isEmpty || working)
            }
            .padding(20)
        }
        .frame(width: 460)
        .onAppear {
            serverID = preferred ?? servers.first?.id
        }
    }

    private func randomize() {
        let alphabet = Array("abcdefghijkmnpqrstuvwxyz23456789")
        let suffix = String((0..<10).map { _ in alphabet.randomElement()! })
        let stem = name.split(separator: "-").first.map(String.init) ?? ""
        name = stem.isEmpty ? "ntfyd-\(suffix)" : "\(stem)-\(suffix)"
    }

    private func subscribe() {
        let topic = name.trimmingCharacters(in: .whitespaces)
        guard let serverID else { return }
        guard Endpoint.isValidTopic(topic) else {
            error = "Use up to 64 letters, numbers, dashes or underscores."
            return
        }
        guard !app.library.hasTopic(topic, serverID: serverID) else {
            error = "You are already subscribed to this topic."
            return
        }
        error = nil
        working = true
        Task {
            defer { working = false }
            do {
                let created = try app.library.addTopic(serverID: serverID, name: topic, displayName: displayName.trimmingCharacters(in: .whitespaces), glyph: glyph, history: history, minPriority: minPriority)
                if !reserve.isEmpty {
                    do {
                        try await app.syncer.reserve(created, everyone: reserve)
                    } catch {
                        self.error = "Subscribed, but the reservation failed: \(error.localizedDescription)"
                        return
                    }
                }
                dismiss()
                onSubscribed(created.id)
                await app.notifier.requestAuthorization()
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}

struct PriorityLevel {
    let value: Int
    let title: String

    static let all = [
        PriorityLevel(value: 1, title: "All messages"),
        PriorityLevel(value: 2, title: "Low and above"),
        PriorityLevel(value: 3, title: "Default and above"),
        PriorityLevel(value: 4, title: "High and urgent"),
        PriorityLevel(value: 5, title: "Urgent only"),
    ]
}

struct GlyphPicker: View {
    @Binding var selection: String

    static let glyphs = [
        "number", "bell", "video", "house", "exclamationmark.triangle", "paperplane",
        "externaldrive", "waveform.path.ecg", "server.rack", "shippingbox", "gearshape", "envelope",
        "cpu", "network", "lock.shield", "cloud", "bolt", "cart",
    ]

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.fixed(30), spacing: 4), count: 6), spacing: 4) {
            ForEach(Self.glyphs, id: \.self) { symbol in
                Button {
                    selection = symbol
                } label: {
                    Image(systemName: symbol)
                        .frame(width: 30, height: 30)
                        .foregroundStyle(selection == symbol ? AnyShapeStyle(.background) : AnyShapeStyle(.secondary))
                        .background(selection == symbol ? AnyShapeStyle(.tint) : AnyShapeStyle(.quaternary), in: .rect(cornerRadius: 8))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(symbol)
            }
        }
    }
}
