#!/bin/bash
set -euo pipefail
source "$(dirname "$0")/common.sh"

[[ $# == 0 ]] || die "Usage: scripts/uninstall.sh"
check_installer
sudo -v
stop_jobs
remove_files
printf 'Removed NoSleep for user %s.\n' "$UID"
