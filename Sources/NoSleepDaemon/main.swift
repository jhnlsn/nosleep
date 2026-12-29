import Foundation
import OSLog

let log = Logger(subsystem: "local.nosleep", category: "daemon")
guard CommandLine.arguments.count == 1 else {
    fputs("Usage: NoSleepDaemon\n", stderr)
    exit(EX_USAGE)
}

let daemon = PowerDaemon()
exit(daemon.run())
