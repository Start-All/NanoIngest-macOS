import AppKit
import Foundation
import NanoIngestCore

extension AppModel {
    func openFilesAndFoldersSettings() {
        openSystemSettingsPane(
            "x-apple.systempreferences:com.apple.preference.security?Privacy_FilesAndFolders"
        )
    }

    func openLocalNetworkSettings() {
        openSystemSettingsPane(
            "x-apple.systempreferences:com.apple.preference.security?Privacy_LocalNetwork"
        )
    }

    func openNotificationSettings() {
        openSystemSettingsPane(
            "x-apple.systempreferences:com.apple.Notifications-Settings.extension"
        )
    }

    func revealApplication() {
        NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
    }

    private func openSystemSettingsPane(_ rawURL: String) {
        guard let url = URL(string: rawURL) else { return }
        NSWorkspace.shared.open(url)
    }

    func refreshPermissionStatus() {
        guard hasStarted else { return }
        scheduleAccessCheck(immediate: true)
        refreshNotificationPermission()
        updateNetworkDiscovery()
    }

    func scheduleAccessCheck(immediate: Bool = false) {
        guard monitoringStarted else { return }
        accessTask?.cancel()
        accessTask = Task { [weak self, configuration, access] in
            if !immediate {
                do { try await Task.sleep(for: .milliseconds(350)) } catch { return }
            }
            guard let report = await access.inspect(configuration), !Task.isCancelled, let self,
                  self.configuration.profiles == configuration.profiles,
                  self.configuration.stagingFolder == configuration.stagingFolder else { return }
            self.ruleAccess = report.profiles
            self.stagingAccess = report.staging
            if report.configuration != configuration, self.canChangeFolders {
                // Refreshing a bookmark must not redirect a pending delivery.
                do {
                    try report.configuration.validateQueue(self.library.queued, previousFolder: configuration.stagingFolder)
                } catch { return }
                var current = self.configuration
                current.profiles = report.configuration.profiles
                current.stagingFolder = report.configuration.stagingFolder
                self.configuration = current
            }
        }
    }

    func testSourceAccess(for profileID: UUID) {
        guard let rule = configuration.profiles.first(where: { $0.id == profileID }) else { return }
        updateAccess(for: profileID, source: .checking())
        Task {
            let result = await access.checkSource(rule.source)
            guard configuration.profiles.contains(rule) else { return }
            updateAccess(for: profileID, source: result)
            reportTest(result)
        }
    }

    func testDestination(for profileID: UUID) {
        guard let rule = configuration.profiles.first(where: { $0.id == profileID }) else { return }
        updateAccess(for: profileID, destination: .checking())
        Task {
            let result = await access.checkStorage(rule.destination, queue: false, test: true)
            guard configuration.profiles.contains(rule) else { return }
            updateAccess(for: profileID, destination: result)
            reportTest(result)
        }
    }

    func reveal(_ record: ImportLedgerRecord, localCopy: Bool = false) {
        let reference: FolderReference
        let path: String
        if localCopy || record.status == .staged {
            reference = configuration.stagingFolder
            path = record.stagedRelativePath
        } else {
            guard let rule = configuration.profiles.first(where: { $0.id == record.profileID }),
                  (rule.destination.displayPath as NSString).expandingTildeInPath == record.destinationIdentity else {
                presentedError = String(localized: "原目标已更改。请在文件信息中查看当时的保存位置。")
                return
            }
            reference = rule.destination
            path = record.destinationRelativePath
        }
        Task {
            do {
                let url = try await access.fileURL(reference, path: path)
                NSWorkspace.shared.activateFileViewerSelecting([url])
            } catch {
                presentedError = String(localized: "找不到该副本。请检查存储设备及文件夹权限。")
            }
        }
    }

    func reveal(_ folder: FolderReference) {
        Task {
            do {
                let url = try await access.folderURL(folder)
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                NSWorkspace.shared.selectFile(nil, inFileViewerRootedAtPath: url.path)
            } catch {
                presentedError = error.localizedDescription
            }
        }
    }

    func testStagingFolder() {
        let reference = configuration.stagingFolder
        stagingAccess = .checking()
        Task {
            let result = await access.checkStorage(reference, queue: true, test: true)
            guard configuration.stagingFolder == reference else { return }
            stagingAccess = result
            reportTest(result)
        }
    }

    private func updateAccess(for id: UUID, source: PermissionCheck? = nil, destination: PermissionCheck? = nil) {
        let previous = ruleAccess[id]
        ruleAccess[id] = RuleAccess(source: source ?? previous?.source ?? .checking(),
                                    destination: destination ?? previous?.destination ?? .checking())
    }

    private func reportTest(_ result: PermissionCheck) {
        if result.state == .granted {
            guard !isWorking, activity != .issue else { return }
            statusText = String(localized: "检查通过")
            detailText = result.detail
        } else {
            presentedError = result.detail
        }
    }
}
