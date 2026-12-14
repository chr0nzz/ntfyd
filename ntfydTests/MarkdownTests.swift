import Foundation
import Testing
@testable import ntfyd

struct MarkdownTests {
    @Test func paragraphsJoinLinesAndSplitOnBlank() {
        #expect(Markdown.blocks("one\ntwo\n\nthree") == [.paragraph("one\ntwo"), .paragraph("three")])
    }

    @Test func headings() {
        #expect(Markdown.blocks("# Title\n### Sub") == [.heading(level: 1, text: "Title"), .heading(level: 3, text: "Sub")])
        #expect(Markdown.blocks("#nospace") == [.paragraph("#nospace")])
    }

    @Test func lists() {
        #expect(Markdown.blocks("- a\n* b\n+ c") == [.bullets(["a", "b", "c"])])
        #expect(Markdown.blocks("3. x\n4) y") == [.numbered(start: 3, items: ["x", "y"])])
        #expect(Markdown.blocks("intro\n- a\n- b\nafter") == [.paragraph("intro"), .bullets(["a", "b"]), .paragraph("after")])
    }

    @Test func codeFenceKeepsIndentAndMarkdown() {
        #expect(Markdown.blocks("```\n  # not a heading\n- not a list\n```\nafter") == [.code("  # not a heading\n- not a list"), .paragraph("after")])
    }

    @Test func unclosedFence() {
        #expect(Markdown.blocks("```swift\nlet a = 1") == [.code("let a = 1")])
    }

    @Test func quoteAndRule() {
        #expect(Markdown.blocks("> a\n> b\n\n---\n* * *") == [.quote("a\nb"), .rule, .rule])
    }

    @Test func crlf() {
        #expect(Markdown.blocks("a\r\nb") == [.paragraph("a\nb")])
    }

    @Test func inlineFallsBackOnBadMarkdown() {
        #expect(String(Markdown.inline("**bold** text").characters) == "bold text")
        #expect(String(Markdown.inline("[x](").characters).contains("x"))
    }
}

@MainActor
struct PreviewBodyTests {
    @Test func markdownIsStrippedForPreviews() {
        let topic = Topic(serverID: UUID(), name: "ci")
        let message = StoredMessage(event: NtfyEvent(id: "1", time: 1, topic: "ci", message: "Pipeline **#482** on `main` failed"), topic: topic)
        message.contentType = "text/markdown"
        #expect(message.previewBody == "Pipeline #482 on main failed")
        message.contentType = ""
        #expect(message.previewBody == "Pipeline **#482** on `main` failed")
    }
}
