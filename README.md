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

Use macOS 13 or newer. Open the lid, unlock the desktop, and stop Amphetamine
and its PowerProtect helper to avoid competing power policies. Run the installer
as the signed-in desktop user. It requests administrator access for the system
files and starts both jobs.

### Install a prebuilt release

The [release archive](https://github.com/jhnlsn/nosleep/releases/latest)
contains universal binaries for Apple silicon and Intel Macs. No Swift compiler
or Xcode is required. Download into a new directory and verify the checksum
before extracting. Stop if any step fails.

```sh
version=v0.0.1
base="https://github.com/jhnlsn/nosleep/releases/download/$version"
name="NoSleep-$version-macos-universal"
mkdir "$name-download" && cd "$name-download" &&
curl -fLO "$base/$name.tar.gz" &&
curl -fLO "$base/SHA256SUMS" &&
shasum -a 256 -c SHA256SUMS
```

The checksum checks for corruption. For additional assurance, use a recent
[GitHub CLI](https://cli.github.com/) to verify the archive's build provenance
against the release workflow and tag before installing.

```sh
gh attestation verify "$name.tar.gz" --repo jhnlsn/nosleep \
  --signer-workflow jhnlsn/nosleep/.github/workflows/release.yml \
  --source-ref "refs/tags/$version"
```

After verification, run these commands in the same terminal.

```sh
tar -xzf "$name.tar.gz" &&
cd "$name" &&
scripts/install.sh
```

The binaries are **ad-hoc signed**. They have no Apple Developer ID signature
or notarization. Browser downloads can carry a quarantine attribute, so
Gatekeeper may block the extracted programs. If you trust this release,
download a fresh copy with the `curl` commands above, which normally avoid
browser quarantine, and verify it before installing. See
[Apple's Gatekeeper guidance](https://support.apple.com/en-us/102445).

### Build from source

From a git checkout with a recent Swift toolchain, run `scripts/install.sh`.
The installer builds with `swift build -c release` when it finds `Package.swift`.
Use `--skip-build` to reuse an existing release build.

### Inspect, upgrade, or uninstall

Keep the extracted directory or checkout for the management scripts.
Run `scripts/status.sh` to check both jobs and the installed agent version.
Run `scripts/status.sh --logs` for the last ten minutes of NoSleep events.
With the lid open and no external display, look for an internal main display
and a second display whose `mirrorOf` matches the internal display ID. With
the lid closed, expect one active display and `locked=false`.

Run `scripts/install.sh` from the new release directory to upgrade.
Use `scripts/uninstall.sh` with the lid open to stop both jobs and remove their
installed files. The scripts leave Amphetamine's login and helper settings alone.

## Publish a release

After the PR has merged and checks have passed, tag the intended commit on
`main` with a new stable `vX.Y.Z` version. For example, to release v0.0.2
from the current tip of `main`, use your own GitHub credentials.

```sh
git fetch origin main --tags
git tag -a v0.0.2 origin/main -m "NoSleep v0.0.2"
git push origin refs/tags/v0.0.2
```

The [Release workflow](https://github.com/jhnlsn/nosleep/actions/workflows/release.yml)
checks the version and ancestry, tests and packages both architectures, attests
the archive, and publishes it with `SHA256SUMS` and generated release notes.
Check the run and release assets before announcing the version.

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

From a source checkout, run `scripts/test.sh` for policy tests with Xcode
and XCTest. Run `scripts/interaction-check.sh` for a separate test window
with a timestamped button. This window is never installed.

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
