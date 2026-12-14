import Foundation
import Testing
@testable import ntfyd

struct PublishTests {
    private func draft() -> PublishDraft {
        var draft = PublishDraft(topic: "alerts")
        draft.message = "Planned reboot at **11 PM**"
        draft.title = "Router reboot"
        draft.markdown = true
        draft.priority = 4
        draft.tags = " warning, router ,, "
        draft.click = "https://status.example.com"
        draft.delivery = .after("30m")
        draft.actions = [
            DraftAction(kind: .view, label: "Status", url: "https://status.example.com"),
            DraftAction(kind: .http, label: "Cancel", url: "https://hooks.example.com/cancel", method: "put", body: "{}", clear: true),
            DraftAction(kind: .copy, label: "Copy id", value: "42"),
        ]
        return draft
    }

    @Test func jsonPayload() throws {
        let json = PublishRequest.json(draft())
        #expect(json["topic"] as? String == "alerts")
        #expect(json["title"] as? String == "Router reboot")
        #expect(json["priority"] as? Int == 4)
        #expect(json["tags"] as? [String] == ["warning", "router"])
        #expect(json["markdown"] as? Bool == true)
        #expect(json["delay"] as? String == "30m")
        let actions = try #require(json["actions"] as? [[String: Any]])
        #expect(actions.count == 3)
        #expect(actions[1]["method"] as? String == "PUT")
        #expect(actions[1]["clear"] as? Bool == true)
        #expect(actions[2]["value"] as? String == "42")
        #expect(actions[0]["clear"] == nil)
    }

    @Test func defaultsAreOmitted() {
        var plain = PublishDraft(topic: "alerts")
        plain.message = "hi"
        let json = PublishRequest.json(plain)
        #expect(Set(json.keys) == ["topic", "message"])
    }

    @Test func deliveryParameters() {
        #expect(Delivery.now.parameter == nil)
        #expect(Delivery.after("1h").parameter == "1h")
        #expect(Delivery.at(Date(timeIntervalSince1970: 1765700000)).parameter == "1765700000")
    }

    @Test func headerEncoding() {
        #expect(PublishRequest.encode("Router reboot") == "Router reboot")
        #expect(PublishRequest.encode("Café ☕") == "=?UTF-8?B?" + Data("Café ☕".utf8).base64EncodedString() + "?=")
        #expect(PublishRequest.encode("=?x") != "=?x")
        #expect(PublishRequest.encode("a\tb").hasPrefix("=?UTF-8?B?"))
    }

    @Test func uploadHeaders() {
        var file = draft()
        file.file = URL(fileURLWithPath: "/tmp/report.pdf")
        file.message = "line one\nline two"
        let headers = PublishRequest.headers(file)
        #expect(headers["X-Message"] == "line one\\nline two")
        #expect(headers["X-Priority"] == "4")
        #expect(headers["X-Tags"] == "warning,router")
        #expect(headers["X-Markdown"] == "yes")
        #expect(headers["X-Delay"] == "30m")
        #expect(headers["X-Filename"] == "report.pdf")
        #expect(headers["X-Actions"]?.hasPrefix("[") == true)
        file.filename = "renamed.pdf"
        #expect(PublishRequest.headers(file)["X-Filename"] == "renamed.pdf")
    }

    @Test func expectedMessages() {
        var file = PublishDraft(topic: "t")
        file.file = URL(fileURLWithPath: "/tmp/a.txt")
        #expect(file.expectedMessage == "You received a file: a.txt")
        file.message = "see attached"
        #expect(file.expectedMessage == "see attached")
        #expect(PublishDraft(topic: "t").expectedMessage == "triggered")
    }

    @Test func validation() {
        #expect(throws: DraftError.topic) { try PublishRequest.validate(PublishDraft(topic: "bad topic")) }
        #expect(throws: DraftError.empty) { try PublishRequest.validate(PublishDraft(topic: "ok")) }
        var bad = PublishDraft(topic: "ok")
        bad.message = "x"
        bad.click = "file:///etc"
        #expect(throws: DraftError.click) { try PublishRequest.validate(bad) }
        bad.click = ""
        bad.attachURL = "ftp://x"
        #expect(throws: DraftError.attach) { try PublishRequest.validate(bad) }
        bad.attachURL = ""
        bad.actions = [DraftAction(kind: .view, label: "", url: "https://x.example")]
        #expect(throws: DraftError.action(0)) { try PublishRequest.validate(bad) }
        bad.actions = [DraftAction(kind: .copy, label: "Copy", value: "")]
        #expect(throws: DraftError.action(0)) { try PublishRequest.validate(bad) }
        bad.actions = Array(repeating: DraftAction(kind: .view, label: "a", url: "https://x.example"), count: 4)
        #expect(throws: DraftError.tooManyActions) { try PublishRequest.validate(bad) }
        #expect(throws: Never.self) { try PublishRequest.validate(draft()) }
    }

    @Test func curlForJson() {
        var message = PublishDraft(topic: "alerts")
        message.message = "it's down"
        let curl = PublishRequest.curl(message, base: URL(string: "https://ntfy.example.com")!, auth: .token, username: "")
        #expect(curl == """
        curl \\
          -H "Authorization: Bearer $NTFY_TOKEN" \\
          -d '{"message":"it'\\''s down","topic":"alerts"}' \\
          'https://ntfy.example.com'
        """)
        #expect(!curl.contains("tk_"))
    }

    @Test func curlForFileAndBasic() {
        var upload = PublishDraft(topic: "alerts")
        upload.file = URL(fileURLWithPath: "/tmp/my file.log")
        let curl = PublishRequest.curl(upload, base: URL(string: "http://10.0.0.5/ntfy")!, auth: .basic, username: "phil")
        #expect(curl.contains("-u 'phil:'\"$NTFY_PASSWORD\""))
        #expect(curl.contains("-T '/tmp/my file.log'"))
        #expect(curl.contains("-H 'X-Filename: my file.log'"))
        #expect(curl.hasSuffix("'http://10.0.0.5/ntfy/alerts'"))
    }
}
