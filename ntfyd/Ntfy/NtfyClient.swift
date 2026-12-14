import Foundation

enum ClientError: LocalizedError, Equatable {
    case invalidURL
    case insecure
    case http(Int, String)
    case unreachable(String)
    case closed
    case badResponse

    var errorDescription: String? {
        switch self {
        case .invalidURL:
            "Enter a valid http or https address."
        case .insecure:
            "Use https for servers on the internet. Plain http only works for local addresses."
        case let .http(code, message):
            ClientError.describe(code: code, message: message)
        case let .unreachable(reason):
            "Could not reach the server. \(reason)"
        case .closed:
            "The server closed the connection."
        case .badResponse:
            "The server sent a response ntfyd could not read."
        }
    }

    var statusCode: Int? {
        if case let .http(code, _) = self { return code }
        return nil
    }

    var isAuthFailure: Bool {
        statusCode == 401 || statusCode == 403
    }

    static func describe(code: Int, message: String) -> String {
        let redundant = ["unauthorized", "forbidden"].contains(message.lowercased())
        let hint = message.isEmpty || redundant ? "" : ": \(message)"
        if code == 400 || code == 413, !message.isEmpty { return message }
        switch code {
        case 401: return "Unauthorized\(hint)"
        case 403: return "Forbidden\(hint)"
        case 404: return "Not found. Check the server address."
        case 429: return "Rate limited by the server."
        case 500...: return "Server error \(code)."
        default: return "HTTP \(code)\(hint)"
        }
    }
}

enum NtfyClient {
    static let userAgent = "ntfyd/1.0 (macOS)"

    static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 20
        configuration.timeoutIntervalForResource = 600
        configuration.httpAdditionalHeaders = ["User-Agent": userAgent]
        return URLSession(configuration: configuration)
    }()

    static let streamSession: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 110
        configuration.timeoutIntervalForResource = 60 * 60 * 24 * 365
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.httpAdditionalHeaders = ["User-Agent": userAgent]
        return URLSession(configuration: configuration)
    }()

    static func request(_ url: URL, method: String = "GET", credentials: Credentials = .none, body: Data? = nil) -> URLRequest {
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.httpBody = body
        if let authorization = credentials.authorization {
            request.setValue(authorization, forHTTPHeaderField: "Authorization")
        }
        if body != nil {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        return request
    }

    static func send(_ request: URLRequest) async throws -> Data {
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch let error as URLError {
            throw ClientError.unreachable(error.localizedDescription)
        }
        guard let http = response as? HTTPURLResponse else { throw ClientError.badResponse }
        guard (200..<300).contains(http.statusCode) else {
            throw ClientError.http(http.statusCode, NtfyServerError.message(from: data))
        }
        return data
    }

    static func upload(_ request: URLRequest, file: URL) async throws -> Data {
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.upload(for: request, fromFile: file)
        } catch let error as URLError {
            throw ClientError.unreachable(error.localizedDescription)
        }
        guard let http = response as? HTTPURLResponse else { throw ClientError.badResponse }
        guard (200..<300).contains(http.statusCode) else {
            throw ClientError.http(http.statusCode, NtfyServerError.message(from: data))
        }
        return data
    }

    static func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        do {
            return try JSONDecoder().decode(type, from: data)
        } catch {
            throw ClientError.badResponse
        }
    }

    static func health(base: URL) async throws {
        _ = try await send(request(Endpoint.api(base: base, "v1/health")))
    }

    static func config(base: URL) async throws -> NtfyConfig {
        try decode(NtfyConfig.self, from: await send(request(Endpoint.api(base: base, "v1/config"))))
    }

    static func account(base: URL, credentials: Credentials) async throws -> NtfyAccount {
        try decode(NtfyAccount.self, from: await send(request(Endpoint.api(base: base, "v1/account"), credentials: credentials)))
    }

    static func issueToken(base: URL, username: String, password: String, label: String) async throws -> String {
        let body = try JSONSerialization.data(withJSONObject: ["label": label, "expires": tokenExpiry()])
        let request = request(Endpoint.api(base: base, "v1/account/token"), method: "POST", credentials: .basic(username: username, password: password), body: body)
        return try decode(NtfyToken.self, from: await send(request)).token
    }

    static func tokenExpiry(now: Date = .now) -> Int {
        Int(now.timeIntervalSince1970) + 10 * 365 * 86400
    }

    static func addSubscription(base: URL, topic: String, displayName: String?, credentials: Credentials) async throws {
        var fields: [String: Any] = ["base_url": base.absoluteString, "topic": topic]
        if let displayName, !displayName.isEmpty { fields["display_name"] = displayName }
        let body = try JSONSerialization.data(withJSONObject: fields)
        _ = try await send(request(Endpoint.api(base: base, "v1/account/subscription"), method: "POST", credentials: credentials, body: body))
    }

    static func renameSubscription(base: URL, topic: String, displayName: String?, credentials: Credentials) async throws {
        var fields: [String: Any] = ["base_url": base.absoluteString, "topic": topic]
        fields["display_name"] = (displayName?.isEmpty ?? true) ? NSNull() : displayName
        let body = try JSONSerialization.data(withJSONObject: fields)
        _ = try await send(request(Endpoint.api(base: base, "v1/account/subscription"), method: "PATCH", credentials: credentials, body: body))
    }

    static func removeSubscription(base: URL, topic: String, credentials: Credentials) async throws {
        var request = request(Endpoint.api(base: base, "v1/account/subscription"), method: "DELETE", credentials: credentials)
        request.setValue(base.absoluteString, forHTTPHeaderField: "X-BaseURL")
        request.setValue(topic, forHTTPHeaderField: "X-Topic")
        _ = try await send(request)
    }

    static func reserve(base: URL, topic: String, everyone: String, credentials: Credentials) async throws {
        let body = try JSONSerialization.data(withJSONObject: ["topic": topic, "everyone": everyone])
        _ = try await send(request(Endpoint.api(base: base, "v1/account/reservation"), method: "POST", credentials: credentials, body: body))
    }

    static func unreserve(base: URL, topic: String, credentials: Credentials) async throws {
        _ = try await send(request(Endpoint.api(base: base, "v1/account/reservation").appending(path: topic), method: "DELETE", credentials: credentials))
    }

    static func clear(base: URL, topic: String, sequence: String, credentials: Credentials) async throws {
        _ = try await send(request(Endpoint.topic(base: base, topic).appending(path: sequence).appending(path: "clear"), method: "PUT", credentials: credentials))
    }

    static func revokeToken(base: URL, token: String) async throws {
        _ = try await send(request(Endpoint.api(base: base, "v1/account/token"), method: "DELETE", credentials: .token(token)))
    }

    static func poll(base: URL, topic: String, since: String, credentials: Credentials) async throws -> [NtfyEvent] {
        let url = Endpoint.subscribe(base: base, topics: [topic], since: since, poll: true)
        let data = try await send(request(url, credentials: credentials))
        let decoder = JSONDecoder()
        return data.split(separator: UInt8(ascii: "\n")).compactMap { try? decoder.decode(NtfyEvent.self, from: Data($0)) }
    }

    static func publish(base: URL, topic: String, message: String, title: String? = nil, sequenceID: String? = nil, credentials: Credentials) async throws -> NtfyEvent {
        var fields: [String: Any] = ["topic": topic, "message": message]
        if let title { fields["title"] = title }
        if let sequenceID { fields["sequence_id"] = sequenceID }
        let body = try JSONSerialization.data(withJSONObject: fields)
        return try decode(NtfyEvent.self, from: await send(request(base, method: "POST", credentials: credentials, body: body)))
    }

    static func stream(_ request: URLRequest) -> AsyncThrowingStream<NtfyEvent, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    let (bytes, response) = try await streamSession.bytes(for: request)
                    guard let http = response as? HTTPURLResponse else { throw ClientError.badResponse }
                    guard http.statusCode == 200 else {
                        var data = Data()
                        for try await byte in bytes {
                            data.append(byte)
                            if data.count >= 4096 { break }
                        }
                        throw ClientError.http(http.statusCode, NtfyServerError.message(from: data))
                    }
                    let decoder = JSONDecoder()
                    for try await line in bytes.lines {
                        guard !line.isEmpty, line.utf8.count <= 1_048_576 else { continue }
                        if let event = try? decoder.decode(NtfyEvent.self, from: Data(line.utf8)) {
                            continuation.yield(event)
                        }
                    }
                    continuation.finish(throwing: ClientError.closed)
                } catch let error as URLError where error.code == .cancelled {
                    continuation.finish(throwing: CancellationError())
                } catch let error as URLError {
                    continuation.finish(throwing: ClientError.unreachable(error.localizedDescription))
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}
