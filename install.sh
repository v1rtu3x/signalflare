#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
PROFILE="all"
DRY_RUN=0
OBSIDIAN_VAULT=""
STATE_ROOT="${XDG_STATE_HOME:-$HOME/.local/state}/signalflare"
STAMP="$(date +%Y%m%d-%H%M%S)"
BACKUP="$STATE_ROOT/backups/$STAMP"
MANIFEST="$BACKUP/manifest.tsv"

BG='#111418'; CREAM='#e8d8c9'; SLATE='#4b607f'; ORANGE='#f3701e'

log() { printf '[INFO] %s\n' "$*"; }
warn() { printf '[WARN] %s\n' "$*" >&2; }
die() { printf '[ERROR] %s\n' "$*" >&2; exit 1; }

usage() {
  cat <<USAGE
Signalflare installer

Usage: ./install.sh [options]

  --all                 Install system rice + daily applications (default)
  --system              Install i3/Polybar/Rofi/Picom/Dunst/Alacritty/GTK/Qt,
                        helper scripts, launchers, wallpaper and icon theme
  --apps                Install daily-app themes/configs, including VSCodium
  --bar                 Install only responsive Polybar + bar profile helper
  --obsidian-vault PATH Copy the Obsidian CSS snippet into a vault
  --dry-run             Print planned changes only
  -h, --help            Show this help

Existing managed targets are copied to:
  $STATE_ROOT/backups/<timestamp>/

This script does not install packages. Run ./bootstrap.sh separately when wanted.
USAGE
}

while (($#)); do
  case "$1" in
    --all) PROFILE="all" ;;
    --system) PROFILE="system" ;;
    --apps) PROFILE="apps" ;;
    --bar) PROFILE="bar" ;;
    --obsidian-vault) shift; (($#)) || die '--obsidian-vault needs a path'; OBSIDIAN_VAULT="$1" ;;
    --dry-run) DRY_RUN=1 ;;
    -h|--help) usage; exit 0 ;;
    *) die "Unknown option: $1" ;;
  esac
  shift
done

[[ $EUID -ne 0 ]] || die 'Run as your normal desktop user, not root.'
[[ -d "$HOME" && -w "$HOME" ]] || die "HOME is not writable: $HOME"

if (( DRY_RUN == 0 )); then
  mkdir -p "$BACKUP"
  : > "$MANIFEST"
fi

backup_target() {
  local target="$1" rel backup_path
  rel="${target#"$HOME"/}"
  [[ "$rel" != "$target" ]] || die "Refusing target outside HOME: $target"
  backup_path="$BACKUP/$rel"

  if [[ -e "$target" || -L "$target" ]]; then
    log "Backup $target"
    if (( DRY_RUN == 0 )); then
      mkdir -p "$(dirname -- "$backup_path")"
      cp -a -- "$target" "$backup_path"
      printf 'backup\t%s\t%s\n' "$target" "$rel" >> "$MANIFEST"
    fi
  else
    if (( DRY_RUN == 0 )); then
      printf 'new\t%s\t-\n' "$target" >> "$MANIFEST"
    fi
  fi
}

render_placeholders() {
  local path="$1" f
  if [[ -f "$path" ]]; then
    grep -Iq . "$path" 2>/dev/null || return 0
    sed -i "s#__HOME__#$HOME#g" "$path"
    return
  fi
  while IFS= read -r -d '' f; do
    grep -Iq . "$f" 2>/dev/null || continue
    sed -i "s#__HOME__#$HOME#g" "$f"
  done < <(find "$path" -type f -print0)
}

install_path() {
  local src="$1" target="$2"
  [[ -e "$src" || -L "$src" ]] || die "Missing repository source: $src"
  backup_target "$target"
  log "Install $target"
  (( DRY_RUN == 1 )) && return 0
  rm -rf -- "$target"
  mkdir -p "$(dirname -- "$target")"
  cp -a -- "$src" "$target"
  render_placeholders "$target"
}

install_config_dir() {
  local name="$1"
  install_path "$ROOT/dotfiles/.config/$name" "$HOME/.config/$name"
}

install_config_file() {
  local rel="$1"
  install_path "$ROOT/dotfiles/.config/$rel" "$HOME/.config/$rel"
}

install_bin_and_launchers() {
  local f
  while IFS= read -r -d '' f; do
    install_path "$f" "$HOME/.local/bin/$(basename "$f")"
    (( DRY_RUN == 1 )) || chmod +x "$HOME/.local/bin/$(basename "$f")"
  done < <(find "$ROOT/bin" -maxdepth 1 -type f -name 'signalflare-*' -print0 | sort -z)

  while IFS= read -r -d '' f; do
    install_path "$f" "$HOME/.local/share/applications/$(basename "$f")"
  done < <(find "$ROOT/applications" -maxdepth 1 -type f -name 'signalflare-*.desktop' -print0 | sort -z)
}

install_system() {
  log 'Installing system rice configuration'
  local dir
  for dir in i3 polybar rofi picom dunst alacritty gtk-3.0 gtk-4.0 qt5ct qt6ct xsettingsd; do
    install_config_dir "$dir"
  done
  install_config_file 'environment.d/90-signalflare.conf'
  install_config_file 'kdeglobals'
  install_path "$ROOT/dotfiles/.Xresources" "$HOME/.Xresources"
  install_path "$ROOT/dotfiles/.xsessionrc" "$HOME/.xsessionrc"
  install_path "$ROOT/dotfiles/.gtkrc-2.0" "$HOME/.gtkrc-2.0"
  install_path "$ROOT/assets/wallpapers/signalflare.svg" "$HOME/.local/share/backgrounds/signalflare.svg"
  install_path "$ROOT/icons/Signalflare" "$HOME/.local/share/icons/Signalflare"
  install_bin_and_launchers
}

install_vscodium() {
  install_config_file 'VSCodium/User/settings.json'
  install_config_file 'VSCodium/User/keybindings.json'
  local ext_target="$HOME/.vscode-oss/extensions/v1rtu3x.signalflare-suite"
  install_path "$ROOT/themes/vscodium/signalflare-suite" "$ext_target"
}

install_apps() {
  log 'Installing daily-driver application themes/configs'
  local dir
  for dir in zellij yazi zathura sioyek ncmpcpp mpd mpDris2 cava btop mpv helix nvim bat lazygit signalflare; do
    install_config_dir "$dir"
  done
  install_config_file 'starship.toml'
  install_config_dir 'git'
  install_vscodium
  install_path "$ROOT/themes/brave/signalflare" "$HOME/.local/share/signalflare/brave-theme"
  install_path "$ROOT/themes/vesktop/Signalflare.css" "$HOME/.config/vesktop/settings/quickCss.css"
  install_path "$ROOT/themes/gimp/signalflare.css" "$HOME/.local/share/signalflare/gimp-theme.css"
  install_path "$ROOT/themes/signal/README.md" "$HOME/.local/share/signalflare/signal-theme.md"
  install_path "$ROOT/themes/obsidian/Signalflare.css" "$HOME/.local/share/signalflare/obsidian/Signalflare.css"
  # Enable Vesktop QuickCSS without replacing any other Vesktop setting.
  local vesktop_settings="$HOME/.config/vesktop/settings/settings.json"
  backup_target "$vesktop_settings"
  if (( DRY_RUN == 0 )); then
    mkdir -p "$(dirname -- "$vesktop_settings")"
    python3 - "$vesktop_settings" <<'PYVES'
from pathlib import Path
import json,sys
p=Path(sys.argv[1])
if p.exists():
    try: data=json.loads(p.read_text(encoding='utf-8'))
    except Exception:
        print(f'[WARN] Could not parse {p}; enable QuickCSS manually in Vesktop.', file=sys.stderr)
        raise SystemExit(0)
else:
    data={}
if not isinstance(data,dict): data={}
data['useQuickCss']=True
p.write_text(json.dumps(data,indent=2,sort_keys=True)+'\n',encoding='utf-8')
PYVES
  fi
  if [[ "$PROFILE" != "all" ]]; then
    install_path "$ROOT/icons/Signalflare" "$HOME/.local/share/icons/Signalflare"
    install_bin_and_launchers
  fi
}

install_bar_only() {
  log 'Installing responsive Polybar configuration only'
  install_config_dir 'polybar'
  install_path "$ROOT/bin/signalflare-bar-profile" "$HOME/.local/bin/signalflare-bar-profile"
  (( DRY_RUN == 1 )) || chmod +x "$HOME/.local/bin/signalflare-bar-profile"
}

case "$PROFILE" in
  all) install_system; install_apps ;;
  system) install_system ;;
  apps) install_apps ;;
  bar) install_bar_only ;;
  *) die "Internal profile error: $PROFILE" ;;
esac

if [[ -n "$OBSIDIAN_VAULT" ]]; then
  [[ -d "$OBSIDIAN_VAULT" ]] || die "Obsidian vault not found: $OBSIDIAN_VAULT"
  dest="$OBSIDIAN_VAULT/.obsidian/snippets/Signalflare.css"
  backup_target "$dest"
  log "Install Obsidian snippet: $dest"
  if (( DRY_RUN == 0 )); then
    mkdir -p "$(dirname -- "$dest")"
    cp "$ROOT/themes/obsidian/Signalflare.css" "$dest"
  fi
fi

if (( DRY_RUN == 1 )); then
  log 'Dry run complete; no files changed.'
  exit 0
fi

# Source only our shell fragment instead of replacing the user's .bashrc.
BASH_MARK='[ -f "$HOME/.config/signalflare/shell.sh" ] && source "$HOME/.config/signalflare/shell.sh"'
if [[ "$PROFILE" != "bar" ]] && { [[ ! -f "$HOME/.bashrc" ]] || ! grep -Fq "$BASH_MARK" "$HOME/.bashrc"; }; then
  backup_target "$HOME/.bashrc"
  log 'Enable Signalflare shell integration in ~/.bashrc'
  if (( DRY_RUN == 0 )); then
    [[ -f "$HOME/.bashrc" ]] || touch "$HOME/.bashrc"
    printf '\n# Signalflare dotfiles\n%s\n' "$BASH_MARK" >> "$HOME/.bashrc"
  fi
fi

# Native VSCodium is the recommended Parrot path. Restart it after installation.
if command -v gtk-update-icon-cache >/dev/null 2>&1; then
  gtk-update-icon-cache -f -t "$HOME/.local/share/icons/Signalflare" >/dev/null 2>&1 || true
fi
if [[ -n "${DBUS_SESSION_BUS_ADDRESS:-}" ]] && command -v gsettings >/dev/null 2>&1; then
  gsettings set org.gnome.desktop.interface color-scheme 'prefer-dark' >/dev/null 2>&1 || true
  gsettings set org.gnome.desktop.interface icon-theme 'Signalflare' >/dev/null 2>&1 || true
fi
if command -v update-desktop-database >/dev/null 2>&1; then
  update-desktop-database "$HOME/.local/share/applications" >/dev/null 2>&1 || true
fi

# Register the bundled bat syntax theme when bat/batcat is installed.
if command -v bat >/dev/null 2>&1; then
  bat cache --build >/dev/null 2>&1 || warn 'bat theme cache rebuild failed.'
elif command -v batcat >/dev/null 2>&1; then
  batcat cache --build >/dev/null 2>&1 || warn 'bat theme cache rebuild failed.'
fi

# Adjust Polybar tray syntax to the installed Polybar version.
if [[ -x "$ROOT/scripts/polybar-tray-compat.sh" && -f "$HOME/.config/polybar/config.ini" ]]; then
  "$ROOT/scripts/polybar-tray-compat.sh" "$HOME/.config/polybar/config.ini" || warn 'Polybar tray compatibility patch skipped.'
fi

log "Installation complete. Backup: $BACKUP"
if [[ "$PROFILE" == all || "$PROFILE" == apps ]]; then
  log 'Restart VSCodium to load Signalflare + Signalflare Icons.'
  log 'Restart Vesktop to load Signalflare QuickCSS.'
  log 'Run signalflare-brave-theme once to activate the staged Brave theme extension.'
  log "Run signalflare-signal-theme for Signal supported color walkthrough."
fi
if [[ "$PROFILE" != bar ]]; then log 'Open a new terminal to load shell/Starship integration.'; fi
if [[ -n "$OBSIDIAN_VAULT" ]]; then
  log 'Enable Signalflare under Obsidian Settings -> Appearance -> CSS snippets.'
fi
log 'Inside i3, run ~/.local/bin/signalflare-reload or log out/in to refresh the whole session.'
