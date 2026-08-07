#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
WITH_SECURITY=0
WITH_FLATPAK=0
WITH_CODIUM_EXTENSIONS=0
SKIP_UPDATE=0

usage(){ cat <<USAGE
Usage: ./bootstrap.sh [--security] [--flatpak] [--codium-extensions] [--skip-update]

Installs packages only when they are present in your configured Parrot/Debian
repositories. It does not add third-party APT repositories.
USAGE
}
while (($#)); do
  case "$1" in
    --security) WITH_SECURITY=1 ;;
    --flatpak) WITH_FLATPAK=1 ;;
    --codium-extensions) WITH_CODIUM_EXTENSIONS=1 ;;
    --skip-update) SKIP_UPDATE=1 ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Unknown option: $1" >&2; exit 2 ;;
  esac
  shift
done
[[ $EUID -ne 0 ]] || { echo 'Run as your normal user, not root.' >&2; exit 1; }
command -v sudo >/dev/null || { echo 'sudo is required.' >&2; exit 1; }
(( SKIP_UPDATE == 1 )) || sudo apt-get update

package_candidate_available(){
  local candidate
  candidate="$(LC_ALL=C apt-cache policy "$1" 2>/dev/null | awk '$1 == "Candidate:" {print $2; exit}')"
  [[ -n "$candidate" && "$candidate" != "(none)" ]]
}

install_list(){
  local file="$1" mode="${2:-batch}" pkg
  local available=()
  while IFS= read -r pkg; do
    [[ -n "$pkg" && "$pkg" != \#* ]] || continue
    if package_candidate_available "$pkg"; then
      if [[ "$mode" == individual ]]; then
        sudo DEBIAN_FRONTEND=noninteractive apt-get install -y "$pkg" || echo "[WARN] skipped: $pkg" >&2
      else
        available+=("$pkg")
      fi
    else
      echo "[WARN] unavailable in configured repositories: $pkg" >&2
    fi
  done < "$file"
  if [[ "$mode" == batch && ${#available[@]} -gt 0 ]]; then
    sudo DEBIAN_FRONTEND=noninteractive apt-get install -y "${available[@]}"
  fi
}

install_list "$ROOT/packages/apt-core.txt" batch
install_list "$ROOT/packages/apt-optional.txt" individual
(( WITH_SECURITY == 0 )) || install_list "$ROOT/packages/apt-security.txt" individual

if (( WITH_FLATPAK == 1 )); then
  if ! command -v flatpak >/dev/null 2>&1; then
    sudo apt-get install -y flatpak xdg-desktop-portal xdg-desktop-portal-gtk
  fi
  flatpak remote-add --user --if-not-exists flathub https://flathub.org/repo/flathub.flatpakrepo
  while IFS= read -r app; do
    [[ -n "$app" && "$app" != \#* ]] || continue
    flatpak install --user -y flathub "$app" || echo "[WARN] Flatpak skipped: $app" >&2
  done < "$ROOT/packages/flatpak.txt"
fi

if (( WITH_CODIUM_EXTENSIONS == 1 )); then
  if command -v codium >/dev/null 2>&1; then
    while IFS= read -r ext; do
      [[ -n "$ext" && "$ext" != \#* ]] || continue
      codium --install-extension "$ext" --force || echo "[WARN] extension unavailable: $ext" >&2
    done < "$ROOT/packages/codium-extensions.txt"
  else
    echo '[WARN] codium is not installed; skipping extensions.' >&2
  fi
fi

echo 'Package bootstrap complete.'
