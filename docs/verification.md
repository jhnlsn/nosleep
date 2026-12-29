# MacBook verification

Tested December 29, 2026 on an M4 MacBook Pro with macOS 27.0.1, the built-in
screen at 1800 × 1169 points, and no external monitor. Amphetamine and
PowerProtect were stopped. The system-wide `SleepDisabled` flag was zero.
Other apps, including T3 Code, held idle assertions during testing.

| Check | Observation |
| --- | --- |
| Open lid | Computer Use captured the test window, clicked the button, and read back a new timestamp. |
| Closed lid on AC | The built-in display went offline. The virtual display became the only active display at 3600 × 2338 pixels. Computer Use clicked the button and captured its updated label. No lock appeared during the 150-second trial. |
| Reopen | The original display became primary again at its previous resolution. The virtual display went back to mirroring. |
| Service recovery | Terminated the installed jobs with SIGTERM. launchd restarted both, and the assertions and mirror returned. |
| Unplug with lid open | All three NoSleep assertions and the virtual display disappeared. They returned on reconnect. |
| Closed lid after installation | Computer Use captured the updated third click while the virtual display was the sole screen. The desktop stayed unlocked on AC. |
| Unplug with lid closed | The display turned off, macOS registered a screen lock, and the power log recorded clamshell sleep about four seconds later. A brief maintenance wake followed. |
| Open on battery | The built-in display returned without NoSleep assertions. macOS did not require a password during its existing five-minute grace period. |

The policy tests cover power and display decisions, including transient sensor
errors, charger reconnection, and sleep retries. The physical unplug test reached
macOS clamshell sleep without needing a separate forced sleep request.

The longest continuous closed-lid trial was 2½ minutes. Longer idle periods,
a cold boot before login, connecting power for the first time with the lid
already closed, and actual thermal pressure were not exercised. macOS reported the panel offline. We did not measure its electrical power draw.

## Reversing this Mac's migration

With the lid open, use `scripts/uninstall.sh` from the project directory.
To resume using Amphetamine on this Mac, re-enable the previously installed
PowerProtect helper and open Amphetamine. Turn **Launch at login** back on
in Amphetamine's General settings if desired.

```sh
sudo launchctl enable system/com.if.Amphetamine.PowerProtect
sudo launchctl bootstrap system /Library/LaunchDaemons/com.if.Amphetamine.PowerProtect.plist
```
