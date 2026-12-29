import XCTest
import NoSleepCore

final class PowerPolicyTests: XCTestCase {
    private var policy = PowerPolicy()

    private func sample(
        _ source: PowerSource, closed: Bool? = true, hot: Bool = false, confirming: Bool = false
    ) -> PowerPolicy.Action {
        policy.update(source: source, lidClosed: closed, tooHot: hot, confirming: confirming)
    }

    func testACIsIndependentOfLidAndYieldsToThermalProtection() {
        XCTAssertEqual(sample(.ac, closed: false), .keepAwake)
        XCTAssertEqual(sample(.ac), .keepAwake)
        XCTAssertEqual(sample(.ac, hot: true), .allowSleep)
        XCTAssertEqual(sample(.ac, closed: nil), .keepAwake)
    }

    func testClosedUnplugRequiresConfirmationAndCanOnlyRequestSleepOnce() {
        XCTAssertEqual(sample(.ac), .keepAwake)
        XCTAssertEqual(sample(.battery), .confirmUnplug)
        XCTAssertEqual(sample(.battery), .confirmUnplug)
        XCTAssertEqual(sample(.battery, confirming: true), .requestSleep)
        XCTAssertEqual(policy.finishRequest(released: true) { .accepted }, .allowSleep)
        XCTAssertEqual(sample(.battery, confirming: true), .allowSleep)
        XCTAssertEqual(sample(.battery), .allowSleep)
    }

    func testReplugOrOpeningLidDuringDelayCancelsSleep() {
        XCTAssertEqual(sample(.ac), .keepAwake)
        XCTAssertEqual(sample(.battery), .confirmUnplug)
        XCTAssertEqual(sample(.ac, confirming: true), .keepAwake)
        XCTAssertEqual(sample(.battery), .confirmUnplug)
        XCTAssertEqual(sample(.battery, closed: false, confirming: true), .allowSleep)
        XCTAssertEqual(sample(.battery), .allowSleep)
        XCTAssertEqual(sample(.ac), .keepAwake)
        XCTAssertEqual(sample(.battery), .confirmUnplug)
        XCTAssertEqual(sample(.unknown, closed: false, confirming: true), .allowSleep)
        XCTAssertEqual(sample(.battery), .allowSleep)
    }

    func testOpenLidUnplugAndSubsequentBatteryEventsLeaveSleepToMacOS() {
        XCTAssertEqual(sample(.ac), .keepAwake)
        XCTAssertEqual(sample(.battery, closed: false), .allowSleep)
        XCTAssertEqual(sample(.battery), .allowSleep)
    }

    func testUnknownPowerOrLidPreservesPendingConfirmation() {
        XCTAssertEqual(sample(.ac), .keepAwake)
        XCTAssertEqual(sample(.unknown), .allowSleep)
        XCTAssertEqual(sample(.battery, closed: nil), .confirmUnplug)
        XCTAssertEqual(sample(.unknown, confirming: true), .confirmUnplug)
        XCTAssertEqual(sample(.battery, closed: nil, confirming: true), .confirmUnplug)
        XCTAssertEqual(sample(.battery, confirming: true), .requestSleep)
        XCTAssertEqual(policy.finishRequest(released: true) { .accepted }, .allowSleep)
    }

    func testFailedReleaseAndFailedRequestAreRetriedBeforeSuccess() {
        XCTAssertEqual(sample(.ac), .keepAwake)
        XCTAssertEqual(sample(.battery), .confirmUnplug)
        XCTAssertEqual(sample(.battery, confirming: true), .requestSleep)
        XCTAssertEqual(policy.finishRequest(released: false) {
            XCTFail("Must release assertions first")
            return .accepted
        }, .confirmUnplug)
        XCTAssertEqual(sample(.battery, confirming: true), .requestSleep)
        XCTAssertEqual(policy.finishRequest(released: true) {
            .attempt(lidClosed: true, source: .battery) { false }
        }, .confirmUnplug)
        XCTAssertEqual(sample(.battery, confirming: true), .requestSleep)
        XCTAssertEqual(policy.finishRequest(released: true) {
            .attempt(lidClosed: true, source: .battery) { true }
        }, .allowSleep)
        XCTAssertEqual(sample(.battery, confirming: true), .allowSleep)
    }

    func testInconclusiveFinalReadingDoesNotSleepOrSpinForever() {
        XCTAssertEqual(sample(.ac), .keepAwake)
        XCTAssertEqual(sample(.battery), .confirmUnplug)
        for attempt in 1...3 {
            XCTAssertEqual(sample(.battery), .confirmUnplug)
            XCTAssertEqual(sample(.battery, confirming: true), .requestSleep)
            XCTAssertEqual(policy.finishRequest(released: true) {
                .attempt(lidClosed: attempt == 1 ? nil : true, source: attempt == 1 ? .battery : .unknown) {
                    XCTFail("Inconclusive reading")
                    return true
                }
            }, attempt == 3 ? .allowSleep : .confirmUnplug)
        }
        XCTAssertEqual(sample(.battery, confirming: true), .allowSleep)
        XCTAssertEqual(sample(.ac), .keepAwake)
        XCTAssertEqual(sample(.battery), .confirmUnplug)
    }

    func testFinalReconnectionOrLidOpeningCancelsWithoutRetry() {
        for (closed, source) in [(true, PowerSource.ac), (false, .battery)] {
            XCTAssertEqual(sample(.ac), .keepAwake)
            XCTAssertEqual(sample(.battery), .confirmUnplug)
            XCTAssertEqual(sample(.battery, confirming: true), .requestSleep)
            XCTAssertEqual(policy.finishRequest(released: true) {
                .attempt(lidClosed: closed, source: source) {
                    XCTFail("Reconnected or reopened")
                    return true
                }
            }, .allowSleep)
            XCTAssertEqual(sample(.battery), .allowSleep)
        }
    }

    func testBootAndWakeOnBatteryDoNotCreateASleepLoop() {
        XCTAssertEqual(sample(.battery), .allowSleep)
        XCTAssertEqual(sample(.ac), .keepAwake)
        XCTAssertEqual(sample(.battery), .confirmUnplug)
        policy = PowerPolicy() // System slept naturally before confirmation.
        XCTAssertEqual(sample(.battery, confirming: true), .allowSleep)
        XCTAssertEqual(sample(.ac), .keepAwake)
    }
}
