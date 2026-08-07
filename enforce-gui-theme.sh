#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
STATE_ROOT="${XDG_STATE_HOME:-$HOME/.local/state}/signalflare"
STAMP="$(date +%Y%m%d-%H%M%S)"
BACKUP="$STATE_ROOT/gui-theme-backups/$STAMP"
MANIFEST="$BACKUP/manifest.tsv"
NO_PACKAGES=0
SKIP_APT_UPDATE=0
DRY_RUN=0
AUDIT_ONLY=0
EXPLICIT_VAULTS=()

BG='#111418'; BG_ALT='#171b22'; PANEL='#1d232c'; PANEL_ALT='#252d38'
CREAM='#e8d8c9'; SLATE='#4b607f'; ORANGE='#f3701e'; MUTED='#9aa4b2'
RED='#d75f5f'; GREEN='#7f9f7f'
QT_STYLE_RESULT='Fusion'

log(){ printf '[INFO] %s\n' "$*"; }
warn(){ printf '[WARN] %s\n' "$*" >&2; }
die(){ printf '[ERROR] %s\n' "$*" >&2; exit 1; }

usage(){ cat <<'USAGE'
Signalflare GUI Theme Enforcer

Usage: ./enforce-gui-theme.sh [options]

  --no-packages           Do not install missing GTK/Qt/Kvantum theme helpers
  --skip-apt-update       Do not refresh APT metadata before dependency install
  --obsidian-vault PATH   Explicit Obsidian vault to theme (repeatable)
  --audit                 Inspect current theme state without changing anything
  --dry-run               Print the main planned operations without changing files
  -h, --help              Show help

The script enforces the Signalflare palette at multiple layers:
  * GTK 2/3/4 + XSettings + GSettings
  * Qt 5/6 + KDE colors + Kvantum (Dolphin/Okular/Qt GUI applications)
  * XDG/Papirus-compatible icon theme
  * Flatpak GTK exposure/overrides
  * VSCodium native + Flatpak configuration/theme extension
  * Obsidian vault theme auto-discovery/activation
  * Vesktop/Discord QuickCSS and Brave theme launcher

A full log-out/log-in is required after the run so i3 and D-Bus launched apps
inherit the new session environment.
USAGE
}

while (($#)); do
  case "$1" in
    --no-packages) NO_PACKAGES=1 ;;
    --skip-apt-update) SKIP_APT_UPDATE=1 ;;
    --obsidian-vault) shift; (($#)) || die '--obsidian-vault requires a path'; EXPLICIT_VAULTS+=("$1") ;;
    --audit) AUDIT_ONLY=1 ;;
    --dry-run) DRY_RUN=1 ;;
    -h|--help) usage; exit 0 ;;
    *) die "Unknown option: $1" ;;
  esac
  shift
done

[[ $EUID -ne 0 ]] || die 'Run this as your normal desktop user, not root.'
[[ -d "$ROOT/themes" && -d "$ROOT/icons" ]] || die 'Run the script from inside the complete Signalflare repository.'

backup_once(){
  local target="$1" rel out marker
  [[ "$target" == "$HOME"/* ]] || return 0
  rel="${target#"$HOME"/}"
  marker="$BACKUP/.seen/${rel//\//__}"
  [[ -e "$marker" ]] && return 0
  (( DRY_RUN == 1 )) && return 0
  mkdir -p "$(dirname -- "$marker")" "$BACKUP"
  : > "$marker"
  touch "$MANIFEST"
  if [[ -e "$target" || -L "$target" ]]; then
    out="$BACKUP/$rel"
    mkdir -p "$(dirname -- "$out")"
    cp -a -- "$target" "$out"
    printf 'backup\t%s\t%s\n' "$target" "$rel" >> "$MANIFEST"
  else
    printf 'new\t%s\t-\n' "$target" >> "$MANIFEST"
  fi
}

copy_tree(){
  local src="$1" dst="$2"
  [[ -e "$src" ]] || die "Missing repository asset: $src"
  log "Install $dst"
  (( DRY_RUN == 1 )) && return 0
  backup_once "$dst"
  rm -rf -- "$dst"
  mkdir -p "$(dirname -- "$dst")"
  cp -a -- "$src" "$dst"
}

write_file(){
  local dst="$1"
  log "Write $dst"
  (( DRY_RUN == 1 )) && { cat >/dev/null; return 0; }
  backup_once "$dst"
  mkdir -p "$(dirname -- "$dst")"
  cat > "$dst"
}

package_candidate_available(){
  # apt-cache show may return metadata for obsolete/replaced packages that have
  # no installable version.  Parrot currently exposes exactly that situation
  # for qt6-style-kvantum-themes, which is replaced by
  # qt-style-kvantum-themes.  Check the actual APT candidate instead.
  local candidate
  candidate="$(LC_ALL=C apt-cache policy "$1" 2>/dev/null | awk '$1 == "Candidate:" {print $2; exit}')"
  [[ -n "$candidate" && "$candidate" != "(none)" ]]
}

package_installed(){
  dpkg-query -W -f='${Status}' "$1" 2>/dev/null | grep -q '^install ok installed$'
}

install_dependencies(){
  (( NO_PACKAGES == 1 || DRY_RUN == 1 )) && return 0
  command -v apt-get >/dev/null 2>&1 || { warn 'apt-get unavailable; skipping optional GUI theme dependencies.'; return 0; }
  command -v sudo >/dev/null 2>&1 || { warn 'sudo unavailable; skipping optional GUI theme dependencies.'; return 0; }

  # Keep engines separate from their theme-data package.  Debian/Parrot package
  # naming has changed across releases; the first installable theme-data
  # alternative is selected below.
  local wanted=(
    xsettingsd libglib2.0-bin desktop-file-utils
    gnome-themes-extra adwaita-icon-theme papirus-icon-theme breeze-icon-theme
    qt5ct qt6ct qt5-style-kvantum qt6-style-kvantum
  )
  local theme_alternatives=(
    qt-style-kvantum-themes
    qt5-style-kvantum-themes
    qt6-style-kvantum-themes
  )
  local install=() p theme_pkg=''

  if (( SKIP_APT_UPDATE == 0 )); then
    log 'Refreshing APT package metadata'
    if ! sudo apt-get update; then
      warn 'APT metadata refresh failed. Continuing with the currently cached package lists.'
    fi
  fi

  for p in "${wanted[@]}"; do
    if package_candidate_available "$p"; then
      install+=("$p")
    else
      warn "Skipping unavailable package (no APT candidate): $p"
    fi
  done

  for p in "${theme_alternatives[@]}"; do
    if package_candidate_available "$p"; then
      theme_pkg="$p"
      install+=("$p")
      break
    fi
  done
  [[ -n "$theme_pkg" ]] || warn 'No Kvantum theme-data package has an installable candidate; Fusion fallback will remain available.'

  if ((${#install[@]} == 0)); then
    warn 'No optional theme-engine packages were found in the configured repositories.'
    return 0
  fi

  # Install one package at a time because every item here is optional.  A single
  # renamed/temporarily broken helper must never abort the actual theme
  # enforcement stage again.
  for p in "${install[@]}"; do
    if package_installed "$p"; then
      log "Theme helper already installed: $p"
      continue
    fi
    log "Installing theme helper: $p"
    if ! sudo apt-get install -y --no-install-recommends "$p"; then
      warn "Could not install optional theme helper: $p (continuing)"
    fi
  done
}

kvantum_plugin_present(){
  command -v kvantummanager >/dev/null 2>&1 && return 0
  local roots=(/usr/lib)
  [[ -d /usr/lib64 ]] && roots+=(/usr/lib64)
  find "${roots[@]}" -type f \( -iname 'libkvantum*.so' -o -iname '*kvantum*.so' \) -print -quit 2>/dev/null | grep -q .
}

install_icons(){
  copy_tree "$ROOT/icons/Signalflare" "$HOME/.local/share/icons/Signalflare"
  if command -v gtk-update-icon-cache >/dev/null 2>&1 && (( DRY_RUN == 0 )); then
    gtk-update-icon-cache -f -t "$HOME/.local/share/icons/Signalflare" >/dev/null 2>&1 || true
  fi
}

install_gtk_theme(){
  local theme="$HOME/.local/share/themes/Signalflare" ver base
  log 'Building Signalflare GTK theme from the installed Adwaita base plus palette overrides'
  (( DRY_RUN == 0 )) && backup_once "$theme"
  (( DRY_RUN == 0 )) && rm -rf "$theme" && mkdir -p "$theme"

  for ver in gtk-2.0 gtk-3.0 gtk-4.0; do
    base=''
    for candidate in "/usr/share/themes/Adwaita-dark/$ver" "/usr/share/themes/Adwaita/$ver"; do
      if [[ -d "$candidate" ]]; then base="$candidate"; break; fi
    done
    if (( DRY_RUN == 0 )); then
      mkdir -p "$theme/$ver"
      [[ -n "$base" ]] && cp -a "$base/." "$theme/$ver/"
    fi
  done

  if (( DRY_RUN == 0 )); then
    # GTK3/4: user theme CSS is deliberately layered after the valid system base.
    touch "$theme/gtk-3.0/gtk.css" "$theme/gtk-4.0/gtk.css"
    cat "$ROOT/themes/system/gtk-3.0-overrides.css" >> "$theme/gtk-3.0/gtk.css"
    cat "$ROOT/themes/system/gtk-4.0-overrides.css" >> "$theme/gtk-4.0/gtk.css"

    # Also install the overlays as user CSS. This catches applications that select
    # another GTK theme name but still honor the per-user stylesheet.
    backup_once "$HOME/.config/gtk-3.0/gtk.css"
    backup_once "$HOME/.config/gtk-4.0/gtk.css"
    mkdir -p "$HOME/.config/gtk-3.0" "$HOME/.config/gtk-4.0"
    cp "$ROOT/themes/system/gtk-3.0-overrides.css" "$HOME/.config/gtk-3.0/gtk.css"
    cp "$ROOT/themes/system/gtk-4.0-overrides.css" "$HOME/.config/gtk-4.0/gtk.css"
  fi

  write_file "$HOME/.config/gtk-3.0/settings.ini" <<'EOF_GTK3'
[Settings]
gtk-theme-name=Signalflare
gtk-icon-theme-name=Signalflare
gtk-font-name=Noto Sans 10
gtk-cursor-theme-name=Adwaita
gtk-cursor-theme-size=24
gtk-toolbar-style=GTK_TOOLBAR_BOTH_HORIZ
gtk-toolbar-icon-size=GTK_ICON_SIZE_LARGE_TOOLBAR
gtk-button-images=0
gtk-menu-images=0
gtk-enable-event-sounds=1
gtk-enable-input-feedback-sounds=0
gtk-xft-antialias=1
gtk-xft-hinting=1
gtk-xft-hintstyle=hintslight
gtk-application-prefer-dark-theme=1
EOF_GTK3

  write_file "$HOME/.config/gtk-4.0/settings.ini" <<'EOF_GTK4'
[Settings]
gtk-theme-name=Signalflare
gtk-icon-theme-name=Signalflare
gtk-font-name=Noto Sans 10
gtk-cursor-theme-name=Adwaita
gtk-cursor-theme-size=24
gtk-application-prefer-dark-theme=1
EOF_GTK4

  # GTK2 is kept for old utilities still present in Debian/Parrot.
  write_file "$HOME/.gtkrc-2.0" <<'EOF_GTK2'
gtk-theme-name="Signalflare"
gtk-icon-theme-name="Signalflare"
gtk-font-name="Noto Sans 10"
gtk-cursor-theme-name="Adwaita"
gtk-cursor-theme-size=24
gtk-toolbar-style=GTK_TOOLBAR_BOTH_HORIZ
gtk-menu-images=0
gtk-button-images=0
EOF_GTK2

  write_file "$HOME/.config/xsettingsd/xsettingsd.conf" <<'EOF_XSETTINGS'
Net/ThemeName "Signalflare"
Net/IconThemeName "Signalflare"
Gtk/FontName "Noto Sans 10"
Gtk/MonospaceFontName "JetBrains Mono 10"
Gtk/CursorThemeName "Adwaita"
Gtk/CursorThemeSize 24
Gtk/ToolbarStyle 3
Gtk/ButtonImages 0
Gtk/MenuImages 0
Gtk/EnableAnimations 1
Net/EnableEventSounds 1
Net/EnableInputFeedbackSounds 0
Xft/Antialias 1
Xft/Hinting 1
Xft/HintStyle "hintslight"
Xft/RGBA "rgb"
EOF_XSETTINGS

  if (( DRY_RUN == 0 )) && [[ -n "${DBUS_SESSION_BUS_ADDRESS:-}" ]] && command -v gsettings >/dev/null 2>&1; then
    gsettings set org.gnome.desktop.interface gtk-theme 'Signalflare' >/dev/null 2>&1 || true
    gsettings set org.gnome.desktop.interface icon-theme 'Signalflare' >/dev/null 2>&1 || true
    gsettings set org.gnome.desktop.interface color-scheme 'prefer-dark' >/dev/null 2>&1 || true
    gsettings set org.gnome.desktop.interface font-name 'Noto Sans 10' >/dev/null 2>&1 || true
    gsettings set org.gnome.desktop.interface monospace-font-name 'JetBrains Mono 10' >/dev/null 2>&1 || true
  fi
}

install_kde_qt_theme(){
  local colors="$HOME/.local/share/color-schemes/Signalflare.colors"
  copy_tree "$ROOT/themes/system/Signalflare.colors" "$colors"

  local kvok=0 base_svg='' base_cfg='' kvdir="$HOME/.config/Kvantum/Signalflare"
  if kvantum_plugin_present; then kvok=1; fi

  if (( kvok == 1 )); then
    for candidate in \
      /usr/share/Kvantum/KvFlat/KvFlat.svg \
      /usr/share/themes/KvFlat/Kvantum/KvFlat.svg \
      /usr/share/Kvantum/KvGnomeDark/KvGnomeDark.svg \
      /usr/share/Kvantum/KvArcDark/KvArcDark.svg; do
      if [[ -f "$candidate" ]]; then
        base_svg="$candidate"
        base_cfg="${candidate%.svg}.kvconfig"
        [[ -f "$base_cfg" ]] && break
        base_svg=''; base_cfg=''
      fi
    done
  fi

  if [[ -n "$base_svg" && -n "$base_cfg" ]]; then
    log "Creating Kvantum Signalflare theme from $(basename -- "$base_svg")"
    if (( DRY_RUN == 0 )); then
      backup_once "$kvdir"
      rm -rf "$kvdir"; mkdir -p "$kvdir"
      cp "$base_svg" "$kvdir/Signalflare.svg"
      cp "$base_cfg" "$kvdir/Signalflare.kvconfig"
      cp "$ROOT/themes/system/Signalflare.colors" "$kvdir/Signalflare.colors"
      python3 - "$kvdir/Signalflare.svg" "$kvdir/Signalflare.kvconfig" <<'PY_KV'
from pathlib import Path
import re,sys
# KvFlat and related dark themes are recolored into the common Signalflare palette.
# Matching is intentionally case-insensitive; unrecognized details remain the
# upstream base theme instead of producing an invalid SVG.
mapping = {
 '#3d3d3e':'#111418','#2e2e2e':'#171b22','#383838':'#1d232c',
 '#555555':'#252d38','#626262':'#4b607f','#171717':'#0b0d10',
 '#3c3c3c':'#252d38','#3f67a5':'#f3701e','#2e4c7a':'#4b607f',
 '#3daee9':'#f3701e','#2eb8e6':'#f3701e','#ff6666':'#d75f5f',
 '#a0a0a0':'#9aa4b2','#7ddcff':'#e8d8c9','#f0f0f0':'#e8d8c9',
 '#e6e6e6':'#e8d8c9','#d2d2d2':'#e8d8c9','#737373':'#4b607f',
 '#5f5f5f':'#252d38','#5a5a5a':'#252d38','#505050':'#252d38',
 '#464646':'#1d232c','#282828':'#171b22','#1e1e1e':'#111418',
 '#101010':'#0b0d10'
}
for name in sys.argv[1:]:
    p=Path(name); s=p.read_text(encoding='utf-8')
    for old,new in mapping.items():
        s=re.sub(re.escape(old), new, s, flags=re.I)
    # Kvconfig uses named white/black in several widget text rules.
    if p.suffix == '.kvconfig':
        s=re.sub(r'(?<=color=)white\b', '#e8d8c9', s, flags=re.I)
        s=re.sub(r'(?<=color=)black\b', '#111418', s, flags=re.I)
        # Ensure the main palette is exact even if the upstream base changed.
        replacements={
          'window.color':'#111418','base.color':'#171b22','alt.base.color':'#1d232c',
          'button.color':'#252d38','highlight.color':'#f3701e',
          'inactive.highlight.color':'#4b607f','text.color':'#e8d8c9',
          'window.text.color':'#e8d8c9','button.text.color':'#e8d8c9',
          'disabled.text.color':'#9aa4b2','tooltip.text.color':'#e8d8c9',
          'highlight.text.color':'#111418','link.color':'#f3701e','link.visited.color':'#9aa4b2'
        }
        lines=[]
        for line in s.splitlines():
            key=line.split('=',1)[0].strip() if '=' in line else ''
            if key in replacements: line=f'{key}={replacements[key]}'
            lines.append(line)
        s='\n'.join(lines)+'\n'
    p.write_text(s,encoding='utf-8')
PY_KV
      mkdir -p "$HOME/.config/Kvantum"
      backup_once "$HOME/.config/Kvantum/kvantum.kvconfig"
      cat > "$HOME/.config/Kvantum/kvantum.kvconfig" <<'EOF_KVCFG'
[General]
theme=Signalflare
EOF_KVCFG
    fi
  else
    kvok=0
    warn 'Kvantum plugin/theme base not available. Qt will use Fusion + the Signalflare palette until Kvantum is installed.'
  fi

  local qtstyle='Fusion'
  (( kvok == 1 )) && qtstyle='kvantum'
  local qtcfg
  for qtcfg in qt5ct qt6ct; do
    write_file "$HOME/.config/$qtcfg/$qtcfg.conf" <<EOF_QTCT
[Appearance]
color_scheme_path=$HOME/.config/$qtcfg/colors/Signalflare.conf
custom_palette=true
icon_theme=Signalflare
standard_dialogs=default
style=$qtstyle

[Interface]
dialog_buttons_have_icons=1
double_click_interval=400
menus_have_icons=true
show_shortcuts_in_context_menus=true
stylesheets=

[Troubleshooting]
force_raster_widgets=1
ignored_applications=
EOF_QTCT
    (( DRY_RUN == 0 )) && mkdir -p "$HOME/.config/$qtcfg/colors"
    if (( DRY_RUN == 0 )); then
      backup_once "$HOME/.config/$qtcfg/colors/Signalflare.conf"
      cp "$ROOT/dotfiles/.config/$qtcfg/colors/Signalflare.conf" "$HOME/.config/$qtcfg/colors/Signalflare.conf"
    fi
  done

  # KDE global palette + icons. Keep these as a normal file rather than relying
  # on a running Plasma session; Dolphin reads them outside Plasma too.
  write_file "$HOME/.config/kdeglobals" <<'EOF_KDE'
[General]
ColorScheme=Signalflare
font=Noto Sans,10,-1,5,50,0,0,0,0,0
fixed=JetBrains Mono,10,-1,5,50,0,0,0,0,0

[Icons]
Theme=Signalflare

[KDE]
contrast=4

[Colors:Window]
BackgroundNormal=17,20,24
BackgroundAlternate=23,27,34
ForegroundNormal=232,216,201
ForegroundInactive=154,164,178
ForegroundActive=243,112,30
DecorationFocus=243,112,30
DecorationHover=75,96,127

[Colors:View]
BackgroundNormal=23,27,34
BackgroundAlternate=29,35,44
ForegroundNormal=232,216,201
ForegroundInactive=154,164,178
ForegroundActive=243,112,30
DecorationFocus=243,112,30
DecorationHover=75,96,127

[Colors:Button]
BackgroundNormal=29,35,44
BackgroundAlternate=37,45,56
ForegroundNormal=232,216,201
ForegroundInactive=154,164,178
ForegroundActive=243,112,30
DecorationFocus=243,112,30
DecorationHover=75,96,127

[Colors:Selection]
BackgroundNormal=75,96,127
BackgroundAlternate=75,96,127
ForegroundNormal=232,216,201
ForegroundInactive=232,216,201
ForegroundActive=17,20,24
DecorationFocus=243,112,30
DecorationHover=243,112,30

[Colors:Tooltip]
BackgroundNormal=29,35,44
ForegroundNormal=232,216,201
DecorationFocus=243,112,30
DecorationHover=75,96,127
EOF_KDE

  QT_STYLE_RESULT="$qtstyle"
}

install_session_environment(){
  local qtstyle="$1"
  write_file "$HOME/.config/environment.d/90-signalflare.conf" <<EOF_ENV
GTK_THEME=Signalflare
XCURSOR_THEME=Adwaita
XCURSOR_SIZE=24
QT_STYLE_OVERRIDE=$qtstyle
QT_QUICK_CONTROLS_STYLE=Material
QT_QUICK_CONTROLS_MATERIAL_THEME=Dark
QT_QUICK_CONTROLS_MATERIAL_ACCENT=$ORANGE
QT_QUICK_CONTROLS_MATERIAL_FOREGROUND=$CREAM
QT_QUICK_CONTROLS_MATERIAL_BACKGROUND=$BG
SAL_USE_VCLPLUGIN=gtk3
TERMINAL=alacritty
EOF_ENV

  local xr="$HOME/.xsessionrc"
  if (( DRY_RUN == 0 )); then
    backup_once "$xr"
    python3 - "$xr" "$qtstyle" <<'PY_XSESSION'
from pathlib import Path
import re,sys
p=Path(sys.argv[1]); style=sys.argv[2]
s=p.read_text(encoding='utf-8') if p.exists() else ''
start='# >>> SIGNALFLARE >>>'
end='# <<< SIGNALFLARE <<<'
block=f'''{start}
# Signalflare session environment
export PATH="$HOME/.local/bin:$PATH"
export GTK_THEME=Signalflare
export XCURSOR_THEME=Adwaita
export XCURSOR_SIZE=24
export QT_STYLE_OVERRIDE={style}
export QT_QUICK_CONTROLS_STYLE=Material
export QT_QUICK_CONTROLS_MATERIAL_THEME=Dark
export QT_QUICK_CONTROLS_MATERIAL_ACCENT=#f3701e
export QT_QUICK_CONTROLS_MATERIAL_FOREGROUND=#e8d8c9
export QT_QUICK_CONTROLS_MATERIAL_BACKGROUND=#111418
export SAL_USE_VCLPLUGIN=gtk3
export TERMINAL=alacritty
export _JAVA_OPTIONS="-Dawt.useSystemAAFontSettings=on -Dswing.aatext=true"
{end}'''
pat=re.compile(re.escape(start)+r'.*?'+re.escape(end),re.S)
if pat.search(s): s=pat.sub(block,s)
else: s=s.rstrip()+"\n\n"+block+"\n"
p.write_text(s,encoding='utf-8')
PY_XSESSION
  else
    log "Would patch $xr with GTK/Qt session variables"
  fi
}

merge_json(){
  local source="$1" target="$2"
  (( DRY_RUN == 1 )) && { log "Merge $source -> $target"; return 0; }
  backup_once "$target"
  mkdir -p "$(dirname -- "$target")"
  python3 - "$source" "$target" <<'PY_JSON'
from pathlib import Path
import json,sys
src=Path(sys.argv[1]); dst=Path(sys.argv[2])
new=json.loads(src.read_text(encoding='utf-8'))
old={}
if dst.exists():
    try: old=json.loads(dst.read_text(encoding='utf-8'))
    except Exception: old={}
if not isinstance(old,dict): old={}
if not isinstance(new,dict): raise SystemExit('source JSON must be an object')
old.update(new)
dst.write_text(json.dumps(old,indent=2,ensure_ascii=False)+"\n",encoding='utf-8')
PY_JSON
}

install_vscodium_theme(){
  log 'Enforcing VSCodium palette and file icons (native + Flatpak paths)'
  local ext_src="$ROOT/themes/vscodium/signalflare-suite"
  local settings_src="$ROOT/dotfiles/.config/VSCodium/User/settings.json"
  local key_src="$ROOT/dotfiles/.config/VSCodium/User/keybindings.json"
  local base extbase
  local config_targets=("$HOME/.config/VSCodium/User")
  local ext_targets=("$HOME/.vscode-oss/extensions")
  if command -v flatpak >/dev/null 2>&1 && flatpak info md.obsidian.Obsidian >/dev/null 2>&1; then :; fi
  if [[ -d "$HOME/.var/app/com.vscodium.codium" ]] || { command -v flatpak >/dev/null 2>&1 && flatpak info com.vscodium.codium >/dev/null 2>&1; }; then
    config_targets+=("$HOME/.var/app/com.vscodium.codium/config/VSCodium/User")
    ext_targets+=("$HOME/.var/app/com.vscodium.codium/.vscode-oss/extensions")
  fi
  for base in "${config_targets[@]}"; do
    merge_json "$settings_src" "$base/settings.json"
    if (( DRY_RUN == 0 )); then
      backup_once "$base/keybindings.json"
      mkdir -p "$base"; cp "$key_src" "$base/keybindings.json"
    fi
  done
  for extbase in "${ext_targets[@]}"; do
    canonical="$extbase/v1rtu3x.signalflare-suite"
    copy_tree "$ext_src" "$canonical"
    if (( DRY_RUN == 0 )); then
      shopt -s nullglob
      for legacy in "$extbase"/v1rtu3x.signalflare-suite-*; do
        [[ "$legacy" == "$canonical" ]] && continue
        backup_once "$legacy"
        rm -rf -- "$legacy"
      done
      shopt -u nullglob
    fi
  done
}

install_obsidian_vault(){
  local vault="$1" theme_src="$ROOT/themes/obsidian/Signalflare"
  [[ -d "$vault" ]] || { warn "Skipping missing Obsidian vault: $vault"; return 0; }
  [[ -d "$vault/.obsidian" ]] || { warn "Not an Obsidian vault (no .obsidian): $vault"; return 0; }
  local dest="$vault/.obsidian/themes/Signalflare" appearance="$vault/.obsidian/appearance.json"
  copy_tree "$theme_src" "$dest"
  if (( DRY_RUN == 0 )); then
    backup_once "$appearance"
    python3 - "$appearance" <<'PY_OBS'
from pathlib import Path
import json,sys
p=Path(sys.argv[1]); data={}
if p.exists():
    try: data=json.loads(p.read_text(encoding='utf-8'))
    except Exception: data={}
if not isinstance(data,dict): data={}
data['cssTheme']='Signalflare'
# Preserve all other appearance settings. The theme itself defines both light
# and dark selectors so the palette remains consistent regardless of base mode.
p.write_text(json.dumps(data,indent=2,ensure_ascii=False)+"\n",encoding='utf-8')
PY_OBS
  fi
  log "Obsidian theme activated for: $vault"
}

discover_obsidian_vaults(){
  python3 - "${EXPLICIT_VAULTS[@]}" <<'PY_DISCOVER'
from pathlib import Path
import json,os,sys
home=Path.home()
found=[]
def add(p):
    try: p=Path(p).expanduser().resolve()
    except Exception: return
    if (p/'.obsidian').is_dir() and p not in found: found.append(p)
for arg in sys.argv[1:]: add(arg)
for cfg in [home/'.config/obsidian/obsidian.json', home/'.var/app/md.obsidian.Obsidian/config/obsidian/obsidian.json']:
    if not cfg.exists(): continue
    try: data=json.loads(cfg.read_text(encoding='utf-8'))
    except Exception: continue
    vaults=data.get('vaults',{}) if isinstance(data,dict) else {}
    if isinstance(vaults,dict):
        for v in vaults.values():
            if isinstance(v,dict) and v.get('path'): add(v['path'])
for root in [home/'Documents', home/'Notes', home/'Obsidian', home/'Vaults']:
    if not root.is_dir(): continue
    root_depth=len(root.parts)
    for cur,dirs,files in os.walk(root):
        p=Path(cur)
        if len(p.parts)-root_depth>4:
            dirs[:] = []
            continue
        if '.obsidian' in dirs:
            add(p); dirs.remove('.obsidian')
for p in found: print(p)
PY_DISCOVER
}

install_obsidian_theme(){
  local found=0 vault
  while IFS= read -r vault; do
    [[ -n "$vault" ]] || continue
    found=1; install_obsidian_vault "$vault"
  done < <(discover_obsidian_vaults)
  (( found == 1 )) || warn 'No Obsidian vault was discovered. Re-run with --obsidian-vault /path/to/vault.'
}

patch_vesktop(){
  local css="$ROOT/themes/vesktop/Signalflare.css" base settings
  for base in "$HOME/.config/vesktop" "$HOME/.var/app/dev.vencord.Vesktop/config/vesktop"; do
    [[ "$base" == "$HOME/.config/vesktop" || -d "$(dirname -- "$base")" ]] || continue
    copy_tree "$css" "$base/settings/quickCss.css"
    settings="$base/settings/settings.json"
    if (( DRY_RUN == 0 )); then
      backup_once "$settings"; mkdir -p "$(dirname -- "$settings")"
      python3 - "$settings" <<'PY_VES'
from pathlib import Path
import json,sys
p=Path(sys.argv[1]); data={}
if p.exists():
    try: data=json.loads(p.read_text(encoding='utf-8'))
    except Exception: data={}
if not isinstance(data,dict): data={}
data['useQuickCss']=True
p.write_text(json.dumps(data,indent=2,sort_keys=True)+"\n",encoding='utf-8')
PY_VES
    fi
  done
}

patch_brave(){
  copy_tree "$ROOT/themes/brave/signalflare" "$HOME/.local/share/signalflare/brave-theme"
  # Install the updated wrapper which always starts Brave in dark mode and loads
  # the bundled Chromium theme extension.
  copy_tree "$ROOT/bin/signalflare-brave" "$HOME/.local/bin/signalflare-brave"
  (( DRY_RUN == 0 )) && chmod +x "$HOME/.local/bin/signalflare-brave"
  local desktop="$HOME/.local/share/applications/brave-browser.desktop"
  write_file "$desktop" <<EOF_BRAVE
[Desktop Entry]
Type=Application
Name=Brave Browser — Signalflare
Comment=Brave with Signalflare colors
Exec=$HOME/.local/bin/signalflare-brave %U
Icon=brave-browser
Terminal=false
Categories=Network;WebBrowser;
MimeType=text/html;x-scheme-handler/http;x-scheme-handler/https;
StartupNotify=true
EOF_BRAVE
}

override_native_qt_desktops(){
  local wrapper="$HOME/.local/bin/signalflare-qt-run" src name dst
  copy_tree "$ROOT/bin/signalflare-qt-run" "$wrapper"
  (( DRY_RUN == 0 )) && chmod +x "$wrapper"
  local ids=(
    org.kde.dolphin.desktop
    org.kde.okular.desktop
    org.keepassxc.KeePassXC.desktop
    org.wireshark.Wireshark.desktop
    org.videolan.VLC.desktop
    org.qbittorrent.qBittorrent.desktop
    qbittorrent.desktop
    vlc.desktop
  )
  for name in "${ids[@]}"; do
    src=''
    for candidate in "/usr/share/applications/$name" "/usr/local/share/applications/$name"; do
      [[ -f "$candidate" ]] && { src="$candidate"; break; }
    done
    [[ -n "$src" ]] || continue
    dst="$HOME/.local/share/applications/$name"
    log "Wrap native Qt launcher: $name"
    (( DRY_RUN == 1 )) && continue
    backup_once "$dst"
    mkdir -p "$(dirname -- "$dst")"
    python3 - "$src" "$dst" "$wrapper" <<'PY_DESKTOP'
from pathlib import Path
import sys
src,dst,wrapper=map(Path,sys.argv[1:])
lines=[]
for line in src.read_text(encoding='utf-8',errors='replace').splitlines():
    if line.startswith('Exec='):
        cmd=line[5:]
        if 'signalflare-qt-run' not in cmd:
            line=f'Exec={wrapper} {cmd}'
    lines.append(line)
dst.write_text('\n'.join(lines)+'\n',encoding='utf-8')
PY_DESKTOP
  done
}

patch_daily_app_launchers(){
  # Local desktop IDs override distribution launchers only for the apps where a
  # wrapper is needed to enforce an Electron/Chromium theme. Native GTK/Qt apps
  # inherit the global toolkit configuration directly.
  write_file "$HOME/.local/share/applications/codium.desktop" <<EOF_CODIUM
[Desktop Entry]
Type=Application
Name=VSCodium — Signalflare
Exec=codium %F
Icon=codium
Terminal=false
Categories=Development;IDE;
StartupNotify=true
MimeType=text/plain;inode/directory;
EOF_CODIUM
  if [[ -x "$HOME/.local/bin/signalflare-open-obsidian" || -x "$ROOT/bin/signalflare-open-obsidian" ]]; then
    (( DRY_RUN == 0 )) && { mkdir -p "$HOME/.local/bin"; cp "$ROOT/bin/signalflare-open-obsidian" "$HOME/.local/bin/signalflare-open-obsidian"; chmod +x "$HOME/.local/bin/signalflare-open-obsidian"; }
    write_file "$HOME/.local/share/applications/md.obsidian.Obsidian.desktop" <<EOF_OBSDESK
[Desktop Entry]
Type=Application
Name=Obsidian — Signalflare
Exec=$HOME/.local/bin/signalflare-open-obsidian %U
Icon=obsidian
Terminal=false
Categories=Office;Utility;
StartupNotify=true
MimeType=x-scheme-handler/obsidian;
EOF_OBSDESK
  fi
}

apply_flatpak_overrides(){
  command -v flatpak >/dev/null 2>&1 || return 0
  (( DRY_RUN == 1 )) && { log 'Would apply user Flatpak GTK/theme filesystem overrides'; return 0; }
  log 'Applying user Flatpak GTK/theme overrides'
  flatpak override --user \
    --filesystem=xdg-data/themes:ro \
    --filesystem=xdg-data/icons:ro \
    --env=GTK_THEME=Signalflare \
    --env=QT_QUICK_CONTROLS_STYLE=Material \
    --env=QT_QUICK_CONTROLS_MATERIAL_THEME=Dark \
    --env=QT_QUICK_CONTROLS_MATERIAL_ACCENT="$ORANGE" \
    --env=QT_QUICK_CONTROLS_MATERIAL_FOREGROUND="$CREAM" \
    --env=QT_QUICK_CONTROLS_MATERIAL_BACKGROUND="$BG" >/dev/null 2>&1 || warn 'Some Flatpak overrides could not be applied.'
}

refresh_session(){
  (( DRY_RUN == 1 )) && return 0
  if command -v update-desktop-database >/dev/null 2>&1; then update-desktop-database "$HOME/.local/share/applications" >/dev/null 2>&1 || true; fi
  command -v kbuildsycoca6 >/dev/null 2>&1 && kbuildsycoca6 --noincremental >/dev/null 2>&1 || true
  command -v kbuildsycoca5 >/dev/null 2>&1 && kbuildsycoca5 --noincremental >/dev/null 2>&1 || true
  if command -v dbus-update-activation-environment >/dev/null 2>&1 && [[ -n "${DBUS_SESSION_BUS_ADDRESS:-}" ]]; then
    dbus-update-activation-environment --systemd GTK_THEME QT_STYLE_OVERRIDE QT_QUICK_CONTROLS_STYLE XDG_DATA_DIRS >/dev/null 2>&1 || true
  fi
  if pgrep -x xsettingsd >/dev/null 2>&1; then pkill -x xsettingsd >/dev/null 2>&1 || true; sleep 0.2; fi
  if command -v xsettingsd >/dev/null 2>&1 && [[ -n "${DISPLAY:-}" ]]; then nohup xsettingsd >/dev/null 2>&1 & disown || true; fi
}

audit(){
  local ok=0 bad=0 check
  printf '\nSignalflare GUI theme audit\n============================\n'
  check(){ local label="$1" condition="$2"; if eval "$condition"; then printf '[ OK ] %s\n' "$label"; ((ok+=1)); else printf '[MISS] %s\n' "$label"; ((bad+=1)); fi; }
  check 'XDG icon theme installed' '[[ -f "$HOME/.local/share/icons/Signalflare/index.theme" ]]'
  check 'GTK3 selects Signalflare' 'grep -q "gtk-theme-name=Signalflare" "$HOME/.config/gtk-3.0/settings.ini" 2>/dev/null'
  check 'GTK4 selects Signalflare' 'grep -q "gtk-theme-name=Signalflare" "$HOME/.config/gtk-4.0/settings.ini" 2>/dev/null'
  check 'KDE selects Signalflare colors' 'grep -q "ColorScheme=Signalflare" "$HOME/.config/kdeglobals" 2>/dev/null'
  check 'KDE selects Signalflare icons' 'grep -q "Theme=Signalflare" "$HOME/.config/kdeglobals" 2>/dev/null'
  check 'Qt5 selects Signalflare icons' 'grep -q "icon_theme=Signalflare" "$HOME/.config/qt5ct/qt5ct.conf" 2>/dev/null'
  check 'Qt6 selects Signalflare icons' 'grep -q "icon_theme=Signalflare" "$HOME/.config/qt6ct/qt6ct.conf" 2>/dev/null'
  check 'VSCodium selects Signalflare' 'grep -q "Signalflare" "$HOME/.config/VSCodium/User/settings.json" 2>/dev/null'
  check 'VSCodium file icons selected' 'grep -q "signalflare-icons" "$HOME/.config/VSCodium/User/settings.json" 2>/dev/null'
  if kvantum_plugin_present; then check 'Kvantum Signalflare theme installed' '[[ -f "$HOME/.config/Kvantum/Signalflare/Signalflare.kvconfig" ]]'; fi
  local vaults=0 v
  while IFS= read -r v; do [[ -n "$v" ]] || continue; ((vaults+=1)); check "Obsidian theme: $v" '[[ -f "$v/.obsidian/themes/Signalflare/theme.css" ]]'; done < <(discover_obsidian_vaults)
  (( vaults > 0 )) || printf '[INFO] No Obsidian vault detected for audit.\n'
  printf '\nResult: %d OK, %d missing\n' "$ok" "$bad"
  (( bad == 0 ))
}

if (( AUDIT_ONLY == 1 )); then audit; exit $?; fi

install_dependencies
install_icons
install_gtk_theme
install_kde_qt_theme
[[ "$QT_STYLE_RESULT" == kvantum || "$QT_STYLE_RESULT" == Fusion ]] || QT_STYLE_RESULT=Fusion
install_session_environment "$QT_STYLE_RESULT"
export GTK_THEME=Signalflare
export QT_STYLE_OVERRIDE="$QT_STYLE_RESULT"
export QT_QUICK_CONTROLS_STYLE=Material
export QT_QUICK_CONTROLS_MATERIAL_THEME=Dark
export QT_QUICK_CONTROLS_MATERIAL_ACCENT="$ORANGE"
export QT_QUICK_CONTROLS_MATERIAL_FOREGROUND="$CREAM"
export QT_QUICK_CONTROLS_MATERIAL_BACKGROUND="$BG"
install_vscodium_theme
install_obsidian_theme
patch_vesktop
patch_brave
override_native_qt_desktops
patch_daily_app_launchers
apply_flatpak_overrides
refresh_session

if (( DRY_RUN == 0 )); then
  printf '\n'
  audit || true
  printf '\n[INFO] GUI theme enforcement complete.\n'
  printf '[INFO] Backup: %s\n' "$BACKUP"
  printf '[INFO] IMPORTANT: log out of i3 and log back in before judging Qt/GTK coverage.\n'
  printf '[INFO] Dolphin/Okular/other native Qt apps will use the Qt/Kvantum/KDE layer.\n'
  printf '[INFO] GTK applications will use the Signalflare GTK + XSettings layer.\n'
  printf '[INFO] Signal intentionally remains supported-dark-theme only; no app archive is modified.\n'
else
  log 'Dry run complete.'
fi
