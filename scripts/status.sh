#!/bin/bash
set -euo pipefail
source "$(dirname "$0")/common.sh"

[[ $# == 0 || ( $# == 1 && $1 == --logs ) ]] || die "Usage: scripts/status.sh [--logs]"
for job in "$daemon_job" "$agent_job"; do
    printf '%s\n' "$job"
    if details=$(launchctl print "$job" 2>/dev/null); then
        awk '/^\t(state|pid|runs|last exit code) = / || /^\t\t--/ { print }' <<< "$details"
    else
        printf '  Not loaded\n'
    fi
done
pmset -g batt
pmset -g assertions | awk '/NoSleep|Amphetamine/'
if console_user && [[ -f "$support/owner.uid" && $(cat "$support/owner.uid") == "$UID" &&
                       ! -L "$support" && ! -L "$support/NoSleepAgent" && -x "$support/NoSleepAgent" &&
                       $(stat -f %u "$support/NoSleepAgent") == 0 ]]; then
    "$support/NoSleepAgent" --status
fi
if [[ ${1:-} == --logs ]]; then
    /usr/bin/log show --last 10m --info --style compact --predicate 'subsystem == "local.nosleep"'
fi
