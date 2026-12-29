#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/common.sh

build=true
mirror=true
for arg in "$@"; do
    case "$arg" in
        --skip-build) build=false ;;
        --no-mirror) mirror=false ;;
        *) die "Usage: scripts/install.sh [--skip-build] [--no-mirror]" ;;
    esac
done

check_installer
if $build; then
    swift build -c release
fi

# Stage artifacts as the user. Never run a compiler or package script as root.
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
new="$stage/new"
old="$stage/old"
mkdir "$new"
for name in NoSleepDaemon NoSleepAgent; do
    binary=".build/release/$name"
    [[ -f "$binary" && -x "$binary" ]] || die "Missing $binary. Build the release first."
    cp "$binary" "$new/"
    if [[ $(uname -m) == arm64 ]]; then
        codesign --verify "$new/$name"
    fi
done
printf '%s\n' "$UID" > "$new/owner.uid"
cp "launchd/$daemon_label.plist" "launchd/$agent_label.plist" "$new/"
if ! $mirror; then
    plutil -insert ProgramArguments.1 -string --no-mirror "$new/$agent_label.plist"
fi
plutil -lint "$new/"*.plist

# Save the old files separately from the set of loaded jobs. An upgrade may
# start with one job stopped, or fail after unloading only the first job.
daemon_loaded=false
agent_loaded=false
if job_loaded "$daemon_job"; then
    [[ -f "$daemon_plist" && -x "$support/NoSleepDaemon" ]] || die "Cannot restore the running daemon."
    daemon_loaded=true
fi
if job_loaded "$agent_job"; then
    [[ -f "$agent_plist" && -x "$support/NoSleepAgent" ]] || die "Cannot restore the running agent."
    agent_loaded=true
fi
if [[ -f "$support/owner.uid" ]]; then
    mkdir "$old"
    for file in "$daemon_plist" "$agent_plist" "$support/NoSleepDaemon" "$support/NoSleepAgent" "$support/owner.uid"; do
        if [[ -f "$file" ]]; then cp "$file" "$old/"; fi
    done
fi

install_files() {
    local files=$1 name
    sudo install -d -o root -g wheel -m 755 "$support"
    sudo install -o root -g wheel -m 644 "$files/owner.uid" "$support/"
    for name in NoSleepDaemon NoSleepAgent; do
        if [[ -f "$files/$name" ]]; then
            sudo install -o root -g wheel -m 755 "$files/$name" "$support/"
        fi
    done
    if [[ -f "$files/$daemon_label.plist" ]]; then
        sudo install -o root -g wheel -m 644 "$files/$daemon_label.plist" "$daemon_plist"
    fi
    if [[ -f "$files/$agent_label.plist" ]]; then
        mkdir -p "$HOME/Library/LaunchAgents"
        install -m 644 "$files/$agent_label.plist" "$agent_plist"
    fi
}

start_jobs() {
    sudo launchctl bootstrap system "$daemon_plist"
    launchctl bootstrap "$agent_domain" "$agent_plist"
    sleep 1
    for job in "$daemon_job" "$agent_job"; do
        launchctl print "$job" | grep -E '^[[:space:]]*pid = [0-9]+$' >/dev/null ||
            die "$job failed to start. Check scripts/status.sh --logs."
    done
}

rollback() {
    printf 'Installation failed. Rolling back NoSleep.\n' >&2
    if $replacing; then
        stop_jobs
        remove_files
        if [[ -d "$old" ]]; then install_files "$old"; fi
    fi
    if $daemon_loaded && ! job_loaded "$daemon_job"; then
        sudo launchctl bootstrap system "$daemon_plist"
    fi
    if $agent_loaded && ! job_loaded "$agent_job"; then
        launchctl bootstrap "$agent_domain" "$agent_plist"
    fi
    rm -rf "$stage"
}

sudo -v
replacing=false
trap rollback EXIT
stop_jobs
replacing=true
install_files "$new"
start_jobs
trap 'rm -rf "$stage"' EXIT
printf 'NoSleep installed.\n'
scripts/status.sh
