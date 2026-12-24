import XCTest
import SwiftUI
@testable import NanoIngestApp

final class BrowserLayoutTests: XCTestCase {
    func testMetadataColumnsFollowTableWidth() {
        let widths: [(CGFloat, Visibility, Visibility, Visibility)] = [
            (440, .hidden, .hidden, .hidden),
            (520, .visible, .hidden, .hidden),
            (680, .visible, .visible, .hidden),
            (905, .visible, .visible, .visible)
        ]
        for (width, size, updated, location) in widths {
            let layout = BrowserColumns(width: width)
            XCTAssertEqual(layout.size, size)
            XCTAssertEqual(layout.updated, updated)
            XCTAssertEqual(layout.location, location)
            XCTAssertGreaterThanOrEqual(layout.nameLimit(in: width), 224)
        }
    }

    func testInspectorDependsOnWholeDetailWidth() {
        XCTAssertNil(BrowserPresentation(width: 0))
        XCTAssertNil(BrowserPresentation(width: 100))
        XCTAssertEqual(BrowserPresentation(width: 680), .compact)
        XCTAssertEqual(BrowserPresentation(width: 960 - 215), .compact)
        XCTAssertEqual(BrowserPresentation(width: 1120 - 215), .regular)
    }
}
