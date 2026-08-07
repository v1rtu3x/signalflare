#!/usr/bin/env bash
set -u
if command -v brightnessctl >/dev/null 2>&1; then
    value=$(brightnessctl -m 2>/dev/null | awk -F, 'NR==1 {print $4}')
    [[ -n "$value" ]] && printf 'BRI %s\n' "$value" || printf 'BRI n/a\n'
else
    printf 'BRI n/a\n'
fi
