import AppKit
import Foundation
import NanoIngestCore

extension AppModel {
    func connectSMB() {
        requestSMBConnection(manual: true)
    }

    func setAutoConnectSMB(_ enabled: Bool) {
        configuration.autoConnectSMB = enabled
        if enabled { suggestSMBIfNeeded() }
    }

    func bonjourServiceAppeared(_ serviceName: String) {
        guard monitoringStarted, configuration.autoConnectSMB else { return }
        localNetworkAccess = .granted(String(localized: "Bonjour 已发现本地网络中的 SMB 服务"))
        if !library.queued.isEmpty && !isWorking && activity != .issue {
            statusText = String(localized: "检测到 \(serviceName)")
            detailText = String(localized: "SMB 服务已出现，正在处理待传任务")
        }
        connectSMBIfNeeded()
        coordinator.resume()
        scheduleAccessCheck()
    }

    func bonjourStateChanged(_ state: BonjourMonitor.State) {
        switch state {
        case .idle:
            localNetworkAccess = configuration.autoConnectSMB
                ? .checking(String(localized: "等待启动 Bonjour"))
                : .notConfigured(String(localized: "未启用 NAS 自动发现"))
        case .ready:
            localNetworkAccess = .granted(String(localized: "本地网络权限可用，Bonjour 正在监听"))
        case .waiting(let message):
            localNetworkAccess = .actionRequired(
                String(localized: "Bonjour 正在等待：\(message)。请检查本地网络权限")
            )
        case .failed(let message):
            localNetworkAccess = .actionRequired(
                String(localized: "Bonjour 无法启动：\(message)")
            )
        }
    }

    func connectSMBIfNeeded(for profiles: [IngestProfile]? = nil) {
        guard configuration.autoConnectSMB else { return }
        requestSMBConnection(manual: false, profiles: profiles)
    }

    func suggestSMBIfNeeded() {
        guard configuration.autoConnectSMB, configuration.smbURL.isEmpty else { return }
        let profiles = configuration.profiles
        detection?.cancel()
        detection = Task {
            let suggestion = await networkShares.suggestedShare(in: profiles)
            guard !Task.isCancelled, configuration.autoConnectSMB, configuration.smbURL.isEmpty,
                  configuration.profiles == profiles, let suggestion else { return }
            configuration.smbURL = suggestion.url.absoluteString
        }
    }

    private func requestSMBConnection(manual: Bool, profiles: [IngestProfile]? = nil) {
        guard monitoringStarted else { return }
        guard let share = SMBShare(configuration.smbURL) else {
            if manual {
                presentedError = String(localized: "请先填写有效的 SMB 地址，例如 smb://nas.example/Media")
            }
            return
        }
        let rules = profiles ?? configuration.profiles
        Task {
            let status = await networkShares.connectionStatus(share, profiles: rules, manual: manual)
            guard monitoringStarted, share.url == SMBShare(configuration.smbURL)?.url,
                  manual || (configuration.autoConnectSMB && rules.allSatisfy(configuration.profiles.contains)),
                  status != .unnecessary else { return }
            guard connectionGate.request(share, manual: manual, mounted: status == .mounted) else {
                if manual && status == .mounted && !isWorking && activity != .issue {
                    statusText = String(localized: "NAS 已连接")
                    detailText = String(localized: "目标网络卷当前可用，不需要重新连接 SMB")
                }
                return
            }
            if NSWorkspace.shared.open(share.url) {
                guard !isWorking, activity != .issue else { return }
                statusText = String(localized: "正在请求连接 NAS")
                detailText = String(localized: "如需登录，请在访达中完成")
            } else if manual {
                presentedError = String(localized: "访达未能打开共享位置")
            }
        }
    }

    func updateNetworkDiscovery() {
        guard monitoringStarted else {
            bonjourMonitor.stop()
            if !configuration.autoConnectSMB {
                localNetworkAccess = .notConfigured(String(localized: "未启用 NAS 自动发现"))
            }
            return
        }
        if configuration.autoConnectSMB {
            let override = configuration.bonjourServiceName.trimmingCharacters(in: .whitespacesAndNewlines)
            let name = SMBShare(configuration.smbURL)?.discoveryName(override: override) ?? override
            if bonjourMonitor.start(serviceName: name) {
                localNetworkAccess = .checking(String(localized: "正在启动 Bonjour…"))
            } else if name.isEmpty {
                localNetworkAccess = .notConfigured(String(localized: "请选择已挂载的共享文件夹，或填写 SMB 地址"))
            }
        } else {
            bonjourMonitor.stop()
            localNetworkAccess = .notConfigured(String(localized: "未启用 NAS 自动发现"))
        }
    }
}
