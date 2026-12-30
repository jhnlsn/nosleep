import AppKit
import IOKit.ps
import IOKit.pwr_mgt
import NoSleepCore
import OSLog
import VirtualDisplay

private let logger = Logger(subsystem: "local.nosleep", category: "agent")
func report(_ line: String) {
    logger.notice("\(line, privacy: .public)")
    if isatty(STDERR_FILENO) != 0 { fputs("\(Date()) \(line)\n", stderr) }
}

func sessionActive() -> Bool {
    guard let session = CGSessionCopyCurrentDictionary() as? [String: Any] else { return false }
    return session["kCGSSessionOnConsoleKey"] as? Bool == true
}
func locked() -> Bool {
    (CGSessionCopyCurrentDictionary() as? [String: Any])?["CGSSessionScreenIsLocked"] as? Bool ?? false
}
func tooHot() -> Bool {
    let state = ProcessInfo.processInfo.thermalState
    return state == .serious || state == .critical
}

func summary() -> String {
    let lid = Sensors.lidClosed().map { $0 ? "closed" : "open" } ?? "unknown"
    return "power=\(Sensors.powerSource()) lid=\(lid) console=\(sessionActive()) locked=\(locked()) hot=\(tooHot()) " +
        (Displays()?.summary ?? "display query failed")
}

final class Agent: NSObject {
    private var assertion: IOPMAssertionID = 0
    private let mirror = Mirror()
    private let enabled = !CommandLine.arguments.contains("--no-mirror")
    private var pending: DispatchWorkItem?
    private var retry: DispatchWorkItem?
    private var retryDelay = 1
    private var signals: [DispatchSourceSignal] = []
    private var interest: io_object_t = 0
    private var port: IONotificationPortRef?
    private var lastStatus = ""

    func run() {
        let ctx = Unmanaged.passUnretained(self).toOpaque()
        guard let source = IOPSNotificationCreateRunLoopSource({ ctx in
            guard let ctx else { return }
            Unmanaged<Agent>.fromOpaque(ctx).takeUnretainedValue().refresh()
        }, ctx)?.takeRetainedValue() else {
            report("Power notifications unavailable")
            exit(1)
        }
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        observeLid(ctx)
        let workspace = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didWakeNotification, NSWorkspace.screensDidWakeNotification,
                     NSWorkspace.sessionDidBecomeActiveNotification, NSWorkspace.sessionDidResignActiveNotification] {
            workspace.addObserver(self, selector: #selector(changed), name: name, object: nil)
        }
        for name in [NSApplication.didChangeScreenParametersNotification, ProcessInfo.thermalStateDidChangeNotification] {
            NotificationCenter.default.addObserver(self, selector: #selector(changed), name: name, object: nil)
        }
        for name in ["com.apple.screenIsLocked", "com.apple.screenIsUnlocked"] {
            DistributedNotificationCenter.default().addObserver(self, selector: #selector(changed),
                name: .init(name), object: nil)
        }
        for sig in [SIGTERM, SIGINT, SIGHUP] {
            signal(sig, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: sig, queue: .main)
            source.setEventHandler { [self] in
                mirror.releaseDisplay()
                releaseAssertion()
                exit(0)
            }
            signals.append(source)
            source.resume()
        }
        refresh()
        NSApplication.shared.run()
    }

    private func observeLid(_ ctx: UnsafeMutableRawPointer) {
        let domain = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
        guard domain != 0 else { return }
        defer { IOObjectRelease(domain) }
        guard let notificationPort = IONotificationPortCreate(kIOMainPortDefault) else { return }
        port = notificationPort
        IONotificationPortSetDispatchQueue(notificationPort, .main)
        let result = IOServiceAddInterestNotification(notificationPort, domain, kIOGeneralInterest, { context, _, _, _ in
            guard let context else { return }
            Unmanaged<Agent>.fromOpaque(context).takeUnretainedValue().schedule()
        }, ctx, &interest)
        if result != KERN_SUCCESS { report("No lid event source, using display events") }
    }

    @objc private func changed(_ note: Notification) {
        DispatchQueue.main.async { [self] in schedule() }
    }
    private func schedule() {
        pending?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.refresh() }
        pending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: work)
    }

    private func releaseAssertion() {
        if assertion != 0 {
            IOPMAssertionRelease(assertion)
            assertion = 0
            report("Released display assertion")
        }
    }

    func refresh() {
        let status = summary()
        if lastStatus != status { report(status); lastStatus = status }
        let power = Sensors.powerSource()
        if power == .unknown {
            // Let the daemon restore sleep policy, but avoid removing a closed
            // laptop's only display while the adapter reading is unsettled.
            releaseAssertion()
            scheduleRetry()
            return
        }
        guard power == .ac, sessionActive(), !tooHot() else {
            clearRetry()
            releaseAssertion()
            mirror.releaseDisplay()
            return
        }
        if assertion == 0 {
            let result = IOPMAssertionCreateWithName(kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString,
                IOPMAssertionLevel(kIOPMAssertionLevelOn), "NoSleep on AC" as CFString, &assertion)
            guard result == kIOReturnSuccess else {
                report("Display assertion failed: \(result)")
                exit(1)
            }
            report("Holding display assertion")
        }
        guard let screens = Displays() else { scheduleRetry(); return }
        let closed = Sensors.lidClosed()
        if closed == nil && screens.builtIn != nil { scheduleRetry() } else { clearRetry() }
        mirror.update(screens, closed: closed, enabled: enabled)
    }

    private func scheduleRetry() {
        guard retry == nil else { return }
        let item = DispatchWorkItem { [weak self] in
            self?.retry = nil
            self?.refresh()
        }
        retry = item
        DispatchQueue.main.asyncAfter(deadline: .now() + .seconds(retryDelay), execute: item)
        retryDelay = min(60, retryDelay * 2)
    }

    private func clearRetry() {
        retry?.cancel()
        retry = nil
        retryDelay = 1
    }
}

let arguments = CommandLine.arguments.dropFirst()
if arguments == ["--version"] || arguments == ["--status"] {
    let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
    print("NoSleep \(version ?? "source")")
    if arguments == ["--version"] { exit(0) }
    print(summary())
    print("Virtual display API available: \(StandbyDisplay.isAvailable())")
    exit(0)
}
guard CommandLine.arguments.count == 1 || CommandLine.arguments.dropFirst() == ["--no-mirror"] else {
    fputs("Usage: NoSleepAgent [--version | --status | --no-mirror]\n", stderr)
    exit(64)
}
NSApplication.shared.setActivationPolicy(.prohibited)
let agent = Agent()
agent.run()
