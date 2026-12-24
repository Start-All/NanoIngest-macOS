import XCTest
import SwiftUI
import NanoIngestCore
@testable import NanoIngestApp

final class InterfaceMotionTests: XCTestCase {
    func testMotionCanOnlyBeReducedWithinTheApp() {
        var environment = EnvironmentValues()
        let system = environment.accessibilityReduceMotion
        environment.interfaceMotion = InterfaceMotion(reduced: true)
        XCTAssertTrue(environment.interfaceMotion.reduced)
        environment.interfaceMotion = InterfaceMotion(reduced: false)
        XCTAssertEqual(environment.interfaceMotion.reduced, system)
    }

    func testReducedMotionDoesNotScheduleCustomAnimations() {
        for reduced in [false, true] {
            let policy = InterfaceMotion(reduced: reduced)
            for animation in [policy.selection, policy.layout, policy.feedback, policy.hover, policy.progress] {
                XCTAssertEqual(animation == nil, reduced)
            }
        }
    }
}
