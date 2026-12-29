<img src="assets/icon.svg" width="64" height="64" alt="">

# NoSleep

Keep a plugged-in MacBook awake and its **existing desktop unlocked and
available to Computer Use**, even with the lid closed and no external monitor.
On battery, return sleep control to macOS. There are no timers to start or
profiles to choose.

| Event | Behavior |
| --- | --- |
| Sign in or connect power with the lid open | Hold assertions against idle system and display sleep. Prepare a temporary mirror of the built-in display. |
| Close the lid on power | macOS can take the built-in screen offline and continue rendering on the virtual display. |
| Reopen the lid | The built-in screen becomes primary again. Keep the mirror ready for the next close. |
| Unplug while open | Release NoSleep's assertions and virtual display. |
| Unplug while closed | Release the assertions. If still running two seconds later, check the lid and power again and request sleep only if still closed on battery. |
| Wake, restart, or change power source | Read the current power source again. |
| Serious or critical thermal pressure | Release sleep prevention and the virtual display. |

An unlocked Mac is accessible to anyone who opens the lid. **Lock it manually
before leaving it unattended in an untrusted location.** NoSleep never signs
you in, unlocks a locked Mac, changes the password delay, or simulates input.
It does not change brightness or write global power settings.

## Install and inspect

From the project directory, with the lid open and the desktop unlocked, run
the following as the signed-in user. The installer builds with Swift, requests
administrator access for the system files, and starts both jobs. Use macOS 13
or newer and a recent Swift toolchain. Stop Amphetamine and its PowerProtect
helper first to avoid competing power policies.

```sh
scripts/install.sh
scripts/status.sh
```

Run `scripts/status.sh --logs` for the last ten minutes of NoSleep events.
With the lid open and no external display, look for an internal main display
and a second display whose `mirrorOf` matches the internal display ID. With
the lid closed, expect one active display and `locked=false`.

Run `scripts/install.sh` again to upgrade. Use `scripts/uninstall.sh` with the
lid open to stop both jobs and remove their installed files. The scripts
leave Amphetamine's login and helper settings alone.

## How it works

- The system LaunchDaemon (`local.nosleep.daemon`) listens to IOKit power
  and wake notifications. It can start before login after startup
  authentication. It holds system sleep assertions only on AC.
- The LaunchAgent (`local.nosleep.agent`) runs in the installing user's
  graphical session. It holds the display assertion and maintains the mirror
  when no external display is attached. The mirror setup uses a small
  Objective-C bridge to the private `CGVirtualDisplay` API. The agent itself
  is written in Swift.
- launchd restarts the jobs after crashes. macOS releases process-owned
  assertions when their owning process exits. NoSleep never sets
  `pmset disablesleep`.

The mirror must be ready **before closing the lid**. If the agent starts or
restarts with the lid already closed, reopen it to prepare a new mirror.
The private API can change with macOS updates. If it is unavailable, the
agent keeps the display assertion and skips the mirror. In that case, test
closed-lid access locally before relying on it. For troubleshooting, reinstall
with `scripts/install.sh --no-mirror` to disable virtual displays.

## Verification

See the [hardware results and migration rollback](docs/verification.md).

Run `scripts/test.sh` for policy tests with Xcode and XCTest. Run
`scripts/interaction-check.sh` for a separate test window with a timestamped
button. This window is never installed.

1. Start on AC with no external display, the lid open, and Amphetamine and
   PowerProtect stopped. Check the window through Computer Use.
2. Close the lid, verify the built-in display goes offline and the desktop
   stays unlocked, then click and capture the test window through Computer Use.
   Repeat after more than five idle minutes. Test longer than the configured
   screen saver interval separately.
3. Reopen the lid and verify the original desktop and resolution return.
4. Unplug while open, then reconnect. Check that the assertions and mirror
   disappear and return. Finally unplug while closed and verify system sleep.

See the [original feature inventory](docs/amphetamine.md) and
[prior art on virtual displays](https://github.com/sqlpxc/airhand/blob/main/docs/architecture.md#virtual-display-privacy-mode-keeping-the-screen-on).
