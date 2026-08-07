#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
YES=0; SKIP_UPDATE=0
log(){ printf '[INFO] %s\n' "$*"; }
warn(){ printf '[WARN] %s\n' "$*" >&2; }
die(){ printf '[ERROR] %s\n' "$*" >&2; exit 1; }
usage(){ cat <<'EOF'
Usage: ./scripts/install-desktop-apps.sh [--yes] [--skip-update]

Installs the explicitly requested GUI applications from their upstream sources:
  Brave          official Brave Debian repository
  Signal         official Signal Debian repository
  Discord        Vesktop release from Vencord/Vesktop on GitHub
  GIMP 3+        Parrot/Debian package when version >= 3; otherwise GIMP Flatpak

This command changes APT source configuration for Brave and Signal.
EOF
}
while (($#)); do case "$1" in --yes|-y) YES=1;; --skip-update) SKIP_UPDATE=1;; -h|--help) usage; exit 0;; *) die "Unknown option: $1";; esac; shift; done
[[ $EUID -ne 0 ]] || die 'Run as your normal desktop user, not root.'
command -v sudo >/dev/null || die 'sudo is required.'
command -v curl >/dev/null || sudo apt-get install -y curl
command -v gpg >/dev/null || sudo apt-get install -y gnupg
command -v python3 >/dev/null || sudo apt-get install -y python3
if (( YES==0 )); then
  cat <<'EOF'
This opt-in step will add the official Brave and Signal APT source files, install
Vesktop from its GitHub release, and ensure GIMP 3+ is installed.
EOF
  read -r -p 'Type INSTALL-APPS to continue: ' answer
  [[ "$answer" == INSTALL-APPS ]] || die 'Cancelled.'
fi

tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT

install_brave(){
  log 'Configuring official Brave repository'
  curl -fsSLo "$tmp/brave.gpg" https://brave-browser-apt-release.s3.brave.com/brave-browser-archive-keyring.gpg
  curl -fsSLo "$tmp/brave.sources" https://brave-browser-apt-release.s3.brave.com/brave-browser.sources
  sudo install -m 0644 "$tmp/brave.gpg" /usr/share/keyrings/brave-browser-archive-keyring.gpg
  sudo install -m 0644 "$tmp/brave.sources" /etc/apt/sources.list.d/brave-browser-release.sources
}
install_signal_repo(){
  log 'Configuring official Signal repository'
  curl -fsSL https://updates.signal.org/desktop/apt/keys.asc | gpg --dearmor > "$tmp/signal.gpg"
  curl -fsSLo "$tmp/signal.sources" https://updates.signal.org/static/desktop/apt/signal-desktop.sources
  sudo install -m 0644 "$tmp/signal.gpg" /usr/share/keyrings/signal-desktop-keyring.gpg
  sudo install -m 0644 "$tmp/signal.sources" /etc/apt/sources.list.d/signal-desktop.sources
}
install_brave
install_signal_repo
(( SKIP_UPDATE==1 )) || sudo apt-get update

# Prefer the normal Brave release package. Keep Brave Origin as a compatibility fallback
# because the launcher/theme helpers can support either product without profile patching.
brave_pkg=''
for candidate in brave-browser brave-origin; do
  if apt-cache show "$candidate" >/dev/null 2>&1; then brave_pkg="$candidate"; break; fi
done
[[ -n "$brave_pkg" ]] || die 'Brave package not found after adding its official repository.'
sudo DEBIAN_FRONTEND=noninteractive apt-get install -y "$brave_pkg" signal-desktop

install_vesktop(){
  local arch suffix json url digest name deb
  arch="$(dpkg --print-architecture)"
  case "$arch" in amd64) suffix='_amd64.deb';; arm64) suffix='_arm64.deb';; *) warn "Vesktop native DEB is not handled for architecture: $arch"; return 0;; esac
  json="$tmp/vesktop.json"; curl -fsSL -H 'Accept: application/vnd.github+json' -o "$json" https://api.github.com/repos/Vencord/Vesktop/releases/latest
  mapfile -t fields < <(python3 - "$json" "$suffix" <<'PYVES'
import json,sys
j=json.load(open(sys.argv[1],encoding='utf-8')); suffix=sys.argv[2]
for a in j.get('assets',[]):
    if a.get('name','').endswith(suffix):
        print(a.get('browser_download_url','')); print(a.get('digest','')); print(a.get('name','')); break
PYVES
)
  url="${fields[0]:-}"; digest="${fields[1]:-}"; name="${fields[2]:-}"
  [[ -n "$url" && -n "$name" ]] || { warn 'No matching Vesktop DEB found in latest GitHub release.'; return 0; }
  deb="$tmp/$name"; log "Downloading Vesktop: $name"; curl -fL -o "$deb" "$url"
  if [[ "$digest" == sha256:* ]]; then printf '%s  %s\n' "${digest#sha256:}" "$deb" | sha256sum -c -; else warn 'GitHub release did not expose an SHA-256 digest; continuing without digest verification.'; fi
  sudo DEBIAN_FRONTEND=noninteractive apt-get install -y "$deb"
}
install_vesktop

version_ge_3(){
  local version="$1"; dpkg --compare-versions "$version" ge 3.0 2>/dev/null
}
install_gimp(){
  local candidate=''
  if command -v gimp >/dev/null 2>&1; then
    candidate="$(gimp --version 2>/dev/null | grep -oE '[0-9]+\.[0-9]+([.][0-9]+)?' | head -n1 || true)"
    if [[ -n "$candidate" ]] && version_ge_3 "$candidate"; then log "GIMP $candidate already installed"; return 0; fi
  fi
  candidate="$(apt-cache policy gimp 2>/dev/null | awk '/Candidate:/{print $2; exit}')"
  candidate="${candidate%%-*}"
  if [[ -n "$candidate" && "$candidate" != '(none)' ]] && version_ge_3 "$candidate"; then
    log "Installing GIMP $candidate from configured APT repositories"; sudo DEBIAN_FRONTEND=noninteractive apt-get install -y gimp; return 0
  fi
  log 'Configured APT repositories do not provide GIMP 3+; installing the official GIMP Flatpak reference'
  if ! command -v flatpak >/dev/null 2>&1; then sudo apt-get install -y flatpak xdg-desktop-portal xdg-desktop-portal-gtk; fi
  flatpak install --user -y https://flathub.org/repo/appstream/org.gimp.GIMP.flatpakref
}
install_gimp
log 'Requested desktop applications are installed.'
