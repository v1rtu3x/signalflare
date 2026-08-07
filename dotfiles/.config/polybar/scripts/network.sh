#!/usr/bin/env bash
set -u
runtime=${XDG_RUNTIME_DIR:-/tmp}
monitor=${MONITOR:-default}
monitor=${monitor//[^[:alnum:]_.-]/_}
iface=$(ip route show default 2>/dev/null | awk 'NR==1 {print $5}')
if [[ -z "$iface" || ! -r "/sys/class/net/$iface/statistics/rx_bytes" ]]; then
    printf 'NET offline\n'
    exit 0
fi
rx=$(cat "/sys/class/net/$iface/statistics/rx_bytes")
tx=$(cat "/sys/class/net/$iface/statistics/tx_bytes")
now=$(date +%s)
state="$runtime/signalflare-net-${UID}-${iface}-${monitor}"
prev_rx=$rx
prev_tx=$tx
prev_now=$now
if [[ -r "$state" ]]; then
    read -r prev_rx prev_tx prev_now < "$state" || true
fi
printf '%s %s %s\n' "$rx" "$tx" "$now" > "$state.tmp"
mv -f "$state.tmp" "$state"
elapsed=$(( now - prev_now ))
(( elapsed > 0 )) || elapsed=1
down=$(( (rx - prev_rx) / elapsed ))
up=$(( (tx - prev_tx) / elapsed ))
(( down >= 0 )) || down=0
(( up >= 0 )) || up=0
human() {
    awk -v n="$1" 'BEGIN {
        if (n >= 1073741824) printf "%.1fG", n/1073741824;
        else if (n >= 1048576) printf "%.1fM", n/1048576;
        else if (n >= 1024) printf "%.0fK", n/1024;
        else printf "%dB", n;
    }'
}
connection=$(nmcli -t -f DEVICE,STATE,CONNECTION device status 2>/dev/null | awk -F: -v dev="$iface" '$1==dev && $2=="connected" {print $3; exit}')
[[ -n "$connection" ]] || connection="$iface"
printf 'NET %sD %sU %.18s\n' "$(human "$down")" "$(human "$up")" "$connection"
