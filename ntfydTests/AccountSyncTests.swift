import Foundation
import Testing
@testable import ntfyd

struct AccountSyncTests {
    private func account(_ subscriptions: [(String, String, String?)], reservations: [(String, String)] = []) -> NtfyAccount {
        NtfyAccount(
            username: "phil",
            role: "user",
            syncTopic: "st_abc",
            subscriptions: subscriptions.map { .init(baseURL: $0.0, topic: $0.1, displayName: $0.2) },
            reservations: reservations.map { .init(topic: $0.0, everyone: $0.1) }
        )
    }

    @Test func baseMatching() {
        #expect(AccountSync.sameBase("https://ntfy.sh", "https://ntfy.sh/"))
        #expect(AccountSync.sameBase("https://NTFY.sh", "ntfy.sh"))
        #expect(!AccountSync.sameBase("https://ntfy.sh", "https://push.example.com"))
        #expect(!AccountSync.sameBase("https://ntfy.sh", "http://ntfy.sh"))
        #expect(AccountSync.sameBase("https://x.example.com/ntfy", "https://x.example.com/ntfy/"))
    }

    @Test func addsRenamesRemovesAndPushes() {
        let remote = account([
            ("https://ntfy.example.com", "alerts", "Alerts"),
            ("https://ntfy.example.com", "backups", nil),
            ("https://other.example.com", "elsewhere", nil),
            ("https://ntfy.example.com", "bad topic", nil),
            ("https://ntfy.example.com", "backups", "dup"),
        ], reservations: [("alerts", "deny-all")])
        let local = [
            LocalTopic(name: "alerts", displayName: "", fromAccount: true),
            LocalTopic(name: "gone", displayName: "", fromAccount: true),
            LocalTopic(name: "mine", displayName: "", fromAccount: false),
        ]
        let plan = AccountSync.plan(account: remote, base: "https://ntfy.example.com/", local: local, pushLocal: true)
        #expect(plan.add == [.init(topic: "backups", displayName: "")])
        #expect(plan.rename == ["alerts": "Alerts"])
        #expect(plan.remove == ["gone"])
        #expect(plan.push == ["mine"])
        #expect(plan.reservations == ["alerts": "deny-all"])
    }

    @Test func noPushWhenSyncOff() {
        let plan = AccountSync.plan(account: account([]), base: "https://ntfy.sh", local: [LocalTopic(name: "mine", displayName: "", fromAccount: false)], pushLocal: false)
        #expect(plan.push.isEmpty)
        #expect(plan.remove.isEmpty)
    }

    @Test func decodesAccount() throws {
        let json = #"{"username":"phil","role":"admin","sync_topic":"st_x","subscriptions":[{"base_url":"https://ntfy.sh","topic":"a","display_name":null}],"reservations":[{"topic":"a","everyone":"read-only"}]}"#
        let account = try JSONDecoder().decode(NtfyAccount.self, from: Data(json.utf8))
        #expect(account.syncTopic == "st_x")
        #expect(account.subscriptions?.first?.topic == "a")
        #expect(account.reservations?.first?.everyone == "read-only")
    }

    @Test func reservationTitles() {
        #expect(Reservation.title("deny-all") == "Private to you")
        #expect(Reservation.title("read-only") == "Only you can publish")
    }
}
