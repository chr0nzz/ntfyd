import Foundation
import Testing
@testable import ntfyd

struct DecodingTests {
    private func decode(_ json: String) throws -> NtfyEvent {
        try JSONDecoder().decode(NtfyEvent.self, from: Data(json.utf8))
    }

    @Test func fullMessage() throws {
        let event = try decode("""
        {"id":"xQc7pEe5c97X","time":1765660812,"expires":1765704012,"event":"message","topic":"deploys","sequence_id":"build-42",\
        "title":"Build failed","message":"pipeline #42","priority":5,"tags":["x","ci"],"click":"https://ci.example.com/42",\
        "content_type":"text/markdown","attachment":{"name":"build.log","url":"https://ntfy.sh/file/a.log","type":"text/plain","size":1024,"expires":1765704012},\
        "actions":[{"action":"view","label":"Open job","url":"https://ci.example.com/42"},{"action":"http","label":"Retry","url":"https://ci.example.com/42/retry","method":"POST","headers":{"X-Token":"1"},"clear":true}]}
        """)
        #expect(event.event == .message)
        #expect(event.sequence == "build-42")
        #expect(event.priority == 5)
        #expect(event.tags == ["x", "ci"])
        #expect(event.contentType == "text/markdown")
        #expect(event.attachment?.size == 1024)
        #expect(event.actions?.count == 2)
        #expect(event.actions?.last?.clear == true)
    }

    @Test func sequenceFallsBackToID() throws {
        let event = try decode(#"{"id":"abc","time":1,"event":"message","topic":"t","message":"hi"}"#)
        #expect(event.sequence == "abc")
    }

    @Test func unknownEventKind() throws {
        let event = try decode(#"{"id":"abc","time":1,"event":"something_new","topic":"t"}"#)
        #expect(event.event == .unknown)
    }

    @Test func clearAndDeleteEvents() throws {
        #expect(try decode(#"{"id":"a","time":1,"event":"message_clear","topic":"t","sequence_id":"s"}"#).event == .messageClear)
        #expect(try decode(#"{"id":"a","time":1,"event":"message_delete","topic":"t","sequence_id":"s"}"#).event == .messageDelete)
    }

    @Test func badActionsDoNotDropTheMessage() throws {
        let event = try decode(#"{"id":"a","time":1,"event":"message","topic":"t","message":"m","actions":[{"action":"view","label":"Ok","url":"https://x"},{"nonsense":true}]}"#)
        #expect(event.message == "m")
        #expect(event.actions?.count == 1)
    }

    @Test func wrongTypesAreTolerated() throws {
        let event = try decode(#"{"id":"a","time":1,"event":"message","topic":"t","message":"m","priority":"high","tags":"nope"}"#)
        #expect(event.priority == nil)
        #expect(event.tags == nil)
        #expect(NtfyEvent.clampPriority(event.priority) == 3)
    }

    @Test func clampPriority() {
        #expect(NtfyEvent.clampPriority(0) == 1)
        #expect(NtfyEvent.clampPriority(9) == 5)
        #expect(NtfyEvent.clampPriority(4) == 4)
    }

    @Test func knownServerErrors() {
        let attachments = Data(#"{"code":40014,"http":400,"error":"invalid request: attachments not allowed"}"#.utf8)
        #expect(NtfyServerError.message(from: attachments).hasPrefix("This server doesn't accept attachments"))
        let other = Data(#"{"code":40099,"http":400,"error":"invalid request: something odd"}"#.utf8)
        #expect(NtfyServerError.message(from: other) == "Something odd")
        #expect(ClientError.http(400, "Something odd").localizedDescription == "Something odd")
        #expect(ClientError.http(400, "").localizedDescription == "HTTP 400")
    }

    @Test func serverErrorMessage() {
        let data = Data(#"{"code":40101,"http":401,"error":"unauthorized"}"#.utf8)
        #expect(NtfyServerError.message(from: data) == "Unauthorized")
        #expect(ClientError.http(401, "Unauthorized").localizedDescription == "Unauthorized")
        #expect(NtfyServerError.message(from: Data("plain".utf8)) == "plain")
    }
}
