import Foundation

enum AttachmentLoader {
    static let inlineLimit = 15 * 1024 * 1024
    static let imageExtensions: Set<String> = ["png", "jpg", "jpeg", "gif", "webp", "heic", "heif", "bmp", "tiff"]

    static func isImage(_ attachment: NtfyAttachment) -> Bool {
        if let type = attachment.type?.lowercased(), !type.isEmpty {
            return type.hasPrefix("image/")
        }
        return imageExtensions.contains((attachment.name as NSString).pathExtension.lowercased())
    }

    static func isExpired(_ attachment: NtfyAttachment, now: Date = .now) -> Bool {
        guard let expires = attachment.expires, expires > 0 else { return false }
        return Date(timeIntervalSince1970: TimeInterval(expires)) <= now
    }

    static func safeName(_ name: String) -> String {
        let last = (name as NSString).lastPathComponent
        let cleaned = last
            .components(separatedBy: CharacterSet(charactersIn: "/:\\").union(.controlCharacters))
            .joined(separator: "-")
            .trimmingCharacters(in: CharacterSet.whitespaces.union(CharacterSet(charactersIn: ".")))
        return cleaned.isEmpty ? "attachment" : String(cleaned.prefix(200))
    }

    static func uniqueURL(in directory: URL, name: String) -> URL {
        let safe = safeName(name)
        let base = (safe as NSString).deletingPathExtension
        let ext = (safe as NSString).pathExtension
        var candidate = directory.appending(path: safe)
        var counter = 2
        while FileManager.default.fileExists(atPath: candidate.path(percentEncoded: false)) {
            let next = ext.isEmpty ? "\(base) \(counter)" : "\(base) \(counter).\(ext)"
            candidate = directory.appending(path: next)
            counter += 1
        }
        return candidate
    }

    private static func download(_ url: URL) async throws -> URL {
        let file: URL
        let response: URLResponse
        do {
            (file, response) = try await NtfyClient.session.download(from: url)
        } catch let error as URLError {
            throw ClientError.unreachable(error.localizedDescription)
        }
        guard let http = response as? HTTPURLResponse else { throw ClientError.badResponse }
        guard (200..<300).contains(http.statusCode) else {
            try? FileManager.default.removeItem(at: file)
            throw ClientError.http(http.statusCode, "")
        }
        return file
    }

    static func data(_ url: URL, limit: Int = inlineLimit) async throws -> Data {
        let file = try await download(url)
        defer { try? FileManager.default.removeItem(at: file) }
        let size = (try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        guard size <= limit else { throw ClientError.badResponse }
        return try Data(contentsOf: file)
    }

    static func save(_ attachment: NtfyAttachment, to directory: URL) async throws -> URL {
        guard let url = SafeURL.web(attachment.url) else { throw ActionError.invalidURL }
        let file = try await download(url)
        let destination = uniqueURL(in: directory, name: attachment.name)
        do {
            try FileManager.default.moveItem(at: file, to: destination)
        } catch {
            try? FileManager.default.removeItem(at: file)
            throw error
        }
        return destination
    }

    static var downloads: URL {
        FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first ?? FileManager.default.temporaryDirectory
    }
}
