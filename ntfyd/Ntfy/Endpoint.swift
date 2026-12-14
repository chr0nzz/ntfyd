import Foundation

enum Endpoint {
    static func normalize(_ input: String) -> URL? {
        var text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        if !text.contains("://") { text = "https://" + text }
        while text.hasSuffix("/") { text.removeLast() }
        guard
            let components = URLComponents(string: text),
            let scheme = components.scheme?.lowercased(),
            scheme == "https" || scheme == "http",
            let host = components.host, !host.isEmpty,
            components.query == nil,
            components.fragment == nil,
            components.user == nil,
            components.password == nil
        else { return nil }
        return components.url
    }

    static func server(_ input: String) throws -> URL {
        guard let url = normalize(input) else { throw ClientError.invalidURL }
        try requireSecure(url)
        return url
    }

    static func requireSecure(_ url: URL) throws {
        guard url.scheme?.lowercased() == "http" else { return }
        guard let host = url.host(), isLocalHost(host) else { throw ClientError.insecure }
    }

    static func isLocalHost(_ raw: String) -> Bool {
        let host = raw.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "[]"))
        if host == "localhost" || host.hasSuffix(".local") || host.hasSuffix(".home.arpa") { return true }
        if host.contains(":") { return isLocalIPv6(host) }
        let parts = host.split(separator: ".", omittingEmptySubsequences: false)
        let octets = parts.compactMap { UInt8($0) }
        if parts.count == 4 && octets.count == 4 {
            switch (octets[0], octets[1]) {
            case (10, _), (127, _), (192, 168), (169, 254): return true
            case (172, 16...31): return true
            default: return false
            }
        }
        return !host.isEmpty && !host.contains(".")
    }

    private static func isLocalIPv6(_ host: String) -> Bool {
        if host == "::1" { return true }
        guard let first = host.split(separator: ":", omittingEmptySubsequences: false).first, let value = UInt16(first, radix: 16) else { return false }
        return (value & 0xfe00) == 0xfc00 || (value & 0xffc0) == 0xfe80
    }

    static func isValidTopic(_ topic: String) -> Bool {
        topic.wholeMatch(of: /[-_A-Za-z0-9]{1,64}/) != nil
    }

    static func subscribe(base: URL, topics: [String], since: String?, poll: Bool = false) -> URL {
        let joined = topics.joined(separator: ",")
        var components = URLComponents(url: base.appending(path: joined).appending(path: "json"), resolvingAgainstBaseURL: false)!
        var items: [URLQueryItem] = []
        if poll { items.append(URLQueryItem(name: "poll", value: "1")) }
        if let since, !since.isEmpty { items.append(URLQueryItem(name: "since", value: since)) }
        components.queryItems = items.isEmpty ? nil : items
        return components.url!
    }

    static func api(base: URL, _ path: String) -> URL {
        base.appending(path: path)
    }

    static func topic(base: URL, _ topic: String) -> URL {
        base.appending(path: topic)
    }
}

enum Since {
    static let histories = ["all", "12h", "3d", "none"]

    static func backfill(_ history: String) -> String? {
        switch history {
        case "none": nil
        case "all", "": "all"
        default: history
        }
    }

    static func stream(cursors: [Int]) -> String? {
        let known = cursors.filter { $0 > 0 }
        guard let oldest = known.min() else { return nil }
        return String(oldest)
    }
}

enum Backoff {
    static let steps: [Double] = [2, 4, 8, 16, 32, 60]

    static func delay(attempt: Int, jitter: Double = Double.random(in: -0.2...0.2)) -> Duration {
        let index = min(max(attempt, 1), steps.count) - 1
        let base = steps[index]
        return .milliseconds(Int((base * (1 + jitter) * 1000).rounded()))
    }

    static let authRetry: Duration = .seconds(60)
}
