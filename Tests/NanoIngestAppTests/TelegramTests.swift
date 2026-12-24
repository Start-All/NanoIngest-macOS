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

private actor SlowTransport {
    private(set) var trace: [String] = []

    func submit(_ text: String, started: XCTestExpectation) async {
        trace.append("start \(text)")
        if text == "old" {
            started.fulfill()
            try? await Task.sleep(for: .seconds(2))
            // Network cancellation is cooperative. Model a request still
            // retiring while a replacement account has a ready message.
            for _ in 0..<100 { await Task.yield() }
        }
        trace.append("end \(text)")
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

    func testFailedSourceCleanupIsReportedEvenWhenTheCopySucceeded() throws {
        var copy = event(.imported, message: "camera busy")
        copy.sourceRemoval = .failed
        let notices = TelegramComposer(settings).results([copy], resuming: false)
        XCTAssertEqual(notices.count, 1)
        XCTAssertTrue(try XCTUnwrap(notices.first).text.contains("camera busy"))

        var alertsOnly = settings
        alertsOnly.notifyOnSuccess = false
        XCTAssertEqual(TelegramComposer(alertsOnly).results([copy], resuming: false).count, 1)
        alertsOnly.notifyOnFailure = false
        XCTAssertTrue(TelegramComposer(alertsOnly).results([copy], resuming: false).isEmpty)
    }

    func testRedactionTrimsPastedCredentialsAndKeepsLongUnicodeNoticeIntact() throws {
        let secret = UUID().uuidString
        let recipient = UUID().uuidString
        var account = settings
        account.botToken = ["", secret, ""].joined(separator: " ")
        account.chatID = ["", recipient, ""].joined(separator: "\n")
        let composer = TelegramComposer(account, now: clock)
        let error = event(.failed, message: "\(secret), \(recipient): " + String(repeating: "❤️", count: 350))
        let message = try XCTUnwrap(composer.results(Array(repeating: error, count: 25), resuming: false).first)
        XCTAssertFalse(message.text.contains(secret))
        XCTAssertFalse(message.text.contains(recipient))
        XCTAssertLessThanOrEqual(message.text.utf16.count, 4_000)
        XCTAssertTrue(message.text.hasSuffix(composer.timestamp))
    }

    func testUnicodeLimitUsesAnIntactCharacterBoundary() throws {
        let token = "1:" + UUID().uuidString
        let emoji = "👩🏽‍💻"
        let request = try TelegramClient.request(token: token, chatID: "123456",
                                                 text: String(repeating: emoji, count: 1_500))
        let body = try XCTUnwrap(request.httpBody)
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: body) as? [String: Any])
        let text = try XCTUnwrap(json["text"] as? String)
        XCTAssertEqual(text.count, 4_000 / emoji.utf16.count)
        XCTAssertTrue(text.hasSuffix(emoji))
    }

    func testCompletedUploadWithoutMediaDateIsStillReported() throws {
        var upload = event(.imported)
        upload.mediaDate = nil
        let report = try XCTUnwrap(TelegramComposer(settings).results([upload], resuming: true).first)
        XCTAssertFalse(report.text.contains(String(localized: "无新上传")))
    }

    func testLargeDateAndReasonBreakdownsRetainTotals() throws {
        let composer = TelegramComposer(settings, now: clock)
        let uploads = (0..<400).map { offset -> TransferEvent in
            var clip = event(.imported)
            clip.mediaDate = clock.addingTimeInterval(Double(offset) * 86_400)
            return clip
        }
        let queued = (0..<25).map { event(.staged, message: "\($0) " + String(repeating: "X", count: 280)) }
        let batch = composer.results(uploads + queued, resuming: false)
        XCTAssertEqual(batch.count, 2)
        XCTAssertTrue(try XCTUnwrap(batch.first).text.contains(String(localized: "已上传：\(uploads.count)")))
        XCTAssertTrue(try XCTUnwrap(batch.last).text.contains(String(localized: "本次新增待传：\(queued.count)")))
        let resumed = try XCTUnwrap(composer.results(uploads + [event(.failed)], resuming: true).first)
        XCTAssertTrue(resumed.text.contains(String(localized: "已补传：\(uploads.count)")))
        XCTAssertTrue(resumed.text.contains("clip.MP4"))
    }

    @MainActor
    func testEditingCredentialsDisablesAutomaticDeliveryUntilReenabled() {
        let model = AppModel(preview: AppConfiguration(telegram: settings))
        let first = UUID().uuidString
        model.updateTelegramCredential(\.botToken, to: first)
        XCTAssertFalse(model.configuration.telegram.enabled)
        model.configuration.telegram.enabled = true
        model.updateTelegramCredential(\.botToken, to: first)
        XCTAssertTrue(model.configuration.telegram.enabled)
        model.updateTelegramCredential(\.chatID, to: UUID().uuidString)
        XCTAssertFalse(model.configuration.telegram.enabled)
        XCTAssertTrue(model.composer.results([event(.imported)], resuming: false).isEmpty)
    }

    @MainActor
    func testAccountChangeWaitsForCancellationAndDropsOldCompletions() async {
        let started = expectation(description: "First request started")
        let fake = SlowTransport()
        let outbox = TelegramOutbox { _, _, text in await fake.submit(text, started: started) }
        var replies: [String] = []
        func submit(_ text: String) {
            outbox.enqueue(TelegramNotice(text: text, confirmation: text), using: settings) { result in
                replies.append((try? result.get()) ?? "failure")
            }
        }
        submit("old")
        submit("pending")
        await fulfillment(of: [started], timeout: 2)
        outbox.cancel()
        submit("new")
        await outbox.drain()
        let trace = await fake.trace
        XCTAssertEqual(trace, ["start old", "end old", "start new", "end new"])
        XCTAssertEqual(replies, ["new"])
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
