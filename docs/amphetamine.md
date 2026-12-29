# Amphetamine baseline

This inventory covers the Amphetamine 6 settings and running session checked on
December 28, 2026.

| Feature | Current behavior |
| --- | --- |
| Launch at login | Amphetamine starts at login. Launching or waking alone does not start an unconditional session. |
| Plugged in | The only configured trigger starts a session on adapter power and applies its settings automatically. There is no timer. |
| System sleep prevention | The Mac stays awake while idle so running apps and background jobs continue. |
| Closed-Display Mode | Closing the lid on power keeps the Mac awake, even without an external monitor. |
| PowerProtect | A system helper handles connecting power when the lid is already closed. |
| Keep Display Awake | Display sleep is blocked. “Always Turn Off Built-In Display” is off so closing the lid keeps the desktop rendering. |
| Screen saver and locking | The screen saver is suppressed. Amphetamine's inactivity and lid-close locks are both off. The macOS password setting remains unchanged. |
| Session end | Unplugging ends the trigger session. Neither unplugging nor ending the session manually tells Amphetamine to force sleep, turn off the display, or lock the Mac. |
| Heat protection | Amphetamine can end a session if the Mac gets too hot. |
| Closed-lid safeguards | Closed-Display Mode ends the session if the Mac sleeps with the lid closed or if the battery falls below 20% while running on battery. |

The current workflow uses neither simulated mouse movement nor Drive Alive.
Manual sessions default to an indefinite duration, but the active session is
controlled by the power adapter.

## Previous lid tests

On this M4 MacBook with macOS 27.0.1 and no external monitor, the logs show
two different outcomes with Amphetamine running.

| What happened on lid close | Result |
| --- | --- |
| The only display turned off on December 26 | On both occasions, macOS reported a screen lock about 1.3 seconds after lid close. The Mac itself stayed awake. |
| The display stayed awake on December 28 | The desktop remained unlocked for nearly four hours. Computer Use had also captured it successfully with the lid closed. |

The [five-minute password delay](https://support.apple.com/guide/mac-help/mchlp2270/mac)
controls when macOS requires authentication. A lock event can occur sooner.
