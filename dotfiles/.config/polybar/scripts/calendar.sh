#!/usr/bin/env bash
set -u
if command -v yad >/dev/null 2>&1; then
    yad --calendar --undecorated --close-on-unfocus --width=300 --height=260 --title="Calendar" >/dev/null 2>&1 &
elif command -v zenity >/dev/null 2>&1; then
    zenity --calendar --title="Calendar" >/dev/null 2>&1 &
else
    alacritty --title Calendar --hold -e bash -lc 'cal -3' &
fi
