#!/usr/bin/env bash
set -u
battery=""
for candidate in /sys/class/power_supply/BAT*; do
    [[ -d "$candidate" ]] || continue
    battery="$candidate"
    break
done
if [[ -z "$battery" ]]; then
    printf 'AC desktop\n'
    exit 0
fi
capacity=$(cat "$battery/capacity" 2>/dev/null || printf '?')
status=$(cat "$battery/status" 2>/dev/null || printf 'Unknown')
case "$status" in
    Charging) tag="CHG" ;;
    Full) tag="BAT" ;;
    Discharging) tag="BAT" ;;
    *) tag="BAT" ;;
esac
printf '%s %s%%\n' "$tag" "$capacity"
