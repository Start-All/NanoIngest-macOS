import Foundation

extension String {
    /// Keep a complete grapheme at the cutoff. A single Character (for example
    /// a joined emoji) can contain several code points and UTF-16 units.
    func telegramPrefix(_ limit: Int) -> String {
        guard utf16.count > limit else { return self }
        var available = limit
        return String(prefix { character in
            available -= character.utf16.count
            return available >= 0
        })
    }
}

private final class NoTelegramRedirects: NSObject, URLSessionTaskDelegate, Sendable {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

enum TelegramClient {
    private static let session: URLSession = {
        let options = URLSessionConfiguration.ephemeral
        options.httpCookieStorage = nil
        options.urlCache = nil
        options.urlCredentialStorage = nil
        return URLSession(configuration: options, delegate: NoTelegramRedirects(), delegateQueue: nil)
    }()

    private struct APIResponse: Decodable {
        let ok: Bool
    }

    static func sendMessage(
        token: String,
        chatID: String,
        text: String
    ) async throws {
        let request = try request(token: token, chatID: chatID, text: text)
        try await send(request)
    }

    static func request(token: String, chatID: String, text: String) throws -> URLRequest {
        let cleanToken = token.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanChatID = chatID.trimmingCharacters(in: .whitespacesAndNewlines)

        guard cleanToken.range(
            of: #"^[0-9]+:[A-Za-z0-9_-]{20,}$"#,
            options: .regularExpression
        ) != nil else {
            throw TelegramError.invalidToken
        }
        guard !cleanChatID.isEmpty else {
            throw TelegramError.missingChatID
        }
        guard let url = URL(
            string: "https://api.telegram.org/bot\(cleanToken)/sendMessage"
        ) else {
            throw TelegramError.invalidToken
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 20
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "chat_id": cleanChatID,
            "text": text.telegramPrefix(4_000)
        ])

        return request
    }

    private static func send(_ request: URLRequest) async throws {
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            // Do not surface URLSession's request URL because the Bot Token is
            // necessarily embedded in the Telegram Bot API path.
            throw TelegramError.network
        }
        let decoded = try? JSONDecoder().decode(APIResponse.self, from: data)
        guard let http = response as? HTTPURLResponse,
              (200...299).contains(http.statusCode),
              decoded?.ok == true else {
            throw TelegramError.api((response as? HTTPURLResponse)?.statusCode ?? 0)
        }
    }
}

enum TelegramError: LocalizedError {
    case invalidToken
    case missingChatID
    case network
    case api(Int)

    var errorDescription: String? {
        switch self {
        case .invalidToken:
            return String(localized: "Bot Token 格式不正确")
        case .missingChatID:
            return String(localized: "请填写 Telegram Chat ID 或 @频道用户名")
        case .network:
            return String(localized: "无法连接 Telegram，请检查网络后重试")
        case .api(let code):
            return String(localized: "Telegram 发送失败（HTTP \(code)），请检查机器人和聊天权限")
        }
    }
}
