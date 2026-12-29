import CoreGraphics
import Foundation
import NoSleepCore
import VirtualDisplay

struct Displays {
    let online: [CGDirectDisplayID]

    init?() {
        var count: UInt32 = 0
        var ids = [CGDirectDisplayID](repeating: 0, count: 32)
        guard CGGetOnlineDisplayList(UInt32(ids.count), &ids, &count) == .success else { return nil }
        online = Array(ids.prefix(Int(count)))
    }

    var builtIn: CGDirectDisplayID? { online.first { CGDisplayIsBuiltin($0) != 0 } }

    var summary: String {
        online.map { id in
            let mode = CGDisplayCopyDisplayMode(id)
            let kind = CGDisplayIsBuiltin(id) != 0 ? "internal" : "other"
            return "\(kind)=\(id) \(mode?.width ?? 0)x\(mode?.height ?? 0) main=\(CGDisplayIsMain(id)) " +
                "active=\(CGDisplayIsActive(id)) asleep=\(CGDisplayIsAsleep(id)) mirrorOf=\(CGDisplayMirrorsDisplay(id))"
        }.joined(separator: ", ")
    }
}

final class Mirror {
    private var display: StandbyDisplay?
    private var failed = false
    private var settling = false
    private var changes = 0

    func releaseDisplay() {
        if display != nil { report("Releasing virtual display") }
        display = nil
        changes = 0
        failed = false
        settling = false
    }

    // Do not loop on display notifications caused by our own reconfiguration.
    func update(_ screens: Displays, closed: Bool?, enabled: Bool) {
        let source = screens.builtIn
        let external = screens.online.contains { $0 != source && $0 != display?.displayID }
        let awake = source.map { CGDisplayIsActive($0) != 0 && CGDisplayIsAsleep($0) == 0 } ?? false
        let action = DisplayPolicy.action(power: Sensors.powerSource(),
            tooHot: tooHot(), sessionActive: sessionActive(), mirrorEnabled: enabled,
            closed: closed, hasExternal: external, builtInAwake: awake, locked: locked())
        switch action {
        case .release: releaseDisplay(); return
        case .hold: return
        case .prepare: break
        }
        guard let source, !failed, !settling else { return }
        if display == nil {
            guard let panel = StandbyDisplay(source: source) else {
                failed = true
                report("Virtual display unavailable. Keeping the built-in display awake.")
                return
            }
            display = panel
            report("Created virtual display \(panel.displayID)")
        }
        guard let panel = display else { return }
        let dest = panel.displayID
        guard CGDisplayMirrorsDisplay(dest) != source else { changes = 0; return }
        // Limit how many times we attempt to repair an unmirrored pair.
        if changes >= 3 {
            report("Could not establish mirror. Returning to built-in display.")
            display = nil
            failed = true
            return
        }
        changes += 1
        settling = true
        if CGDisplayIsOnline(dest) != 0 && Sensors.lidClosed() == false && Sensors.powerSource() == .ac {
            let result = mirror(dest, of: source)
            report("Mirror \(dest) from \(source), result \(result.rawValue)")
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self, weak panel] in
            guard let self, let panel, self.display === panel else { return }
            self.settling = false
            if let fresh = Displays() {
                self.update(fresh, closed: Sensors.lidClosed(), enabled: enabled)
            }
        }
    }

    private func mirror(_ dest: CGDirectDisplayID, of source: CGDirectDisplayID) -> CGError {
        var config: CGDisplayConfigRef?
        let begin = CGBeginDisplayConfiguration(&config)
        guard begin == .success, let config else { return begin }
        let result = CGConfigureDisplayMirrorOfDisplay(config, dest, source)
        guard result == .success else {
            CGCancelDisplayConfiguration(config)
            return result
        }
        return CGCompleteDisplayConfiguration(config, .forSession)
    }
}
