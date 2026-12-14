import SwiftData
import SwiftUI

struct EditTopicSheet: View {
    let topicID: UUID
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @Query private var matches: [Topic]
    @Query private var servers: [Server]
    @State private var displayName = ""
    @State private var glyph = Topic.defaultGlyph
    @State private var minPriority = 1
    @State private var reservation = ""
    @State private var loaded = false
    @State private var working = false
    @State private var error: String?

    init(topicID: UUID) {
        self.topicID = topicID
        _matches = Query(filter: #Predicate<Topic> { $0.id == topicID })
    }

    var body: some View {
        if let topic = matches.first {
            let server = servers.first { $0.id == topic.serverID }
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Edit Topic").font(.headline)
                    Text("#\(topic.name) on \(server?.name ?? "")").foregroundStyle(.secondary)
                }
                .padding([.horizontal, .top], 20)
                Form {
                    TextField("Display name", text: $displayName, prompt: Text(topic.name))
                    LabeledContent("Icon") {
                        GlyphPicker(selection: $glyph)
                    }
                    Picker("Notify for", selection: $minPriority) {
                        ForEach(PriorityLevel.all, id: \.value) { level in
                            Text(level.title).tag(level.value)
                        }
                    }
                    if let server, server.auth != .none, server.reservationsEnabled || !topic.reservation.isEmpty {
                        Picker("Reservation", selection: $reservation) {
                            Text("Not reserved").tag("")
                            ForEach(Reservation.options, id: \.value) { option in
                                Text(option.title).tag(option.value)
                            }
                            if !topic.reservation.isEmpty && !Reservation.options.contains(where: { $0.value == topic.reservation }) {
                                Text(Reservation.title(topic.reservation)).tag(topic.reservation)
                            }
                        }
                    }
                    if server?.syncSubscriptions == true {
                        Text("The display name syncs to your ntfy account.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .formStyle(.grouped)
                .disabled(working)
                if let error {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 20)
                        .padding(.top, 8)
                }
                HStack {
                    if working { ProgressView().controlSize(.small) }
                    Spacer()
                    Button("Cancel", role: .cancel) { dismiss() }
                        .keyboardShortcut(.cancelAction)
                    Button("Save") { save(topic) }
                        .buttonStyle(.glassProminent)
                        .keyboardShortcut(.defaultAction)
                        .disabled(working)
                }
                .padding(20)
            }
            .frame(width: 460)
            .onAppear {
                guard !loaded else { return }
                loaded = true
                displayName = topic.displayName
                glyph = topic.glyph
                minPriority = topic.minPriority
                reservation = topic.reservation
            }
        } else {
            ContentUnavailableView("Topic Removed", systemImage: "number")
                .frame(width: 360, height: 200)
                .onAppear { dismiss() }
        }
    }

    private func save(_ topic: Topic) {
        app.library.updateTopic(topic, displayName: displayName, glyph: glyph, minPriority: minPriority)
        guard reservation != topic.reservation else {
            dismiss()
            return
        }
        working = true
        error = nil
        Task {
            defer { working = false }
            do {
                try await app.syncer.reserve(topic, everyone: reservation.isEmpty ? nil : reservation)
                dismiss()
            } catch {
                self.error = "Saved, but the reservation change failed: \(error.localizedDescription)"
            }
        }
    }
}
