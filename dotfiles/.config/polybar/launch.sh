#!/usr/bin/env bash
set -Eeuo pipefail
config="${XDG_CONFIG_HOME:-$HOME/.config}/polybar/config.ini"
override="${XDG_CONFIG_HOME:-$HOME/.config}/signalflare/bar-profile"
state="${XDG_STATE_HOME:-$HOME/.local/state}/signalflare"
mkdir -p "$state"
choose_profile() {
    local width="$1" selected=""
    if [[ -r "$override" ]]; then
        selected="$(tr -d '[:space:]' < "$override")"
        case "$selected" in wide|compact|narrow) printf '%s\n' "$selected"; return 0 ;; esac
    fi
    if (( width >= 2200 )); then printf 'wide\n'; elif (( width >= 1500 )); then printf 'compact\n'; else printf 'narrow\n'; fi
}
monitor_width() {
    local monitor="$1" line geometry
    line="$(polybar --list-monitors 2>/dev/null | awk -v m="$monitor:" '$1==m {print; exit}')"
    geometry="$(awk '{print $2}' <<<"$line")"; geometry="${geometry%%+*}"; printf '%s\n' "${geometry%%x*}"
}
pkill -u "$USER" -x polybar >/dev/null 2>&1 || true
for _ in {1..20}; do pgrep -u "$USER" -x polybar >/dev/null 2>&1 || break; sleep 0.1; done
mapfile -t monitors < <(polybar --list-monitors 2>/dev/null | cut -d: -f1 || true)
: > "$state/polybar-profile.log"
if [[ ${#monitors[@]} -eq 0 ]]; then
    width="$(xdpyinfo 2>/dev/null | awk '/dimensions:/{split($2,a,"x"); print a[1]; exit}')"; [[ "$width" =~ ^[0-9]+$ ]] || width=1920
    profile="$(choose_profile "$width")"; printf 'default\t%s\t%s\n' "$width" "$profile" >> "$state/polybar-profile.log"
    PARROT_BAR_PROFILE="$profile" polybar --reload "top-$profile" -c "$config" &
else
    for monitor in "${monitors[@]}"; do
        width="$(monitor_width "$monitor")"; [[ "$width" =~ ^[0-9]+$ ]] || width=1920
        profile="$(choose_profile "$width")"; printf '%s\t%s\t%s\n' "$monitor" "$width" "$profile" >> "$state/polybar-profile.log"
        MONITOR="$monitor" PARROT_BAR_PROFILE="$profile" polybar --reload "top-$profile" -c "$config" &
    done
fi
