#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

printf '[validate] shell syntax\n'
while IFS= read -r -d '' f; do
  case "$(head -n 1 "$f" 2>/dev/null || true)" in
    *bash*|*'/sh'*) bash -n "$f" ;;
  esac
done < <(find . -type f \( -name '*.sh' -o -path './bin/signalflare-*' \) -print0)

printf '[validate] python syntax\n'
python3 -m py_compile \
  dotfiles/.config/polybar/scripts/health.py \
  dotfiles/.config/polybar/scripts/media-rich.py \
  bin/signalflare-control-center
rm -rf dotfiles/.config/polybar/scripts/__pycache__ bin/__pycache__

printf '[validate] JSON / TOML / plist XML\n'
python3 - <<'PYJSON'
from pathlib import Path
import json, plistlib, tomllib
root=Path('.')
json_files=[
 root/'dotfiles/.config/VSCodium/User/settings.json',
 root/'dotfiles/.config/VSCodium/User/keybindings.json',
 root/'themes/vscodium/signalflare-suite/package.json',
 root/'themes/vscodium/signalflare-suite/themes/signalflare-color-theme.json',
 root/'themes/vscodium/signalflare-suite/fileicons/signalflare-icon-theme.json',
 root/'themes/brave/signalflare/manifest.json',
 root/'themes/obsidian/Signalflare/manifest.json',
]
for p in json_files: json.loads(p.read_text(encoding='utf-8'))
for p in [
 root/'dotfiles/.config/alacritty/alacritty.toml',
 root/'dotfiles/.config/starship.toml',
 root/'dotfiles/.config/helix/config.toml',
 root/'dotfiles/.config/helix/themes/signalflare.toml',
 root/'dotfiles/.config/yazi/yazi.toml',
 root/'dotfiles/.config/yazi/theme.toml',
]:
 with p.open('rb') as fh: tomllib.load(fh)
with (root/'dotfiles/.config/bat/themes/Signalflare.tmTheme').open('rb') as fh: plistlib.load(fh)
PYJSON

printf '[validate] SVG/XML\n'
python3 - <<'PYXML'
from pathlib import Path
import xml.etree.ElementTree as ET
for p in Path('icons/Signalflare').rglob('*.svg'): ET.parse(p)
for p in Path('themes/vscodium/signalflare-suite/fileicons/images').glob('*.svg'): ET.parse(p)
ET.parse('assets/wallpapers/signalflare.svg')
PYXML

printf '[validate] GUI enforcement assets\n'
python3 - <<'PYGUI'
from pathlib import Path
import json
root=Path('.')
assert (root/'enforce-gui-theme.sh').is_file()
assert (root/'themes/system/Signalflare.colors').is_file()
assert (root/'themes/system/gtk-3.0-overrides.css').is_file()
assert (root/'themes/system/gtk-4.0-overrides.css').is_file()
assert (root/'themes/obsidian/Signalflare/theme.css').is_file()
settings=json.loads((root/'dotfiles/.config/VSCodium/User/settings.json').read_text())
assert settings['workbench.colorTheme']=='Signalflare'
assert settings['workbench.iconTheme']=='signalflare-icons'
assert 'workbench.colorCustomizations' in settings
index=(root/'icons/Signalflare/index.theme').read_text()
assert 'Papirus-Dark' in index and 'breeze-dark' in index
for icon in ['org.kde.dolphin.svg','dolphin.svg','org.kde.okular.svg','keepassxc.svg']:
    assert (root/'icons/Signalflare/scalable/apps'/icon).is_file(), icon
PYGUI

printf '[validate] responsive Polybar structure\n'
python3 - <<'PYPOLY'
from pathlib import Path
import re
s=Path('dotfiles/.config/polybar/config.ini').read_text(encoding='utf-8')
sections=set(re.findall(r'^\[([^]]+)\]$',s,re.M))
for bar in ('bar/top-wide','bar/top-compact','bar/top-narrow'):
 if bar not in sections: raise SystemExit(f'missing responsive bar section: {bar}')
for line in re.findall(r'^modules-(?:left|center|right)\s*=\s*(.*)$',s,re.M):
 for name in line.split():
  if f'module/{name}' not in sections: raise SystemExit(f'bar references missing module: {name}')
PYPOLY

printf '[validate] responsive widget smoke tests\n'
for profile in wide compact narrow; do
  python3 dotfiles/.config/polybar/scripts/health.py cpu "$profile" >/dev/null
  python3 dotfiles/.config/polybar/scripts/health.py memory "$profile" >/dev/null
  python3 dotfiles/.config/polybar/scripts/health.py network "$profile" >/dev/null
  python3 dotfiles/.config/polybar/scripts/health.py battery "$profile" >/dev/null
  python3 dotfiles/.config/polybar/scripts/media-rich.py "$profile" >/dev/null
done
python3 dotfiles/.config/polybar/scripts/health.py summary narrow >/dev/null

printf '[validate] i3 duplicate key bindings\n'
python3 - <<'PYI3'
from pathlib import Path
from collections import Counter
keys=[]
for raw in Path('dotfiles/.config/i3/config').read_text(encoding='utf-8').splitlines():
 s=raw.strip()
 if s.startswith('bindsym '):
  parts=s.split(); i=1
  while i < len(parts) and parts[i].startswith('--'): i+=1
  if i < len(parts): keys.append(parts[i])
dup=[k for k,n in Counter(keys).items() if n>1]
if dup: raise SystemExit('duplicate i3 bindsym chords: '+', '.join(dup))
PYI3

printf '[validate] generated artifacts / secret-like files\n'
if find . -type f \( -name '*.pyc' -o -name '.DS_Store' -o -name '*.pcap' -o -name '*.pcapng' -o -name '*.key' -o -name '*.pem' \) -print -quit | grep -q .; then
  echo '[ERROR] generated/private artifact detected' >&2
  find . -type f \( -name '*.pyc' -o -name '.DS_Store' -o -name '*.pcap' -o -name '*.pcapng' -o -name '*.key' -o -name '*.pem' \) -print >&2
  exit 1
fi

printf '[validate] no live browser/chat profile state\n'
for bad in \
  './dotfiles/.config/Signal' \
  './dotfiles/.config/signal-desktop' \
  './dotfiles/.config/BraveSoftware' \
  './dotfiles/.config/discord' \
  './dotfiles/.config/vesktop/sessionData'; do
  [[ ! -e "$bad" ]] || { printf '[ERROR] live application state must not be versioned: %s\n' "$bad" >&2; exit 1; }
done

printf '[validate] OK\n'
