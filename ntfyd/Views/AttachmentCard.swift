import AppKit
import SwiftUI

struct AttachmentCard: View {
    let attachment: NtfyAttachment
    @State private var saving = false
    @State private var saved: URL?
    @State private var error: String?

    var body: some View {
        let url = SafeURL.web(attachment.url)
        let expired = AttachmentLoader.isExpired(attachment)
        VStack(alignment: .leading, spacing: 10) {
            if let url, !expired, AttachmentLoader.isImage(attachment), (attachment.size ?? 0) <= AttachmentLoader.inlineLimit {
                AttachmentImage(url: url)
            }
            HStack(spacing: 12) {
                Image(systemName: AttachmentLoader.isImage(attachment) ? "photo" : "doc")
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .frame(width: 36, height: 42)
                    .background(.quaternary, in: .rect(cornerRadius: 6))
                VStack(alignment: .leading, spacing: 2) {
                    Text(attachment.name.isEmpty ? "Attachment" : attachment.name)
                        .fontWeight(.semibold)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Text(subtitle(expired: expired))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                if saving {
                    ProgressView().controlSize(.small)
                }
                if let saved {
                    Button("Show in Finder", systemImage: "folder") {
                        NSWorkspace.shared.activateFileViewerSelecting([saved])
                    }
                    .labelStyle(.iconOnly)
                    .help("Show in Finder")
                }
                Button("Open", systemImage: "arrow.up.forward.square") {
                    if let url { NSWorkspace.shared.open(url) }
                }
                .labelStyle(.iconOnly)
                .help("Open in browser")
                .disabled(url == nil || expired)
                Button("Download", systemImage: "arrow.down.circle") { save() }
                    .labelStyle(.iconOnly)
                    .help("Save to Downloads")
                    .disabled(url == nil || expired || saving)
            }
            .buttonStyle(.borderless)
            .padding(10)
            .background(.quaternary.opacity(0.4), in: .rect(cornerRadius: 12))
            if let error {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(.red)
            }
        }
        .frame(maxWidth: 460, alignment: .leading)
    }

    private func subtitle(expired: Bool) -> String {
        var parts: [String] = []
        if let size = attachment.size, size > 0 {
            parts.append(Int64(size).formatted(.byteCount(style: .file)))
        }
        if expired {
            parts.append("expired")
        } else if let expires = attachment.expires, expires > 0 {
            let date = Date(timeIntervalSince1970: TimeInterval(expires))
            parts.append("expires " + date.formatted(.relative(presentation: .named)))
        }
        return parts.joined(separator: " · ")
    }

    private func save() {
        saving = true
        error = nil
        Task {
            defer { saving = false }
            do {
                saved = try await AttachmentLoader.save(attachment, to: AttachmentLoader.downloads)
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}

struct AttachmentImage: View {
    let url: URL
    @State private var image: NSImage?
    @State private var failed = false

    var body: some View {
        Group {
            if let image {
                Image(nsImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(maxHeight: 300, alignment: .leading)
                    .clipShape(.rect(cornerRadius: 10))
                    .onTapGesture { NSWorkspace.shared.open(url) }
                    .help("Open in browser")
            } else if !failed {
                RoundedRectangle(cornerRadius: 10)
                    .fill(.quaternary.opacity(0.4))
                    .frame(height: 160)
                    .overlay { ProgressView().controlSize(.small) }
            }
        }
        .task(id: url) {
            image = nil
            failed = false
            do {
                let data = try await AttachmentLoader.data(url)
                image = NSImage(data: data)
                failed = image == nil
            } catch {
                failed = true
            }
        }
    }
}
