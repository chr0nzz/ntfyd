import Foundation

enum MarkdownBlock: Equatable {
    case heading(level: Int, text: String)
    case paragraph(String)
    case bullets([String])
    case numbered(start: Int, items: [String])
    case code(String)
    case quote(String)
    case rule
}

enum Markdown {
    static func blocks(_ text: String) -> [MarkdownBlock] {
        var blocks: [MarkdownBlock] = []
        var paragraph: [String] = []
        var bullets: [String] = []
        var numbered: [String] = []
        var start = 1
        var quote: [String] = []
        var code: [String]?

        func flush() {
            if !paragraph.isEmpty {
                blocks.append(.paragraph(paragraph.joined(separator: "\n")))
                paragraph = []
            }
            if !bullets.isEmpty {
                blocks.append(.bullets(bullets))
                bullets = []
            }
            if !numbered.isEmpty {
                blocks.append(.numbered(start: start, items: numbered))
                numbered = []
            }
            if !quote.isEmpty {
                blocks.append(.quote(quote.joined(separator: "\n")))
                quote = []
            }
        }

        for line in text.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if var lines = code {
                if trimmed.hasPrefix("```") {
                    blocks.append(.code(lines.joined(separator: "\n")))
                    code = nil
                } else {
                    lines.append(line)
                    code = lines
                }
                continue
            }
            if trimmed.hasPrefix("```") {
                flush()
                code = []
                continue
            }
            if trimmed.isEmpty {
                flush()
                continue
            }
            if let match = trimmed.wholeMatch(of: /(#{1,6})\s+(.+)/) {
                flush()
                blocks.append(.heading(level: match.1.count, text: String(match.2)))
                continue
            }
            if trimmed.wholeMatch(of: /(\*\s*){3,}|(-\s*){3,}|(_\s*){3,}/) != nil {
                flush()
                blocks.append(.rule)
                continue
            }
            if let match = trimmed.wholeMatch(of: /[-*+]\s+(.+)/) {
                if bullets.isEmpty { flush() }
                bullets.append(String(match.1))
                continue
            }
            if let match = trimmed.wholeMatch(of: /(\d{1,9})[.)]\s+(.+)/) {
                if numbered.isEmpty {
                    flush()
                    start = Int(match.1) ?? 1
                }
                numbered.append(String(match.2))
                continue
            }
            if let match = trimmed.wholeMatch(of: />\s?(.*)/) {
                if quote.isEmpty { flush() }
                quote.append(String(match.1))
                continue
            }
            if !bullets.isEmpty || !numbered.isEmpty || !quote.isEmpty { flush() }
            paragraph.append(trimmed)
        }
        if let lines = code {
            blocks.append(.code(lines.joined(separator: "\n")))
        }
        flush()
        return blocks
    }

    static func inline(_ text: String) -> AttributedString {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        return (try? AttributedString(markdown: text, options: options)) ?? AttributedString(text)
    }

    static func plain(_ text: String) -> String {
        blocks(text).map { block -> String in
            switch block {
            case let .heading(_, text), let .paragraph(text), let .quote(text):
                String(inline(text).characters)
            case let .bullets(items):
                items.map { "• " + String(inline($0).characters) }.joined(separator: "\n")
            case let .numbered(start, items):
                items.enumerated().map { "\(start + $0.offset). " + String(inline($0.element).characters) }.joined(separator: "\n")
            case let .code(code):
                code
            case .rule:
                ""
            }
        }
        .filter { !$0.isEmpty }
        .joined(separator: "\n")
    }
}
