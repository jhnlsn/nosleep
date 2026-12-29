// A disposable local test window for checking closed-lid capture and input.
// Build separately with swiftc. This is never installed with NoSleep.
import AppKit

final class InteractionCheck: NSObject, NSWindowDelegate {
    private let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 400, height: 174),
                                  styleMask: [.titled, .closable], backing: .buffered, defer: false)
    private let status = NSTextField(labelWithString: "Ready for a desktop interaction")
    private var count = 0

    func show() {
        window.title = "NoSleep desktop check"
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.center()
        status.alignment = .center
        status.font = .systemFont(ofSize: 17, weight: .medium)
        status.frame = NSRect(x: 12, y: 102, width: 376, height: 26)
        let button = NSButton(title: "Check interaction", target: self, action: #selector(check))
        button.bezelStyle = .rounded
        button.frame = NSRect(x: 100, y: 45, width: 200, height: 36)
        window.contentView?.addSubview(status)
        window.contentView?.addSubview(button)
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func windowWillClose(_ notification: Notification) { NSApp.terminate(nil) }

    @objc private func check() {
        count += 1
        let stamp = Date().formatted(date: .omitted, time: .standard)
        status.stringValue = "Click \(count) received at \(stamp)"
        print(status.stringValue)
        fflush(stdout)
    }
}

let app = NSApplication.shared
app.setActivationPolicy(.regular)
let check = InteractionCheck()
check.show()
app.run()
