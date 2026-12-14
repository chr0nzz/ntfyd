import Foundation

struct ServerProbe: Sendable {
    struct Result: Sendable, Equatable {
        var auth: AuthKind
        var username: String
        var secret: String?
        var account: String?
        var role: String = ""
        var issued = false
    }

    var base: URL
    var auth: AuthKind
    var username: String
    var password: String
    var token: String
    var label: String

    func run() async throws -> Result {
        do {
            try await NtfyClient.health(base: base)
        } catch let error as ClientError where error.statusCode != nil {
            _ = try await NtfyClient.config(base: base)
        }
        switch auth {
        case .none:
            if let config = try? await NtfyClient.config(base: base), config.requireLogin == true {
                throw ProbeError.loginRequired
            }
            return Result(auth: .none, username: "", secret: nil, account: nil)
        case .basic:
            do {
                let token = try await NtfyClient.issueToken(base: base, username: username, password: password, label: label)
                let account = try? await NtfyClient.account(base: base, credentials: .token(token))
                return Result(auth: .token, username: username, secret: token, account: account?.username ?? username, role: account?.role ?? "", issued: true)
            } catch let error as ClientError where error.statusCode == 401 {
                throw ProbeError.wrongPassword
            } catch let error as ClientError where error.statusCode != nil {
                let account = try await NtfyClient.account(base: base, credentials: .basic(username: username, password: password))
                return Result(auth: .basic, username: username, secret: password, account: account.username, role: account.role ?? "")
            }
        case .token:
            do {
                let account = try await NtfyClient.account(base: base, credentials: .token(token))
                return Result(auth: .token, username: account.username, secret: token, account: account.username, role: account.role ?? "")
            } catch let error as ClientError where error.statusCode == 401 {
                throw ProbeError.tokenRejected
            }
        }
    }
}

enum ProbeError: LocalizedError {
    case loginRequired
    case wrongPassword
    case tokenRejected

    var errorDescription: String? {
        switch self {
        case .loginRequired: "This server requires signing in."
        case .wrongPassword: "Wrong username or password."
        case .tokenRejected: "The server rejected this token."
        }
    }
}
