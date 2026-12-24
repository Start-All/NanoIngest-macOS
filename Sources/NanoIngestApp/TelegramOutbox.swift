import Foundation
import NanoIngestCore

/// Only one request can run at a time. A failure does not discard later messages.
/// Turning off notifications or switching recipients cancels outstanding work.
@MainActor
final class TelegramOutbox {
    typealias Transport = @Sendable (String, String, String) async throws -> Void
    typealias Completion = @MainActor (Result<String, Error>) -> Void

    private struct Item {
        let notice: TelegramNotice
        let account: TelegramSettings
        let completion: Completion
    }

    private let transport: Transport
    private var pending: [Item] = []
    private var worker: Task<Void, Never>?

    init(transport: @escaping Transport = { token, chat, text in
        try await TelegramClient.sendMessage(token: token, chatID: chat, text: text)
    }) {
        self.transport = transport
    }

    func enqueue(_ notice: TelegramNotice, using settings: TelegramSettings,
                 completion: @escaping Completion) {
        guard settings.enabled || notice.isTest else { return }
        pending.append(Item(notice: notice, account: settings, completion: completion))
        startWorker()
    }

    private func startWorker() {
        guard worker == nil else { return }
        worker = Task { [weak self] in
            guard let self else { return }
            defer {
                self.worker = nil
                // A request may still be unwinding when a new account is
                // enabled. Wait until it returns before starting the next one.
                if !self.pending.isEmpty { self.startWorker() }
            }
            while !Task.isCancelled && !self.pending.isEmpty {
                let item = self.pending.removeFirst()
                do {
                    try await self.transport(item.account.botToken, item.account.chatID, item.notice.text)
                    if !Task.isCancelled { item.completion(.success(item.notice.confirmation)) }
                } catch {
                    if !Task.isCancelled { item.completion(.failure(error)) }
                }
            }
        }
    }

    func cancel() {
        pending.removeAll()
        worker?.cancel()
    }

    func drain() async {
        while let worker { await worker.value }
    }
}
