#!/usr/bin/env bash
set -u
if ! command -v playerctl >/dev/null 2>&1; then
    printf 'MEDIA n/a\n'
    exit 0
fi
status=$(playerctl status 2>/dev/null || true)
track=$(playerctl metadata --format '{{artist}} - {{title}}' 2>/dev/null | head -n 1 || true)
track=${track//$'\n'/ }
[[ -n "$track" ]] || track="No media"
case "$status" in
    Playing) prefix="PLAY" ;;
    Paused) prefix="PAUSE" ;;
    *) prefix="MEDIA" ;;
esac
printf '%s %.52s\n' "$prefix" "$track"
