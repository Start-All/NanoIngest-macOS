import XCTest
import UserNotifications
import NanoIngestCore
@testable import NanoIngestApp

final class NotificationPermissionTests: XCTestCase {
    @MainActor
    func testLatePermissionResultCannotReplaceTheLatestCheck() async throws {
        let model = AppModel(preview: AppConfiguration())
        let started = expectation(description: "First status query started")
        var original: CheckedContinuation<UNAuthorizationStatus, Never>?
        model.refreshNotificationPermission {
            await withCheckedContinuation {
                original = $0
                started.fulfill()
            }
        }
        let first = try XCTUnwrap(model.notificationTask)
        await fulfillment(of: [started], timeout: 2)
        model.refreshNotificationPermission { .authorized }
        await model.notificationTask?.value
        original?.resume(returning: .denied)
        await first.value
        XCTAssertTrue(first.isCancelled)
        XCTAssertEqual(model.notificationAccess.state, .granted)
    }

    @MainActor
    func testUndeterminedPermissionDistinguishesDisabledFromPendingSetup() async {
        let model = AppModel(preview: AppConfiguration())
        model.refreshNotificationPermission { .notDetermined }
        await model.notificationTask?.value
        XCTAssertEqual(model.notificationAccess.state, .notConfigured)
        model.configuration.notificationsEnabled = true
        model.refreshNotificationPermission { .notDetermined }
        await model.notificationTask?.value
        XCTAssertEqual(model.notificationAccess.state, .actionRequired)
    }
}
