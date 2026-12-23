import XCTest
import NanoIngestCore
@testable import NanoIngestApp

private actor FakeTransport {
    var sent = [String]()
    func submit(_ text: String) throws {
        sent.append(text)
        if text == "fail" { throw TelegramError.network }
    }
}

final class TelegramTests: XCTestCase {
    private let rule = IngestProfile(name: "Nano", destination: FolderReference(displayPath: "/Example/Media"))
    private let clock = Date(timeIntervalSince1970: 1_767_225_600)
    private let settings = TelegramSettings(enabled: true)

    private func event(_ status: TransferStatus, message: String = "") -> TransferEvent {
        TransferEvent(profileID: rule.id, profileName: rule.name, sourceDeviceName: "CameraDemo",
                      sourcePath: "/Example/clip.MP4", destinationPath: "/Example/Media/clip.MP4",
                      byteCount: 10, status: status, message: message, mediaDate: clock,
                      mediaTimeZoneIdentifier: "America/Los_Angeles")
    }

    func testSeparateSummariesKeepTheMediaZoneAndOmitPrivatePaths() throws {
        var preferences = settings
        let privateValue = UUID().uuidString
        preferences.botToken = privateValue
        preferences.chatID = privateValue
        let composer = TelegramComposer(preferences, now: clock)
        let batch = [event(.imported), event(.skipped), event(.staged, message: "offline"),
                     event(.failed, message: "\(privateValue) /Example/hidden")]
        let results = composer.results(batch, resuming: false)
        XCTAssertEqual(results.count, 3)
        XCTAssertTrue(results[0].text.contains("2025"))
        XCTAssertTrue(results[1].text.contains("offline"))
        XCTAssertTrue(results[2].text.contains("clip.MP4"))
        XCTAssertFalse(results.contains { $0.text.contains("/Example") || $0.text.contains(privateValue) })
        let flush = composer.results(batch, resuming: true)
        XCTAssertEqual(flush.count, 1)
        let repeated = Array(repeating: event(.failed, message: String(repeating: "X", count: 800)), count: 400)
        let error = try XCTUnwrap(composer.results(repeated, resuming: true).first)
        XCTAssertLessThan(error.text.count, 4_000)
        XCTAssertTrue(error.text.hasSuffix(composer.timestamp))
    }

    func testEveryOptOutAndMasterSwitch() throws {
        let volume = VolumeDescriptor(mountURL: URL(fileURLWithPath: "/Example"), volumeName: "CameraDemo")
        let context = TransferStartContext(profileID: rule.id, profileName: rule.name,
                                           sourcePath: "test", filename: "clip.MP4", byteCount: 5)
        let mix = [event(.imported), event(.staged), event(.failed)]
        let on = TelegramComposer(settings)
        XCTAssertNotNil(on.connected(volume, profiles: [rule]))
        XCTAssertNil(on.connected(volume, profiles: []))
        XCTAssertNotNil(on.start(context))
        XCTAssertNotNil(on.ejected(volume, reason: "done"))
        let resume = try XCTUnwrap(on.resume(context, profiles: [rule], ledger: []))
        XCTAssertTrue(resume.text.contains("Media"))
        XCTAssertFalse(resume.text.contains("/Example"))
        for switches in [TelegramSettings(), TelegramSettings(enabled: true, notifyOnDeviceConnected: false,
                notifyOnStart: false, notifyOnSuccess: false, notifyOnStaged: false, notifyOnFailure: false,
                notifyOnStagingFlush: false, notifyOnSafeEject: false)] {
            let off = TelegramComposer(switches)
            XCTAssertNil(off.connected(volume, profiles: [rule]))
            XCTAssertNil(off.start(context))
            XCTAssertNil(off.resume(context, profiles: [rule], ledger: []))
            XCTAssertNil(off.ejected(volume, reason: "done"))
            XCTAssertTrue(off.results(mix, resuming: false).isEmpty)
            XCTAssertTrue(off.results(mix, resuming: true).isEmpty)
            XCTAssertTrue(off.test().isTest)
        }
    }

    @MainActor
    func testFailedRequestDoesNotReorderOrBlockLaterMessages() async {
        let fake = FakeTransport()
        let outbox = TelegramOutbox { _, _, text in try await fake.submit(text) }
        var receipts: [String] = []
        let order = ["connect", "start", "fail", "finish", "eject"]
        for label in order {
            outbox.enqueue(TelegramNotice(text: label, confirmation: label), using: settings) { result in
                receipts.append((try? result.get()) ?? "error")
            }
        }
        await outbox.drain()
        let sent = await fake.sent
        XCTAssertEqual(sent, order)
        XCTAssertEqual(receipts, ["connect", "start", "error", "finish", "eject"])
        outbox.enqueue(TelegramNotice(text: "cancel", confirmation: ""), using: settings) { _ in XCTFail() }
        outbox.cancel()
        await Task.yield()
        let remaining = await fake.sent
        XCTAssertEqual(remaining, order)
    }

    func testConstructingARequestDoesNotSendOrExposeCredentialsInTheBody() throws {
        XCTAssertThrowsError(try TelegramClient.request(token: "", chatID: "", text: "test"))
        let token = "1:" + UUID().uuidString
        let request = try TelegramClient.request(token: token, chatID: "123456", text: "test")
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertEqual(request.url?.scheme, "https")
        XCTAssertEqual(request.url?.host, "api.telegram.org")
        XCTAssertFalse(String(decoding: try XCTUnwrap(request.httpBody), as: UTF8.self).contains(token))
    }
}
