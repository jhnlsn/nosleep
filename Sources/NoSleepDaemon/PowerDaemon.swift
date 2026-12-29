import Foundation
import IOKit
import IOKit.ps
import IOKit.pwr_mgt
import NoSleepCore

// Swift cannot import the iokit_common_msg() macros from IOKit/IOMessage.h.
private enum PowerMessage: UInt32 {
    case canSystemSleep = 0xe000_0270
    case willSleep = 0xe000_0280
    case hasPoweredOn = 0xe000_0300
}

/// All callbacks and state transitions run on the main run loop.
final class PowerDaemon {
    private let system = SystemSleep()
    private var policy = PowerPolicy()
    private var sleeping = false
    private var confirmation: DispatchWorkItem?
    private var retry: DispatchWorkItem?
    private var retryDelay = 1
    private var lastAction: PowerPolicy.Action?

    private var connection: io_connect_t = IO_OBJECT_NULL
    private var notifier: io_object_t = IO_OBJECT_NULL
    private var port: IONotificationPortRef?
    private var powerSource: CFRunLoopSource?
    private var thermalObserver: NSObjectProtocol?
    private var signals: [DispatchSourceSignal] = []

    func run() -> Int32 {
        defer { unregister() }
        guard register() else {
            log.error("Cannot register for power notifications")
            _ = system.apply(awake: false)
            return EXIT_FAILURE
        }
        reconcile()
        CFRunLoopRun()
        cancelTimers()
        log.notice("Stopping, releasing sleep prevention")
        return system.apply(awake: false) ? EXIT_SUCCESS : EXIT_FAILURE
    }

    private func register() -> Bool {
        let context = Unmanaged.passUnretained(self).toOpaque()
        powerSource = IOPSNotificationCreateRunLoopSource({ context in
            guard let context else { return }
            Unmanaged<PowerDaemon>.fromOpaque(context).takeUnretainedValue().reconcile()
        }, context)?.takeRetainedValue()
        guard let powerSource else { return false }
        CFRunLoopAddSource(CFRunLoopGetMain(), powerSource, .commonModes)

        connection = IORegisterForSystemPower(context, &port, { context, _, message, argument in
            guard let context, let message = PowerMessage(rawValue: message) else { return }
            let daemon = Unmanaged<PowerDaemon>.fromOpaque(context).takeUnretainedValue()
            daemon.handle(message, argument: argument)
        }, &notifier)
        guard connection != IO_OBJECT_NULL, let port else { return false }
        IONotificationPortSetDispatchQueue(port, .main)

        thermalObserver = NotificationCenter.default.addObserver(
            forName: ProcessInfo.thermalStateDidChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in self?.reconcile() }

        for number in [SIGTERM, SIGINT] {
            signal(number, SIG_IGN)
            let signalSource = DispatchSource.makeSignalSource(signal: number, queue: .main)
            signalSource.setEventHandler { CFRunLoopStop(CFRunLoopGetMain()) }
            signalSource.resume()
            signals.append(signalSource)
        }
        return true
    }

    private func unregister() {
        if let powerSource { CFRunLoopSourceInvalidate(powerSource) }
        if notifier != IO_OBJECT_NULL { IODeregisterForSystemPower(&notifier) }
        if let port { IONotificationPortDestroy(port) }
        if connection != IO_OBJECT_NULL { IOServiceClose(connection) }
        if let thermalObserver { NotificationCenter.default.removeObserver(thermalObserver) }
        for source in signals { source.cancel() }
    }

    private func handle(_ message: PowerMessage, argument: UnsafeMutableRawPointer?) {
        switch message {
        case .canSystemSleep, .willSleep:
            // Always acknowledge immediately. Never veto a manual or safety sleep.
            IOAllowPowerChange(connection, Int(bitPattern: argument))
            if message == .willSleep {
                sleeping = true
                cancelTimers()
                policy = PowerPolicy()
                lastAction = nil
                _ = system.apply(awake: false)
            }
        case .hasPoweredOn:
            sleeping = false
            reconcile()
        }
    }

    private func reconcile(confirming: Bool = false) {
        guard !sleeping else { return }
        let source = Sensors.powerSource()
        let hot = ProcessInfo.processInfo.thermalState.rawValue >= ProcessInfo.ThermalState.serious.rawValue
        let action = policy.update(
            source: source, lidClosed: Sensors.lidClosed(), tooHot: hot, confirming: confirming
        )
        if action != lastAction {
            log.notice("Power \(String(describing: source), privacy: .public), hot \(hot), action \(String(describing: action), privacy: .public)")
            lastAction = action
        }
        let applied = system.apply(awake: action == .keepAwake)
        let next = action == .requestSleep
            ? policy.finishRequest(released: applied) { system.requestSleepIfUnplugged() }
            : action
        if next == .confirmUnplug {
            // Repeated battery notifications must not extend the delay.
            if confirmation == nil {
                let work = DispatchWorkItem { [weak self] in
                    self?.confirmation = nil
                    self?.reconcile(confirming: true)
                }
                confirmation = work
                DispatchQueue.main.asyncAfter(deadline: .now() + 2, execute: work)
            }
        } else {
            confirmation?.cancel()
            confirmation = nil
        }

        // A pending confirmation already has its own bounded timer. Otherwise
        // retry transient sensor and assertion failures with backoff.
        if next == .confirmUnplug || (applied && source != .unknown) {
            retry?.cancel()
            retry = nil
            retryDelay = 1
        } else if retry == nil {
            let work = DispatchWorkItem { [weak self] in
                self?.retry = nil
                self?.reconcile()
            }
            retry = work
            DispatchQueue.main.asyncAfter(deadline: .now() + .seconds(retryDelay), execute: work)
            retryDelay = min(60, retryDelay * 2)
        }
    }

    private func cancelTimers() {
        confirmation?.cancel()
        confirmation = nil
        retry?.cancel()
        retry = nil
        retryDelay = 1
    }
}
