# Contributing to NoSleep

Use macOS 13 or newer with Xcode and XCTest. From the repository root, run

```sh
swift build -c release
scripts/test.sh
scripts/package.sh v0.0.0
swiftc -typecheck Tools/InteractionCheck.swift
plutil -lint launchd/*.plist
swiftlint lint --strict --no-cache Sources Tests Tools Package.swift
for script in scripts/*.sh; do bash -n "$script" || exit 1; done
shellcheck -S warning -s bash -x -P scripts scripts/*.sh
actionlint
```

Use SwiftLint 0.65.1 and actionlint 1.7.12 to match CI. Commit
`Package.resolved` if adding Swift packages. CI checks the resolved versions
and GitHub Actions with OSV and reviews dependency changes on pull requests.

For changes to power, mirroring or installation, follow the
[hardware verification steps](README.md#verification) on a MacBook.
Describe the hardware tested and any skipped checks. CI never installs NoSleep.
The package check writes to `.build/dist/` and stages the extracted release
in a temporary directory without sudo or launchd.

Open a pull request against `main` with a conventional title such as
`fix(agent): release the mirror on battery`. Keep work in draft to hold it.
Ready same-repository PRs authored by `jhnlsn` are queued for squash
auto-merge after checks pass. All other authors, including Dependabot,
require a manual squash merge under the same checks.
