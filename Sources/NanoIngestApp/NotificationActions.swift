import Foundation
import NanoIngestCore
import UserNotifications

extension AppModel {
    func setNotificationsEnabled(_ enabled: Bool) {
        configuration.notificationsEnabled = enabled
        notificationTask?.cancel()
        guard enabled else { refreshNotificationPermission(); return }
        notificationAccess = .checking(String(localized: "正在请求 macOS 通知权限…"))
        notificationTask = Task {
            defer { if !Task.isCancelled { notificationTask = nil } }
            guard !Task.isCancelled else { return }
            do {
                let granted = try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
                guard !Task.isCancelled, configuration.notificationsEnabled else { return }
                notificationAccess = granted
                    ? .granted(String(localized: "macOS 通知已允许"))
                    : .actionRequired(String(localized: "macOS 通知已被拒绝；可在系统设置中重新允许"))
            } catch {
                guard !Task.isCancelled, configuration.notificationsEnabled else { return }
                notificationAccess = .actionRequired(error.localizedDescription)
                presentedError = error.localizedDescription
            }
        }
    }

    func updateTelegramCredential(_ key: WritableKeyPath<TelegramSettings, String>, to value: String) {
        var account = configuration.telegram
        guard value != account[keyPath: key] else { return }
        // SecureField writes every keystroke. Never send an import event to a
        // partially edited chat ID, even if the intermediate number is valid.
        account.enabled = false
        account[keyPath: key] = value
        configuration.telegram = account
    }

    func clearTelegramToken() {
        configuration.telegram.enabled = false
        configuration.telegram.botToken = ""
        telegramStatusText = String(localized: "Bot Token 已从应用配置中移除")
    }

    func testTelegram() {
        telegramStatusText = String(localized: "正在发送测试消息…")
        deliver(composer.test())
    }

    func refreshNotificationPermission(read: @escaping @MainActor () async -> UNAuthorizationStatus = {
        await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
    }) {
        // The system dialog can reactivate the app before its reply arrives.
        if configuration.notificationsEnabled, notificationAccess.state == .checking,
           notificationTask?.isCancelled == false { return }
        notificationTask?.cancel()
        notificationTask = Task {
            defer { if !Task.isCancelled { notificationTask = nil } }
            guard !Task.isCancelled else { return }
            let status = await read()
            guard !Task.isCancelled else { return }
            switch status {
            case .authorized, .provisional, .ephemeral:
                notificationAccess = .granted(String(localized: "macOS 通知已允许"))
            case .denied:
                notificationAccess = .actionRequired(
                    String(localized: "macOS 通知已被拒绝；请在系统设置中重新允许")
                )
            case .notDetermined:
                notificationAccess = configuration.notificationsEnabled
                    ? .actionRequired(String(localized: "尚未请求通知权限；请关闭后重新开启通知开关"))
                    : .notConfigured(String(localized: "未启用 macOS 通知"))
            @unknown default:
                notificationAccess = .actionRequired(String(localized: "无法识别当前通知权限状态"))
            }
        }
    }

    func sendNotification(title: String, body: String) {
        guard configuration.notificationsEnabled else { return }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        let request = UNNotificationRequest(
            identifier: UUID().uuidString,
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(request)
    }

    func announceResume(_ context: TransferStartContext) {
        deliver(composer.resume(context, profiles: configuration.profiles, ledger: ledgerRecords))
    }

    func deliver(_ notice: TelegramNotice?) {
        guard let notice else { return }
        outbox.enqueue(notice, using: configuration.telegram) { [weak self] result in
            switch result {
            case .success(let confirmation): self?.telegramStatusText = confirmation
            case .failure(let error):
                self?.telegramStatusText = error.localizedDescription
                if notice.isTest { self?.presentedError = error.localizedDescription }
            }
        }
    }
}
