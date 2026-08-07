#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"

for required in install.sh bootstrap.sh enforce-gui-theme.sh scripts dotfiles themes icons; do
  [[ -e "$ROOT/$required" ]] || { printf '[ERROR] Missing repository component: %s\n' "$required" >&2; exit 1; }
done

MODE='themes'
WITH_SECURITY=0
YES=0
OBSIDIAN=''
SKIP_PHOTOGIMP=0

usage(){ cat <<'USAGE'
Signalflare setup

Usage: ./setup.sh [options]
  --themes-only           Reapply the rice + application themes (default)
  --enforce-gui           Reapply GTK/Qt/KDE/icons and GUI application themes
  --bar-only              Reapply only the responsive Polybar
  --install-all           Install the daily-driver stack and apply everything
  --security              Add the optional cybersecurity package list
  --obsidian-vault PATH   Explicit Obsidian vault to theme
  --skip-photogimp        Skip the optional PhotoGIMP patch
  -y, --yes               Skip confirmation prompts handled by this wrapper
  -h, --help              Show help
USAGE
}

while (($#)); do
  case "$1" in
    --themes-only) MODE='themes' ;;
    --enforce-gui) MODE='gui' ;;
    --bar-only) MODE='bar' ;;
    --install-all) MODE='all' ;;
    --security) WITH_SECURITY=1 ;;
    --obsidian-vault)
      shift; (($#)) || { echo 'Missing vault path.' >&2; exit 2; }
      OBSIDIAN="$1"
      ;;
    --skip-photogimp) SKIP_PHOTOGIMP=1 ;;
    -y|--yes) YES=1 ;;
    -h|--help) usage; exit 0 ;;
    *) printf 'Unknown option: %s\n' "$1" >&2; exit 2 ;;
  esac
  shift
done

[[ $EUID -ne 0 ]] || { echo 'Run Signalflare as your normal desktop user, not root.' >&2; exit 1; }

if [[ "$MODE" == all && $YES -eq 0 ]]; then
  cat <<'EOF_CONFIRM'
Signalflare will install the daily-driver packages available on this Parrot/Debian
system, optional Flatpaks, Brave, Signal, Vesktop and GIMP, then apply the rice.
EOF_CONFIRM
  read -r -p 'Type SIGNALFLARE to continue: ' answer
  [[ "$answer" == SIGNALFLARE ]] || { echo 'Cancelled.'; exit 0; }
fi

case "$MODE" in
  gui)
    args=()
    [[ -n "$OBSIDIAN" ]] && args+=(--obsidian-vault "$OBSIDIAN")
    exec "$ROOT/enforce-gui-theme.sh" "${args[@]}"
    ;;
  bar)
    exec "$ROOT/install.sh" --bar
    ;;
  themes)
    args=(--all)
    [[ -n "$OBSIDIAN" ]] && args+=(--obsidian-vault "$OBSIDIAN")
    "$ROOT/install.sh" "${args[@]}"
    gui_args=(--no-packages)
    [[ -n "$OBSIDIAN" ]] && gui_args+=(--obsidian-vault "$OBSIDIAN")
    "$ROOT/enforce-gui-theme.sh" "${gui_args[@]}"
    ;;
  all)
    boot=(--flatpak --codium-extensions)
    (( WITH_SECURITY == 1 )) && boot+=(--security)
    "$ROOT/bootstrap.sh" "${boot[@]}"
    "$ROOT/scripts/install-desktop-apps.sh" --yes

    args=(--all)
    [[ -n "$OBSIDIAN" ]] && args+=(--obsidian-vault "$OBSIDIAN")
    "$ROOT/install.sh" "${args[@]}"

    if (( SKIP_PHOTOGIMP == 0 )); then
      rc=0
      "$ROOT/scripts/install-photogimp.sh" --yes || rc=$?
      if [[ $rc -eq 3 ]]; then
        printf '\n[INFO] PhotoGIMP is pending. Launch GIMP once, close it, then run:\n  %s/scripts/install-photogimp.sh\n\n' "$ROOT"
      elif [[ $rc -ne 0 ]]; then
        echo '[WARN] PhotoGIMP failed; the rest of Signalflare is installed.' >&2
      fi
    fi

    gui_args=(--skip-apt-update)
    [[ -n "$OBSIDIAN" ]] && gui_args+=(--obsidian-vault "$OBSIDIAN")
    "$ROOT/enforce-gui-theme.sh" "${gui_args[@]}"
    ;;
esac

printf '[INFO] Signalflare applied. Log out/in to i3 for the full GUI environment, or run signalflare-reload inside i3.\n'
