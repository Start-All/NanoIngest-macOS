import Foundation

struct TelegramClient {
    private struct APIResponse: Decodable {
        let ok: Bool
        let description: String?
    }

    static func sendMessage(
        token: String,
        chatID: String,
        text: String
    ) async throws {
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
            "text": String(text.prefix(4_000))
        ])

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch {
            // Do not surface URLSession's request URL because the Bot Token is
            // necessarily embedded in the Telegram Bot API path.
            throw TelegramError.network
        }
        let decoded = try? JSONDecoder().decode(APIResponse.self, from: data)
        guard let http = response as? HTTPURLResponse,
              (200...299).contains(http.statusCode),
              decoded?.ok == true else {
            throw TelegramError.api(
                decoded?.description ?? String(localized: "Telegram 返回了无效响应")
            )
        }
    }
}

enum TelegramError: LocalizedError {
    case invalidToken
    case missingChatID
    case network
    case api(String)

    var errorDescription: String? {
        switch self {
        case .invalidToken:
            return String(localized: "Bot Token 格式不正确")
        case .missingChatID:
            return String(localized: "请填写 Telegram Chat ID 或 @频道用户名")
        case .network:
            return String(localized: "无法连接 Telegram，请检查网络后重试")
        case .api(let message):
            return String(localized: "Telegram 发送失败：\(message)")
        }
    }
}
