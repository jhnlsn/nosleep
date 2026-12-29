# Working on NoSleep

- Keep power and display policy in NoSleepCore. Cover policy changes with XCTest.
- Preserve the separation between the root daemon and the user session agent.
  Build as the user. Never run the installer or change launchd jobs in CI.
- Use the checks in [CONTRIBUTING.md](CONTRIBUTING.md). Linux cannot validate
  AppKit, IOKit or the virtual display bridge. Report hardware checks separately.
- Keep PR jobs read-only. The auto-merge job must never check out or execute
  PR code. Coordinate check name changes with the main branch ruleset.
