#!/usr/bin/env bash
set -u
temp=""
if command -v sensors >/dev/null 2>&1; then
    temp=$(sensors 2>/dev/null | awk '
        /Package id 0:/ || /Tctl:/ || /^CPU:/ {
            for (i=1; i<=NF; i++) if ($i ~ /^\+[0-9]+([.][0-9]+)?/) {
                gsub(/[+]/, "", $i); gsub(/[^0-9.].*/, "", $i); print int($i); exit
            }
        }')
fi
if [[ -z "$temp" ]]; then
    for zone in /sys/class/thermal/thermal_zone*/temp; do
        [[ -r "$zone" ]] || continue
        value=$(cat "$zone" 2>/dev/null || true)
        if [[ "$value" =~ ^[0-9]+$ ]]; then
            temp=$(( value / 1000 ))
            break
        fi
    done
fi
if [[ -n "$temp" ]]; then
    printf 'TMP %sC\n' "$temp"
else
    printf 'TMP n/a\n'
fi
