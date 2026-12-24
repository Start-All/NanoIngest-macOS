import AppKit
import Foundation
import NanoIngestCore
import ServiceManagement

extension AppModel {
    func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            configuration.launchAtLogin = enabled
        } catch {
            configuration.launchAtLogin = SMAppService.mainApp.status == .enabled
            presentedError = String(localized: "无法修改登录项：\(error.localizedDescription)")
        }
    }

    func resetToInitialState() {
        guard !isWorking, maintenanceTask == nil, !readingLedger else {
            presentedError = String(localized: "传输进行中，完成后才能重置 NanoIngest")
            return
        }

        do {
            if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
                configuration.launchAtLogin = false
            }
        } catch {
            presentedError = String(localized: "无法关闭登录项，重置已取消：\(error.localizedDescription)")
            return
        }

        stopMonitoring()
        isWorking = true

        maintenanceTask = Task {
            defer {
                maintenanceTask = nil
                isWorking = false
                startMonitoring()
            }
            do {
                let initialConfiguration = AppConfiguration()
                try await settings.reset(to: initialConfiguration, database: database)
                applySavedSettings(initialConfiguration)
                UserDefaults.standard.removeObject(forKey: InterfaceStyle.storageKey)
                ledgerRecords = []
                mountedVolumes = []
                telegramNotifiedMountPaths.removeAll()
                ledgerIssue = nil
                recentEvents = []
                resetStatistics()
                activity = .idle
                progress = nil
                telegramStatusText = String(localized: "尚未测试")
                statusText = String(localized: "NanoIngest 已重置")
                detailText = String(localized: "设置和导入账本已清空，所有素材文件均已保留")
                presentedError = nil
            } catch {
                presentedError = String(localized: "无法重置 NanoIngest：\(error.localizedDescription)")
            }
        }
    }

    func revealSupportFolder() {
        try? FileManager.default.createDirectory(
            at: supportURL,
            withIntermediateDirectories: true
        )
        NSWorkspace.shared.activateFileViewerSelecting([supportURL])
    }

    func exportConfiguration() {
        let panel = NSSavePanel()
        panel.title = String(localized: "导出 NanoIngest 设置")
        panel.message = String(localized: "备份含有文件夹路径、访问书签和网络位置。请保存在可信位置，不要公开分享。")
        let includeSecrets = NSButton(checkboxWithTitle: String(localized: "包含明文 Telegram 令牌和聊天 ID"),
                                      target: nil, action: nil)
        includeSecrets.state = .off
        includeSecrets.sizeToFit()
        panel.accessoryView = includeSecrets
        panel.nameFieldStringValue = "NanoIngest-configuration.json"
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        exportSettings(to: url, includeTelegram: includeSecrets.state == .on)
    }

    func exportSettings(to url: URL, includeTelegram: Bool) {
        let directory = url.deletingLastPathComponent().standardizedFileURL.resolvingSymlinksInPath()
        let state = supportURL.standardizedFileURL.resolvingSymlinksInPath()
        if directory.path.caseInsensitiveCompare(state.path) == .orderedSame,
           ["configuration.json", "ledger.json", "history.json"].contains(url.lastPathComponent.lowercased()) {
            presentedError = String(localized: "请选择其他备份位置，不能覆盖应用正在使用的设置或账本。")
            return
        }
        do {
            try SettingsFile(url: url).export(configuration, includeTelegram: includeTelegram)
        } catch {
            presentedError = String(localized: "无法导出设置：\(error.localizedDescription)")
        }
    }

    func importConfiguration() {
        guard !isWorking, !readingLedger, maintenanceTask == nil else { return }
        if let ledgerIssue { presentedError = ledgerIssue; return }
        let panel = NSOpenPanel()
        panel.title = String(localized: "导入 NanoIngest 设置")
        panel.prompt = String(localized: "导入")
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            var imported = try SettingsFile(url: url).read()
            let confirmation = NSAlert()
            confirmation.messageText = String(localized: "替换当前设置？")
            confirmation.informativeText = String(localized: "仅导入可信的设置文件。规则可能允许删除源文件、替换目标或向 Telegram 发送消息。导入不会更改系统登录项。")
            confirmation.addButton(withTitle: String(localized: "导入"))
            confirmation.addButton(withTitle: String(localized: "取消"))
            guard confirmation.runModal() == .alertFirstButtonReturn, !isWorking, !readingLedger,
                  maintenanceTask == nil else { return }
            if let ledgerIssue { presentedError = ledgerIssue; return }
            imported.launchAtLogin = SMAppService.mainApp.status == .enabled
            try installConfiguration(imported)
            statusText = String(localized: "设置已导入")
            detailText = String(localized: "请检查文件夹权限和卷匹配信息")
            startMonitoring()
            refreshPermissionStatus()
        } catch {
            presentedError = String(localized: "无法导入设置：\(error.localizedDescription)")
        }
    }

    func installConfiguration(_ replacement: AppConfiguration) throws {
        try replacement.validateQueue(library.queued, previousFolder: configurationIssue == nil ? configuration.stagingFolder : nil)
        try settings.replace(with: replacement)
        outbox.cancel()
        telegramStatusText = String(localized: "尚未测试")
        applySavedSettings(replacement)
    }

    func flushSettings() throws {
        try settings.flush()
    }

    func quit() {
        NSApplication.shared.terminate(nil)
    }
}
