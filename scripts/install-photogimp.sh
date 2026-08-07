#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
YES=0
while (($#)); do case "$1" in --yes|-y) YES=1;; -h|--help) printf 'Usage: ./scripts/install-photogimp.sh [--yes]\n'; exit 0;; *) printf '[ERROR] Unknown option: %s\n' "$1" >&2; exit 2;; esac; shift; done
[[ $EUID -ne 0 ]] || { printf '[ERROR] Run as your normal user.\n' >&2; exit 1; }
command -v git >/dev/null 2>&1 || { printf '[ERROR] git is required. Run ./bootstrap.sh first.\n' >&2; exit 1; }
config="${XDG_CONFIG_HOME:-$HOME/.config}/GIMP/3.0"
if [[ ! -d "$config" ]]; then
  cat >&2 <<'EOF'
[WARN] GIMP 3 has not generated ~/.config/GIMP/3.0 yet.
Launch GIMP once, close it completely, then rerun:
  ./scripts/install-photogimp.sh
This follows PhotoGIMP's upstream installation requirement.
EOF
  exit 3
fi
if pgrep -x gimp >/dev/null 2>&1 || pgrep -f 'org.gimp.GIMP' >/dev/null 2>&1; then
  printf '[ERROR] Close GIMP before installing PhotoGIMP.\n' >&2; exit 1
fi
if (( YES==0 )); then
  printf 'This will replace GIMP 3 configuration with PhotoGIMP after creating a backup.\n'
  read -r -p 'Type PHOTOGIMP to continue: ' answer
  [[ "$answer" == PHOTOGIMP ]] || { printf '[INFO] Cancelled.\n'; exit 0; }
fi
stamp="$(date +%Y%m%d-%H%M%S)"; backup="${XDG_STATE_HOME:-$HOME/.local/state}/signalflare/photogimp-backups/$stamp"; mkdir -p "$backup"
cp -a "$config" "$backup/3.0"
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
git clone --depth 1 https://github.com/Diolinux/PhotoGIMP.git "$tmp/PhotoGIMP"
src="$tmp/PhotoGIMP/.config/GIMP/3.0"; [[ -d "$src" ]] || { printf '[ERROR] Upstream PhotoGIMP tree did not contain .config/GIMP/3.0. Nothing changed.\n' >&2; exit 1; }
commit="$(git -C "$tmp/PhotoGIMP" rev-parse HEAD)"
mkdir -p "$config"; cp -a "$src/." "$config/"
css="$config/theme.css"; printf '\n/* BEGIN SIGNALFLARE OVERLAY */\n' >> "$css"; cat "$ROOT/themes/gimp/signalflare.css" >> "$css"; printf '\n/* END SIGNALFLARE OVERLAY */\n' >> "$css"
printf '%s\n' "$commit" > "$config/.signalflare-photogimp-commit"
printf '[INFO] PhotoGIMP installed from commit %s\n' "$commit"
printf '[INFO] Previous GIMP config backup: %s\n' "$backup"
printf '[INFO] Open GIMP through: signalflare-gimp\n'
