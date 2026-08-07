#!/usr/bin/env bash
set -u

export PATH="$HOME/.local/bin:$PATH"
STATE_DIR="$HOME/.local/state/signalflare-i3-rice"
LOG="$STATE_DIR/session.log"
mkdir -p "$STATE_DIR"

run_once_name() {
    local process="$1"
    shift
    if ! pgrep -u "$USER" -x "$process" >/dev/null 2>&1; then
        "$@" >>"$LOG" 2>&1 &
    fi
}

run_once_pattern() {
    local pattern="$1"
    shift
    if ! pgrep -u "$USER" -f "$pattern" >/dev/null 2>&1; then
        "$@" >>"$LOG" 2>&1 &
    fi
}

command -v dbus-update-activation-environment >/dev/null 2>&1 && \
    dbus-update-activation-environment --systemd DISPLAY XAUTHORITY XDG_CURRENT_DESKTOP >/dev/null 2>&1 || true
command -v systemctl >/dev/null 2>&1 && \
    systemctl --user import-environment DISPLAY XAUTHORITY XDG_CURRENT_DESKTOP >/dev/null 2>&1 || true

command -v xrdb >/dev/null 2>&1 && xrdb -merge "$HOME/.Xresources" >/dev/null 2>&1 || true
command -v xsetroot >/dev/null 2>&1 && xsetroot -cursor_name left_ptr >/dev/null 2>&1 || true
command -v xset >/dev/null 2>&1 && xset r rate 250 45 >/dev/null 2>&1 || true
command -v numlockx >/dev/null 2>&1 && numlockx on >/dev/null 2>&1 || true

command -v xsettingsd >/dev/null 2>&1 && run_once_name xsettingsd xsettingsd -c "$HOME/.config/xsettingsd/xsettingsd.conf"

"$HOME/.local/bin/signalflare-wallpaper" default >/dev/null 2>&1 || true

pkill -u "$USER" -x polybar >/dev/null 2>&1 || true
"$HOME/.config/polybar/launch.sh" >>"$LOG" 2>&1 &

if command -v picom >/dev/null 2>&1; then
    pkill -u "$USER" -x picom >/dev/null 2>&1 || true
    "$HOME/.config/picom/start.sh" >>"$LOG" 2>&1 &
fi

if command -v dunst >/dev/null 2>&1; then
    pkill -u "$USER" -x dunst >/dev/null 2>&1 || true
    dunst -config "$HOME/.config/dunst/dunstrc" >>"$LOG" 2>&1 &
fi

command -v nm-applet >/dev/null 2>&1 && run_once_name nm-applet nm-applet
command -v blueman-applet >/dev/null 2>&1 && run_once_name blueman-applet blueman-applet
command -v udiskie >/dev/null 2>&1 && run_once_name udiskie udiskie --tray
command -v xfce4-power-manager >/dev/null 2>&1 && run_once_name xfce4-power-manager xfce4-power-manager

for agent in \
    /usr/libexec/polkit-kde-authentication-agent-1 \
    /usr/lib/polkit-kde-authentication-agent-1 \
    /usr/lib/policykit-1-gnome/polkit-gnome-authentication-agent-1 \
    /usr/lib/mate-polkit/polkit-mate-authentication-agent-1; do
    if [[ -x "$agent" ]]; then
        run_once_pattern "$(basename "$agent")" "$agent"
        break
    fi
done

if command -v xss-lock >/dev/null 2>&1; then
    run_once_name xss-lock xss-lock --transfer-sleep-lock -- "$HOME/.local/bin/signalflare-lock"
fi
