import Foundation
import Security

enum TelegramTokenStore {
    private static let service = "io.github.start-all.NanoIngest.telegram"
    private static let account = "bot-token"

    static func load() -> String {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess,
              let data = result as? Data,
              let token = String(data: data, encoding: .utf8) else {
            return ""
        }
        return token
    }

    static func save(_ token: String) throws {
        let trimmed = token.trimmingCharacters(in: .whitespacesAndNewlines)
        let baseQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]

        if trimmed.isEmpty {
            let status = SecItemDelete(baseQuery as CFDictionary)
            guard status == errSecSuccess || status == errSecItemNotFound else {
                throw TelegramError.keychain(status)
            }
            return
        }

        let data = Data(trimmed.utf8)
        let update: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock
        ]
        let updateStatus = SecItemUpdate(
            baseQuery as CFDictionary,
            update as CFDictionary
        )
        if updateStatus == errSecItemNotFound {
            var addQuery = baseQuery
            addQuery.merge(update) { _, new in new }
            let addStatus = SecItemAdd(addQuery as CFDictionary, nil)
            guard addStatus == errSecSuccess else {
                throw TelegramError.keychain(addStatus)
            }
        } else if updateStatus != errSecSuccess {
            throw TelegramError.keychain(updateStatus)
        }
    }
}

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
                decoded?.description ?? "Telegram 返回了无效响应"
            )
        }
    }
}

enum TelegramError: LocalizedError {
    case invalidToken
    case missingChatID
    case keychain(OSStatus)
    case network
    case api(String)

    var errorDescription: String? {
        switch self {
        case .invalidToken:
            return "Bot Token 格式不正确"
        case .missingChatID:
            return "请填写 Telegram Chat ID 或 @频道用户名"
        case .keychain(let status):
            return "无法访问 macOS 钥匙串（\(status)）"
        case .network:
            return "无法连接 Telegram，请检查网络后重试"
        case .api(let message):
            return "Telegram 发送失败：\(message)"
        }
    }
}
