#!/bin/bash
# Build and verify a release without installing anything or touching launchd.
set -euo pipefail
cd "$(dirname "$0")/.."
version=${1:-}
if [[ ! $version =~ ^v(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$ ]]; then
    echo "Usage: scripts/package.sh vX.Y.Z" >&2
    exit 1
fi

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
name="NoSleep-$version-macos-universal"
root="$work/$name"
mkdir -p "$root/bin" "$root/scripts" "$root/launchd"
cp README.md "$root/"
cp scripts/{common,install,status,uninstall}.sh "$root/scripts/"
cp launchd/local.nosleep.{agent,daemon}.plist "$root/launchd/"

# Embed the version in the Mach-O files, so status reports the installed version.
plutil -create xml1 "$work/Info.plist"
plutil -insert CFBundleShortVersionString -string "${version#v}" "$work/Info.plist"
for arch in arm64 x86_64; do
    flags=(-c release --arch "$arch" --scratch-path "$work/build-$arch")
    swift build "${flags[@]}" -Xlinker -sectcreate -Xlinker __TEXT \
        -Xlinker __info_plist -Xlinker "$work/Info.plist"
    ln -s "$(swift build "${flags[@]}" --show-bin-path)" "$work/$arch"
done
for binary in NoSleepDaemon NoSleepAgent; do
    lipo -create "$work/arm64/$binary" "$work/x86_64/$binary" -output "$root/bin/$binary"
    codesign --force --sign - "$root/bin/$binary"
done

mkdir -p .build/dist
cd .build/dist
COPYFILE_DISABLE=1 tar -czf "$name.tar.gz" -C "$work" "$name"
shasum -a 256 "$name.tar.gz" > SHA256SUMS
shasum -a 256 -c SHA256SUMS

# Exercise the same unprivileged staging path as install.sh on a fresh extraction.
mkdir "$work/extracted"
tar -xzf "$name.tar.gz" -C "$work/extracted"
cd "$work/extracted/$name"
for script in scripts/{install,status,uninstall}.sh; do
    [[ -x $script ]]
    bash -n "$script"
done
source scripts/common.sh
stage_payload "$work/staged" true true
for binary in NoSleepDaemon NoSleepAgent; do
    lipo "$work/staged/$binary" -verify_arch arm64 x86_64
done
installed=$("$work/staged/NoSleepAgent" --version)
[[ $installed == "NoSleep ${version#v}" ]] || die "Expected $version, got $installed"
echo "Verified $installed for arm64 and x86_64."
