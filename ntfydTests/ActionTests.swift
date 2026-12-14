import Foundation
import Testing
@testable import ntfyd

struct ActionTests {
    private func action(_ kind: String, url: String? = "https://ci.example.com/retry", method: String? = nil, headers: [String: String]? = nil, body: String? = nil, value: String? = nil) -> NtfyAction {
        NtfyAction(action: kind, label: "Go", url: url, method: method, headers: headers, body: body, value: value, clear: nil)
    }

    @Test func supportedKinds() {
        #expect(ActionRunner.isSupported(action("view")))
        #expect(ActionRunner.isSupported(action("VIEW", url: "mailto:a@example.com")))
        #expect(ActionRunner.isSupported(action("http")))
        #expect(!ActionRunner.isSupported(action("http", url: "mailto:a@example.com")))
        #expect(ActionRunner.isSupported(action("copy", url: nil, value: "123456")))
        #expect(!ActionRunner.isSupported(action("copy", url: nil, value: "")))
        #expect(!ActionRunner.isSupported(action("broadcast")))
        #expect(!ActionRunner.isSupported(action("view", url: "file:///etc/hosts")))
        #expect(!ActionRunner.isSupported(action("teleport")))
    }

    @Test func defaultMethodIsPost() throws {
        let request = try ActionRunner.request(for: action("http", body: "x"))
        #expect(request.httpMethod == "POST")
        #expect(request.httpBody == Data("x".utf8))
    }

    @Test func methodIsNormalized() throws {
        #expect(try ActionRunner.request(for: action("http", method: "put")).httpMethod == "PUT")
        #expect(try ActionRunner.request(for: action("http", method: "P O S T")).httpMethod == "POST")
    }

    @Test func getHasNoBody() throws {
        #expect(try ActionRunner.request(for: action("http", method: "GET", body: "x")).httpBody == nil)
    }

    @Test func headersAreFiltered() throws {
        let request = try ActionRunner.request(for: action("http", headers: ["X-Token": "abc", "Bad Name": "x", "X-Inject": "a\r\nHost: evil"]))
        #expect(request.value(forHTTPHeaderField: "X-Token") == "abc")
        #expect(request.value(forHTTPHeaderField: "Bad Name") == nil)
        #expect(request.value(forHTTPHeaderField: "X-Inject") == nil)
    }

    @Test func rejectsNonWebURL() {
        #expect(throws: ActionError.invalidURL) { try ActionRunner.request(for: action("http", url: "file:///tmp/x")) }
        #expect(throws: ActionError.invalidURL) { try ActionRunner.request(for: action("http", url: nil)) }
    }

    @Test func decodesCopyValue() throws {
        let event = try JSONDecoder().decode(NtfyEvent.self, from: Data(#"{"id":"a","time":1,"event":"message","topic":"t","actions":[{"action":"copy","label":"Copy code","value":"482913"}]}"#.utf8))
        #expect(event.actions?.first?.value == "482913")
    }
}

struct AttachmentTests {
    @Test func images() {
        #expect(AttachmentLoader.isImage(NtfyAttachment(name: "x.bin", url: "", type: "image/png")))
        #expect(!AttachmentLoader.isImage(NtfyAttachment(name: "x.png", url: "", type: "text/plain")))
        #expect(AttachmentLoader.isImage(NtfyAttachment(name: "front.JPG", url: "", type: nil)))
        #expect(!AttachmentLoader.isImage(NtfyAttachment(name: "build.log", url: "", type: nil)))
    }

    @Test func expiry() {
        let now = Date(timeIntervalSince1970: 1000)
        #expect(AttachmentLoader.isExpired(NtfyAttachment(name: "", url: "", expires: 999), now: now))
        #expect(!AttachmentLoader.isExpired(NtfyAttachment(name: "", url: "", expires: 1001), now: now))
        #expect(!AttachmentLoader.isExpired(NtfyAttachment(name: "", url: "", expires: nil), now: now))
        #expect(!AttachmentLoader.isExpired(NtfyAttachment(name: "", url: "", expires: 0), now: now))
    }

    @Test func safeNames() {
        #expect(AttachmentLoader.safeName("build.log") == "build.log")
        #expect(AttachmentLoader.safeName("../../etc/passwd") == "passwd")
        #expect(AttachmentLoader.safeName("a:b.txt") == "a-b.txt")
        #expect(AttachmentLoader.safeName("") == "attachment")
        #expect(AttachmentLoader.safeName("..") == "attachment")
        #expect(AttachmentLoader.safeName(".hidden") == "hidden")
    }

    @Test func uniqueNames() throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: "ntfyd-tests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        #expect(AttachmentLoader.uniqueURL(in: dir, name: "a.txt").lastPathComponent == "a.txt")
        try Data().write(to: dir.appending(path: "a.txt"))
        #expect(AttachmentLoader.uniqueURL(in: dir, name: "a.txt").lastPathComponent == "a 2.txt")
        try Data().write(to: dir.appending(path: "a 2.txt"))
        #expect(AttachmentLoader.uniqueURL(in: dir, name: "a.txt").lastPathComponent == "a 3.txt")
        try Data().write(to: dir.appending(path: "notes"))
        #expect(AttachmentLoader.uniqueURL(in: dir, name: "notes").lastPathComponent == "notes 2")
    }
}
