import Foundation

enum Emoji {
    static let map: [String: String] = {
        guard
            let url = Bundle.main.url(forResource: "emoji", withExtension: "json"),
            let data = try? Data(contentsOf: url),
            let decoded = try? JSONDecoder().decode([String: String].self, from: data)
        else { return [:] }
        return decoded
    }()

    static func prefix(for tags: [String]) -> String {
        tags.compactMap { map[$0] }.joined(separator: " ")
    }

    static func plainTags(_ tags: [String]) -> [String] {
        tags.filter { map[$0] == nil }
    }
}
