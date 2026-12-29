import Foundation
import IOKit.pwr_mgt
import NoSleepCore

/// Only hold process-owned assertions. powerd releases them if the daemon exits.
final class SystemSleep {
    private var assertions: [String: IOPMAssertionID] = [:]

    func apply(awake: Bool) -> Bool {
        var succeeded = true
        if awake {
            for type in [kIOPMAssertPreventUserIdleSystemSleep, kIOPMAssertionTypePreventSystemSleep]
                where assertions[type] == nil {
                var id = IOPMAssertionID(kIOPMNullAssertionID)
                let result = IOPMAssertionCreateWithName(
                    type as CFString, IOPMAssertionLevel(kIOPMAssertionLevelOn),
                    "NoSleep on external power" as CFString, &id
                )
                if result == kIOReturnSuccess {
                    assertions[type] = id
                } else {
                    log.error("Could not acquire \(type, privacy: .public): \(result)")
                    succeeded = false
                }
            }
        } else {
            for (type, id) in assertions {
                let result = IOPMAssertionRelease(id)
                if result == kIOReturnSuccess || result == kIOReturnNotFound {
                    assertions[type] = nil
                } else {
                    log.error("Could not release \(type, privacy: .public): \(result)")
                    succeeded = false
                }
            }
        }

        return succeeded
    }

    func requestSleepIfUnplugged() -> PowerPolicy.SleepResult {
        let port = IOPMFindPowerManagement(kIOMainPortDefault)
        guard port != IO_OBJECT_NULL else {
            log.error("Power management service unavailable")
            return .retry
        }
        defer { IOServiceClose(port) }
        return .attempt(lidClosed: Sensors.lidClosed(), source: Sensors.powerSource()) {
            log.notice("Power removed with the lid closed, requesting sleep")
            let result = IOPMSleepSystem(port)
            if result != kIOReturnSuccess { log.error("Sleep request failed: \(result)") }
            return result == kIOReturnSuccess
        }
    }
}
