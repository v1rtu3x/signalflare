#!/usr/bin/env bash
set -u
runtime=${XDG_RUNTIME_DIR:-/tmp}
cache="$runtime/signalflare-updates-${UID}"
max_age=1800
now=$(date +%s)
if [[ -r "$cache" ]]; then
    mtime=$(stat -c %Y "$cache" 2>/dev/null || printf 0)
    if (( now - mtime < max_age )); then
        cat "$cache"
        exit 0
    fi
fi
count=$(apt list --upgradable 2>/dev/null | awk 'NR>1 {n++} END {print n+0}')
printf 'UPD %s\n' "$count" | tee "$cache"
