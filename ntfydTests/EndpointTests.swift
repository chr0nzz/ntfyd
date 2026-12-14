import Foundation
import Testing
@testable import ntfyd

struct EndpointTests {
    @Test(arguments: [
        ("ntfy.sh", "https://ntfy.sh"),
        ("https://ntfy.sh/", "https://ntfy.sh"),
        ("  http://10.0.0.5:8080/ntfy//  ", "http://10.0.0.5:8080/ntfy"),
        ("HTTPS://Push.Example.com", "HTTPS://Push.Example.com"),
    ])
    func normalizeAccepts(input: String, expected: String) {
        #expect(Endpoint.normalize(input)?.absoluteString == expected)
    }

    @Test(arguments: ["", "ftp://ntfy.sh", "https://", "https://ntfy.sh?x=1", "https://user:pw@ntfy.sh", "https://ntfy.sh#frag"])
    func normalizeRejects(input: String) {
        #expect(Endpoint.normalize(input) == nil)
    }

    @Test func topicNames() {
        #expect(Endpoint.isValidTopic("alerts"))
        #expect(Endpoint.isValidTopic("a-b_C9"))
        #expect(Endpoint.isValidTopic(String(repeating: "a", count: 64)))
        #expect(!Endpoint.isValidTopic(String(repeating: "a", count: 65)))
        #expect(!Endpoint.isValidTopic(""))
        #expect(!Endpoint.isValidTopic("has space"))
        #expect(!Endpoint.isValidTopic("slash/x"))
        #expect(!Endpoint.isValidTopic("emoji🔔"))
    }

    @Test func subscribeURL() {
        let base = URL(string: "https://ntfy.example.com/prefix")!
        #expect(Endpoint.subscribe(base: base, topics: ["a", "b"], since: "1765660812").absoluteString == "https://ntfy.example.com/prefix/a,b/json?since=1765660812")
        #expect(Endpoint.subscribe(base: base, topics: ["a"], since: nil).absoluteString == "https://ntfy.example.com/prefix/a/json")
        #expect(Endpoint.subscribe(base: base, topics: ["a"], since: "all", poll: true).absoluteString == "https://ntfy.example.com/prefix/a/json?poll=1&since=all")
    }

    @Test func backfillHistory() {
        #expect(Since.backfill("all") == "all")
        #expect(Since.backfill("12h") == "12h")
        #expect(Since.backfill("3d") == "3d")
        #expect(Since.backfill("none") == nil)
    }

    @Test func streamSinceUsesOldestKnownCursor() {
        #expect(Since.stream(cursors: [300, 100, 200]) == "100")
        #expect(Since.stream(cursors: [0, 50]) == "50")
        #expect(Since.stream(cursors: [0, 0]) == nil)
        #expect(Since.stream(cursors: []) == nil)
    }

    @Test func backoffGrowsAndCaps() {
        #expect(Backoff.delay(attempt: 1, jitter: 0) == .seconds(2))
        #expect(Backoff.delay(attempt: 3, jitter: 0) == .seconds(8))
        #expect(Backoff.delay(attempt: 50, jitter: 0) == .seconds(60))
        #expect(Backoff.delay(attempt: 1, jitter: 0.2) == .milliseconds(2400))
    }

    @Test func authorizationHeaders() {
        #expect(Credentials.none.authorization == nil)
        #expect(Credentials.token("tk_abc").authorization == "Bearer tk_abc")
        #expect(Credentials.basic(username: "phil", password: "pw").authorization == "Basic cGhpbDpwdw==")
    }

    @Test func clientErrors() {
        #expect(ClientError.http(401, "unauthorized").isAuthFailure)
        #expect(ClientError.http(403, "").isAuthFailure)
        #expect(!ClientError.http(500, "").isAuthFailure)
        #expect(ClientError.http(404, "").localizedDescription == "Not found. Check the server address.")
    }

    @Test(arguments: ["10.0.0.5", "172.20.1.1", "192.168.1.10", "127.0.0.1", "169.254.3.3", "nas", "nas.local", "ntfy.home.arpa", "localhost", "[::1]", "[fd12:3456::1]", "[fe80::1]"])
    func localHosts(host: String) {
        #expect(Endpoint.isLocalHost(host))
    }

    @Test(arguments: ["ntfy.sh", "8.8.8.8", "172.32.0.1", "100.72.10.20", "100.128.0.1", "ntfy.example.com", "[2001:db8::1]", "192.169.1.1"])
    func publicHosts(host: String) {
        #expect(!Endpoint.isLocalHost(host))
    }

    @Test func plainHttpOnlyForLocal() throws {
        #expect(try Endpoint.server("http://192.168.1.10:8080").absoluteString == "http://192.168.1.10:8080")
        #expect(try Endpoint.server("ntfy.sh").absoluteString == "https://ntfy.sh")
        #expect(try Endpoint.server("https://ntfy.example.com").host() == "ntfy.example.com")
        #expect(throws: ClientError.insecure) { try Endpoint.server("http://ntfy.example.com") }
        #expect(throws: ClientError.invalidURL) { try Endpoint.server("ftp://x") }
    }
}
