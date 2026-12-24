import Foundation
import NanoIngestCore
import UserNotifications

extension AppModel {
    func setNotificationsEnabled(_ enabled: Bool) {
        configuration.notificationsEnabled = enabled
        if enabled {
            notificationAccess = .checking(String(localized: "正在请求 macOS 通知权限…"))
            requestNotificationPermission()
        } else {
            refreshNotificationPermission()
        }
    }

    func requestNotificationAccess() {
        configuration.notificationsEnabled = true
        notificationAccess = .checking(String(localized: "正在请求 macOS 通知权限…"))
        requestNotificationPermission()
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

    func requestNotificationPermission() {
        UNUserNotificationCenter.current().requestAuthorization(
            options: [.alert, .sound]
        ) { [weak self] granted, error in
            Task { @MainActor [weak self] in
                if let error {
                    self?.notificationAccess = .actionRequired(
                        error.localizedDescription
                    )
                    self?.presentedError = error.localizedDescription
                } else if granted {
                    self?.notificationAccess = .granted(
                        String(localized: "macOS 通知已允许")
                    )
                } else {
                    self?.notificationAccess = .actionRequired(
                        String(localized: "macOS 通知已被拒绝；可在系统设置中重新允许")
                    )
                }
            }
        }
    }

    func refreshNotificationPermission() {
        Task {
            let settings = await UNUserNotificationCenter.current()
                .notificationSettings()
            switch settings.authorizationStatus {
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
