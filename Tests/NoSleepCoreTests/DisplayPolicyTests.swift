import NoSleepCore
import XCTest

final class DisplayPolicyTests: XCTestCase {
    private func action(power: PowerSource = .ac, hot: Bool = false, active: Bool = true,
                        mirror: Bool = true, closed: Bool? = false, external: Bool = false,
                        awake: Bool = true, locked: Bool = false) -> DisplayPolicy.Action {
        DisplayPolicy.action(power: power, tooHot: hot, sessionActive: active,
            mirrorEnabled: mirror, closed: closed, hasExternal: external, builtInAwake: awake,
            locked: locked)
    }

    func testPrepareOnlyOnOpenAwakePanel() {
        XCTAssertEqual(action(), .prepare)
        XCTAssertEqual(action(closed: true), .hold)
        XCTAssertEqual(action(awake: false), .hold)
        XCTAssertEqual(action(locked: true), .hold)
    }

    func testMissingReadingsDoNotRemoveTheOnlyDesktop() {
        XCTAssertEqual(action(closed: nil), .hold)
        XCTAssertEqual(action(power: .unknown), .hold)
        XCTAssertEqual(action(power: .unknown, closed: true, awake: false), .hold)
    }

    func testReleaseOnBatteryHeatOtherUserExternalDisplayOrOptOut() {
        for closed in [true, false] {
            XCTAssertEqual(action(power: .battery, closed: closed), .release)
            XCTAssertEqual(action(hot: true, closed: closed), .release)
            XCTAssertEqual(action(active: false, closed: closed), .release)
            XCTAssertEqual(action(mirror: false, closed: closed), .release)
            XCTAssertEqual(action(closed: closed, external: true), .release)
        }
    }
}
