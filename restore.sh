#!/usr/bin/env bash
set -Eeuo pipefail
STATE_ROOT="${XDG_STATE_HOME:-$HOME/.local/state}/signalflare"
BACKUP_ROOT="$STATE_ROOT/backups"
choice="${1:-latest}"

if [[ "$choice" == latest ]]; then
  backup=$(find "$BACKUP_ROOT" -mindepth 1 -maxdepth 1 -type d -printf '%p\n' 2>/dev/null | sort | tail -n 1)
else
  backup="$choice"
fi
[[ -n "${backup:-}" && -d "$backup" ]] || { echo "Backup not found: ${backup:-$choice}" >&2; exit 1; }
manifest="$backup/manifest.tsv"
[[ -f "$manifest" ]] || { echo "Manifest missing: $manifest" >&2; exit 1; }

# Remove installed targets first, in reverse depth order.
mapfile -t targets < <(awk -F '\t' '$1=="backup" || $1=="new" {print $2}' "$manifest" | awk '{print length, $0}' | sort -rn | cut -d' ' -f2-)
for target in "${targets[@]}"; do
  [[ "$target" == "$HOME"/* ]] || continue
  rm -rf -- "$target"
done

# Restore each backed-up object.
while IFS=$'\t' read -r kind target rel; do
  case "$kind" in
    backup)
      mkdir -p "$(dirname -- "$target")"
      cp -a -- "$backup/$rel" "$target"
      ;;
    bashrc)
      cp -a -- "$backup/$rel" "$target"
      ;;
  esac
done < "$manifest"

echo "Restored: $backup"
echo 'Log out/in if GTK, Qt, icons, or i3 still show the installed theme.'
