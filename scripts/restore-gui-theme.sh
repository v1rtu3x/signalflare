#!/usr/bin/env bash
set -Eeuo pipefail
STATE_ROOT="${XDG_STATE_HOME:-$HOME/.local/state}/signalflare/gui-theme-backups"
backup="${1:-}"
if [[ -z "$backup" ]]; then
  backup="$(find "$STATE_ROOT" -mindepth 1 -maxdepth 1 -type d -printf '%p\n' 2>/dev/null | sort | tail -n 1)"
fi
[[ -n "$backup" && -d "$backup" ]] || { echo '[ERROR] No GUI-theme backup found.' >&2; exit 1; }
manifest="$backup/manifest.tsv"
[[ -f "$manifest" ]] || { echo "[ERROR] Missing backup manifest: $manifest" >&2; exit 1; }
[[ $EUID -ne 0 ]] || { echo '[ERROR] Run as your normal user, not root.' >&2; exit 1; }
mapfile -t lines < "$manifest"
for ((i=${#lines[@]}-1; i>=0; i--)); do
  IFS=$'\t' read -r kind target rel <<<"${lines[$i]}"
  [[ "$target" == "$HOME"/* ]] || continue
  case "$kind" in
    new)
      rm -rf -- "$target"
      ;;
    backup)
      src="$backup/$rel"
      [[ -e "$src" || -L "$src" ]] || { echo "[WARN] Missing backup payload: $src" >&2; continue; }
      rm -rf -- "$target"
      mkdir -p "$(dirname -- "$target")"
      cp -a -- "$src" "$target"
      ;;
  esac
done
printf '[INFO] Restored GUI theme backup: %s\n' "$backup"
printf '[INFO] Log out and back in to refresh GTK/Qt session state.\n'
