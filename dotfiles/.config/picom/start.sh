#!/usr/bin/env bash
set -u
config="$HOME/.config/picom/picom.conf"
if picom --config "$config"; then
    exit 0
fi
exec picom --backend xrender --vsync
