import Foundation
import IOKit
import IOKit.ps

public enum PowerSource: Equatable {
    case ac, battery, unknown
}

public enum Sensors {
    public static func powerSource() -> PowerSource {
        guard let snapshot = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let source = IOPSGetProvidingPowerSourceType(snapshot)?.takeUnretainedValue()
        else { return .unknown }

        switch source as String {
        case kIOPMACPowerKey: return .ac
        case kIOPMBatteryPowerKey: return .battery
        default: return .unknown
        }
    }

    public static func lidClosed() -> Bool? {
        let domain = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
        guard domain != IO_OBJECT_NULL else { return nil }
        defer { IOObjectRelease(domain) }
        return IORegistryEntryCreateCFProperty(
            domain, "AppleClamshellState" as CFString, kCFAllocatorDefault, 0
        )?.takeRetainedValue() as? Bool
    }
}
