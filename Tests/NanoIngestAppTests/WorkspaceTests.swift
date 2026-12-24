import XCTest
import SwiftUI
import NanoIngestCore
@testable import NanoIngestApp

final class WorkspaceTests: XCTestCase {
    func testInitialWindowFitsTheUsableDisplay() {
        XCTAssertEqual(ImportWindowLayout.initialSize(in: CGSize(width: 1920, height: 960)),
                       ImportWindowLayout.preferred)
        let laptop = ImportWindowLayout.initialSize(in: CGSize(width: 1024, height: 690))
        XCTAssertLessThan(laptop.width, 1024)
        XCTAssertLessThan(laptop.height, 690)
        XCTAssertEqual(ImportWindowLayout.initialSize(in: CGSize(width: 700, height: 480)),
                       ImportWindowLayout.minimum)
    }

    func testSidebarRespectsManualVisibilityDuringResizing() {
        var sidebar = SidebarPresentation()
        sidebar.resize(to: .init(1024))
        sidebar.resize(to: .init(780))
        XCTAssertEqual(sidebar.visibility, .detailOnly)
        sidebar.resize(to: .init(805))
        XCTAssertEqual(sidebar.visibility, .detailOnly)
        sidebar.resize(to: .init(890))
        XCTAssertEqual(sidebar.visibility, .all)

        sidebar.select(.detailOnly)
        sidebar.resize(to: .narrow)
        sidebar.resize(to: .wide)
        XCTAssertEqual(sidebar.visibility, .detailOnly)

        sidebar.select(.all)
        sidebar.resize(to: .narrow)
        sidebar.select(.all)
        sidebar.resize(to: .intermediate)
        sidebar.resize(to: .narrow)
        XCTAssertEqual(sidebar.visibility, .all)
        sidebar.select(.detailOnly)
        sidebar.resize(to: .wide)
        XCTAssertEqual(sidebar.visibility, .detailOnly)
    }

    @MainActor
    func testMenuBarIconUsesCloudDriveOnlyWhenIdle() {
        let model = AppModel(preview: AppConfiguration())
        XCTAssertEqual(model.statusSymbol, "externaldrive.badge.icloud")

        model.ledgerRecords = [queuedFile()]
        XCTAssertEqual(model.statusSymbol, "tray.full")
        model.activity = .issue
        XCTAssertEqual(model.statusSymbol, "exclamationmark.triangle")
        model.isWorking = true
        XCTAssertEqual(model.statusSymbol, "arrow.triangle.2.circlepath")

        model.isWorking = false
        model.activity = .idle
        model.configurationIssue = "Invalid settings"
        XCTAssertEqual(model.statusSymbol, "exclamationmark.triangle")
        model.configurationIssue = nil
        XCTAssertEqual(model.statusSymbol, "tray.full")
        model.ledgerRecords = []
        XCTAssertEqual(model.statusSymbol, "externaldrive.badge.icloud")
    }

    @MainActor
    func testSidebarGroupsAndLiveTitle() {
        XCTAssertEqual(Workspace.workItems, [.monitor, .queue, .history])
        XCTAssertEqual(Workspace.managementItems, [.rules, .preferences(.storage)])
        XCTAssertEqual(Workspace.monitor.displayTitle(transferring: false), Workspace.monitor.title)
        XCTAssertEqual(Workspace.monitor.displayTitle(transferring: true), String(localized: "自动导入"))
        for page in Workspace.workItems.dropFirst() + Workspace.managementItems {
            XCTAssertEqual(page.displayTitle(transferring: true), page.title)
        }
    }

    @MainActor
    func testStorageShortcutAndSettingsPickerShareSelection() {
        let state = LibraryState()
        state.navigate(.preferences(.storage))
        XCTAssertEqual(state.preference, .storage)
        XCTAssertFalse(state.settingsSelected)
        state.preferences(.general)
        XCTAssertTrue(state.settingsSelected)
        XCTAssertEqual(state.preference, .general)
        state.preference = .storage
        XCTAssertEqual(state.screen, .preferences(.storage))
        XCTAssertFalse(state.settingsSelected)
        state.preference = .notifications
        XCTAssertTrue(state.settingsSelected)
        state.sheet = .activity
        XCTAssertEqual(state.screen, .preferences(.notifications))
        XCTAssertTrue(state.settingsSelected)
        state.show(.all)
        XCTAssertEqual(state.screen, .history)
        XCTAssertNil(state.sheet)
        XCTAssertFalse(state.settingsSelected)
    }

    @MainActor
    func testOnlyTheOverviewChangesBetweenIdleAndTransferring() {
        let state = LibraryState()
        XCTAssertEqual(state.screen, .monitor)
        let configuration = AppConfiguration()
        let id = configuration.profiles[0].id
        var statistics = TransferStatistics()
        let firstLaunch = AppModel(preview: configuration)
        XCTAssertTrue(firstLaunch.needsPairing)
        XCTAssertFalse(firstLaunch.showsTransfer)
        firstLaunch.isWorking = true
        firstLaunch.activity = .scanning
        XCTAssertFalse(firstLaunch.showsTransfer)
        for resuming in [true, false] {
            statistics.begin(profileID: id, resuming: resuming)
            let preparing = AppModel(preview: configuration, statistics: statistics)
            preparing.activity = resuming ? .resuming : .importing
            preparing.isWorking = true
            XCTAssertFalse(preparing.showsTransfer, "A same-name skip should never open the transfer page")
            statistics.observe(TransferProgress(profileName: "Camera", filename: "sample.MP4",
                                                completedBytes: 0, totalBytes: 100), uptime: 1)
            let active = AppModel(preview: configuration, statistics: statistics)
            active.activity = resuming ? .resuming : .importing
            active.isWorking = true
            XCTAssertTrue(active.showsTransfer, "A pass becomes visible when the first stream opens")
            state.navigate(.rules)
            active.progress = TransferProgress(profileName: "Camera", filename: "sample.MP4",
                                                completedBytes: 100, totalBytes: 100, readBackBytes: 23)
            XCTAssertTrue(active.showsTransfer)
            XCTAssertEqual(active.progress?.fraction, 0.23)
            XCTAssertEqual(state.screen, .rules)
            active.progress = nil
            XCTAssertTrue(active.showsTransfer)
            statistics.finish([])
            let finished = AppModel(preview: configuration, statistics: statistics)
            finished.isWorking = true
            finished.activity = active.activity
            XCTAssertFalse(finished.showsTransfer)
            active.isWorking = false
            XCTAssertFalse(active.showsTransfer)
        }
    }

    @MainActor
    func testOpeningAReceiptFromHomeClearsIncompatibleSearchAndQueueSelections() {
        let state = LibraryState()
        let file = queuedFile()
        state.show(.staged)
        XCTAssertEqual(state.screen, .queue)
        state.query.text = "unrelated"
        state.selected = [.file(UUID())]
        state.inspect(file)
        XCTAssertEqual(state.screen, .history)
        XCTAssertEqual(state.query, HistoryQuery(order: .newest))
        XCTAssertEqual(state.selected, [.file(file.id)])
        XCTAssertTrue(state.inspector)
        state.preferences(.storage)
        XCTAssertEqual(state.preference, .storage)
        XCTAssertEqual(state.screen, .preferences(.storage))
        XCTAssertFalse(state.inspector)
        XCTAssertTrue(state.selected.isEmpty)
        state.sheet = .access
        state.editRule(file.profileID)
        XCTAssertNil(state.sheet)
        XCTAssertEqual(state.profileID, file.profileID)
        XCTAssertEqual(state.screen, .rules)
    }

    @MainActor
    func testQueueRetainsItsLocationsAndRuleWhenSettingsChange() {
        let file = queuedFile()
        var profile = IngestProfile(id: file.profileID, destination: FolderReference(displayPath: file.destinationIdentity))
        profile.source.authorizationFolder = FolderReference(displayPath: "/Volumes/CameraDemo/DCIM")
        let model = AppModel(preview: AppConfiguration(profiles: [profile], importOnConnect: false))
        model.ledgerRecords = [file]
        XCTAssertTrue(model.canScan)
        XCTAssertTrue(model.canResume)
        XCTAssertFalse(model.setDestination(FolderReference(displayPath: "/Volumes/ExampleNAS/Other"), for: profile.id))
        XCTAssertEqual(model.configuration.profiles[0].destination, profile.destination)
        XCTAssertTrue(model.setDestination(profile.destination, for: profile.id))
        XCTAssertFalse(model.setStagingFolder(FolderReference(displayPath: "~/Movies/OtherQueue")))
        model.removeProfile(profile.id)
        XCTAssertEqual(model.configuration.profiles.map(\.id), [file.profileID])
        model.configuration.profiles[0].enabled = false
        XCTAssertFalse(model.canResume)
        model.ledgerRecords = []
        XCTAssertTrue(model.setStagingFolder(FolderReference(displayPath: "~/Movies/OtherQueue")))
        model.removeProfile(profile.id)
        XCTAssertNotEqual(model.configuration.profiles[0].id, file.profileID)
    }

    @MainActor
    func testInlineEditsCannotRedirectAnActiveCopy() {
        let configuration = AppConfiguration()
        let model = AppModel(preview: configuration)
        model.isWorking = true
        XCTAssertFalse(model.canChangeFolders)
        XCTAssertFalse(model.setDestination(FolderReference(displayPath: "/Volumes/ExampleNAS/Clips"),
                                            for: configuration.profiles[0].id))
        XCTAssertFalse(model.setStagingFolder(FolderReference(displayPath: "~/Movies/OtherQueue")))
        model.removeProfile(configuration.profiles[0].id)
        XCTAssertEqual(model.configuration, configuration)
    }

    private func queuedFile() -> ImportLedgerRecord {
        ImportLedgerRecord(quickKey: "test", profileID: UUID(), sourceRelativePath: "DCIM/DJI_001/sample.MP4",
                           sourceByteCount: 128, sourceModifiedAt: Date(), contentSHA256: "",
                           destinationIdentity: "/Volumes/ExampleNAS/Clips", destinationRelativePath: "sample.MP4",
                           stagedRelativePath: "example/sample.MP4", status: .staged)
    }

    @MainActor
    func testQueueStatusOnlyUsesRulesWithQueuedFiles() {
        let file = queuedFile()
        var off = IngestProfile(id: file.profileID, enabled: false,
                                destination: FolderReference(displayPath: file.destinationIdentity))
        off.source.authorizationFolder = FolderReference(displayPath: "/Volumes/CameraDemo/DCIM")
        var other = off
        other.id = UUID()
        other.enabled = true
        let model = AppModel(preview: AppConfiguration(profiles: [off, other]))
        model.ledgerRecords = [file]
        model.ruleAccess[other.id] = RuleAccess(source: .checking(), destination: .unavailable("Offline"))
        model.ruleAccess[off.id] = RuleAccess(source: .checking(), destination: .granted("OK"))
        XCTAssertFalse(model.allQueueDestinationsOffline)
        XCTAssertEqual(model.enabledQueueCount, 0)
        XCTAssertTrue(model.queueNeedsRule)
        XCTAssertFalse(model.canResume)
        model.configuration.profiles[0].enabled = true
        XCTAssertTrue(model.canResume)
        XCTAssertEqual(model.enabledQueueCount, 1)
        XCTAssertFalse(model.queueNeedsRule)
        model.ruleAccess[off.id] = RuleAccess(source: .checking(), destination: .unavailable("Offline"))
        XCTAssertTrue(model.allQueueDestinationsOffline)
        model.ledgerRecords = []
        XCTAssertFalse(model.allQueueDestinationsOffline)
        XCTAssertFalse(model.queueNeedsRule)
    }

    func testOriginalsAndVerificationRespectActualTransferMode() {
        var rule = IngestProfile(transferMode: .alwaysStage, verification: .none,
                                 deleteSourceAfterVerifiedImport: true)
        XCTAssertFalse(rule.canDeleteOriginals)
        XCTAssertEqual(rule.verificationDescription, VerificationMode.none.displayName)
        rule.transferMode = .directOnly
        XCTAssertTrue(rule.canDeleteOriginals)
        XCTAssertEqual(rule.verificationDescription, VerificationMode.sha256.displayName)
        rule.transferMode = .directWithStaging
        XCTAssertNotEqual(rule.verificationDescription, VerificationMode.none.displayName)
        rule.deleteSourceAfterVerifiedImport = false
        XCTAssertEqual(rule.verificationDescription, VerificationMode.none.displayName)
    }
}
