# Shared by the install, uninstall and status scripts. Use macOS system tools.
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
support="/Library/Application Support/NoSleep"
daemon_label=local.nosleep.daemon
agent_label=local.nosleep.agent
daemon_job=system/$daemon_label
agent_domain=gui/$UID
agent_job=$agent_domain/$agent_label
daemon_plist="/Library/LaunchDaemons/$daemon_label.plist"
agent_plist="$HOME/Library/LaunchAgents/$agent_label.plist"

die() {
    printf 'NoSleep: %s\n' "$*" >&2
    exit 1
}

console_user() {
    [[ $EUID != 0 && $UID == "$(stat -f %u /dev/console)" ]]
}

check_installer() {
    console_user ||
        die "Run as the signed-in desktop user. The script calls sudo when needed."
    launchctl print "$agent_domain" >/dev/null || die "No active GUI session."
    local file
    for file in "$daemon_plist" "$agent_plist" "$support/owner.uid" "$support/NoSleepDaemon" "$support/NoSleepAgent"; do
        [[ ! -L "$file" && ( ! -e "$file" || -f "$file" ) ]] ||
            die "Expected a regular file at $file"
    done
    [[ ! -L "$support" ]] || die "Refusing to change a symbolic link at $support"
    if [[ -e "$support" ]]; then
        [[ -d "$support" && $(stat -f %u "$support") == 0 ]] ||
            die "Expected a root-owned directory at $support"
    fi
    if [[ -e "$support/owner.uid" ]]; then
        [[ $(cat "$support/owner.uid") == "$UID" ]] ||
            die "Run as the user who installed NoSleep."
    elif [[ -e "$daemon_plist" || -e "$agent_plist" || -e "$support/NoSleepDaemon" ||
            -e "$support/NoSleepAgent" ]] || job_loaded "$daemon_job" || job_loaded "$agent_job"; then
        die "An existing job or file conflicts with NoSleep. No installer ownership record found."
    fi
}

# Shared with the archive check. Only write to the caller's temporary directory.
stage_payload() {
    local dest=$1 build=$2 mirror=$3 name binary
    local binaries=bin
    if [[ -f Package.swift ]]; then
        binaries=.build/release
        if $build; then swift build -c release; fi
    else
        [[ -d bin && ! -L bin ]] || die "Missing or invalid release bin directory."
    fi

    mkdir "$dest"
    for name in NoSleepDaemon NoSleepAgent; do
        binary="$binaries/$name"
        [[ -f "$binary" && ! -L "$binary" && -x "$binary" ]] || die "Missing or invalid $binary."
        cp "$binary" "$dest/"
        if [[ $binaries == bin || $(uname -m) == arm64 ]]; then
            codesign --verify --all-architectures "$dest/$name"
        fi
    done
    printf '%s\n' "$UID" > "$dest/owner.uid"
    for name in "$daemon_label" "$agent_label"; do
        [[ -f launchd/$name.plist && ! -L launchd/$name.plist ]] || die "Invalid $name.plist."
        cp "launchd/$name.plist" "$dest/"
    done
    if ! $mirror; then
        plutil -insert ProgramArguments.1 -string --no-mirror "$dest/$agent_label.plist"
    fi
    plutil -lint "$dest/"*.plist
}

job_loaded() {
    launchctl print "$1" >/dev/null 2>&1
}

stop_job() {
    local job=$1 pid
    shift
    job_loaded "$job" || return 0
    # Newer launchctl can wait directly. On older macOS the job may disappear
    # from launchctl before the process finishes its SIGTERM cleanup.
    if launchctl help bootout 2>&1 | grep -a -- '--wait' >/dev/null; then
        "$@" launchctl bootout --wait "$job"
    else
        pid=$(launchctl print "$job" | awk '/^\tpid = / { print $3 }')
        "$@" launchctl bootout "$job" || return 1
        local attempt
        for ((attempt=0; attempt<120; attempt++)); do
            [[ -n "$pid" ]] && ps -p "$pid" >/dev/null || return 0
            sleep 0.1
        done
        die "$job is still shutting down."
    fi
}

stop_jobs() {
    stop_job "$agent_job" || return 1
    stop_job "$daemon_job" sudo || return 1
}

remove_files() {
    rm -f "$agent_plist"
    sudo rm -f "$daemon_plist" "$support/NoSleepDaemon" "$support/NoSleepAgent" "$support/owner.uid"
    # Leave unrelated files alone.
    if [[ -d "$support" ]]; then
        sudo rmdir "$support" || printf 'Leaving non-empty %s\n' "$support" >&2
    fi
}
