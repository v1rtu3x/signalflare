#!/usr/bin/env bash
# Copy only explicitly approved, non-secret configuration files back into this repo.
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
copy_dir(){ local name="$1"; [[ -d "$HOME/.config/$name" ]] || return 0; rm -rf "$ROOT/dotfiles/.config/$name"; mkdir -p "$ROOT/dotfiles/.config"; cp -a "$HOME/.config/$name" "$ROOT/dotfiles/.config/$name"; }
copy_file(){ local rel="$1"; [[ -f "$HOME/.config/$rel" ]] || return 0; mkdir -p "$(dirname "$ROOT/dotfiles/.config/$rel")"; cp -a "$HOME/.config/$rel" "$ROOT/dotfiles/.config/$rel"; }
for d in i3 polybar rofi picom dunst alacritty gtk-3.0 gtk-4.0 qt5ct qt6ct xsettingsd zellij yazi zathura sioyek ncmpcpp mpd mpDris2 cava btop mpv helix nvim bat lazygit signalflare git; do copy_dir "$d"; done
copy_file starship.toml
copy_file kdeglobals
copy_file environment.d/90-signalflare.conf
# VSCodium: snapshot settings/keybindings only; never application storage, tokens, history or caches.
copy_file VSCodium/User/settings.json
copy_file VSCodium/User/keybindings.json

# App-specific theme snapshots: theme source only, never account/profile state.
if [[ -f "$HOME/.config/vesktop/settings/quickCss.css" ]]; then
  cp -a "$HOME/.config/vesktop/settings/quickCss.css" "$ROOT/themes/vesktop/Signalflare.css"
fi
for f in .Xresources .xsessionrc .gtkrc-2.0; do [[ -f "$HOME/$f" ]] && cp -a "$HOME/$f" "$ROOT/dotfiles/$f"; done
while IFS= read -r -d '' f; do cp -a "$f" "$ROOT/bin/$(basename "$f")"; done < <(find "$HOME/.local/bin" -maxdepth 1 -type f -name 'signalflare-*' -print0 2>/dev/null)
# Make absolute home paths portable again.
grep -RIlF "$HOME" "$ROOT/dotfiles" "$ROOT/bin" 2>/dev/null | while IFS= read -r f; do sed -i "s#$HOME#__HOME__#g" "$f"; done
printf 'Snapshot updated. Review before committing:\n  cd %q && git diff -- .\n' "$ROOT"
