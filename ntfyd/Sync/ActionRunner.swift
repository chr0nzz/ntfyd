import Foundation

enum ActionKind: String {
    case view, http, copy, broadcast
}

enum ActionError: LocalizedError, Equatable {
    case invalidURL
    case disabled

    var errorDescription: String? {
        switch self {
        case .invalidURL: "This action has no valid address."
        case .disabled: "Turn on Run http actions in Settings to use this button."
        }
    }
}

enum ActionRunner {
    static func kind(_ action: NtfyAction) -> ActionKind? {
        ActionKind(rawValue: action.action.lowercased())
    }

    static func isSupported(_ action: NtfyAction) -> Bool {
        switch kind(action) {
        case .view: SafeURL.open(action.url) != nil
        case .http: SafeURL.web(action.url) != nil
        case .copy: !(action.value ?? "").isEmpty
        case .broadcast, nil: false
        }
    }

    static func request(for action: NtfyAction) throws -> URLRequest {
        guard let url = SafeURL.web(action.url) else { throw ActionError.invalidURL }
        var request = URLRequest(url: url)
        request.timeoutInterval = 20
        let method = (action.method ?? "").uppercased()
        request.httpMethod = method.wholeMatch(of: /[A-Z]{1,10}/) != nil ? method : "POST"
        for (name, value) in action.headers ?? [:] {
            guard name.wholeMatch(of: /[!#$%&'*+.^_`|~0-9A-Za-z-]{1,128}/) != nil, !value.contains(where: \.isNewline) else { continue }
            request.setValue(value, forHTTPHeaderField: name)
        }
        if let body = action.body, !body.isEmpty, request.httpMethod != "GET", request.httpMethod != "HEAD" {
            request.httpBody = Data(body.utf8)
        }
        return request
    }

    static func run(_ action: NtfyAction) async throws {
        _ = try await NtfyClient.send(request(for: action))
    }
}
