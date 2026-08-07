#!/usr/bin/env bash
set -Eeuo pipefail
config="${1:-$HOME/.config/polybar/config.ini}"
[[ -f "$config" ]] || exit 0
command -v polybar >/dev/null 2>&1 || exit 0
version="$(polybar --version 2>/dev/null | grep -oE '[0-9]+\.[0-9]+([.][0-9]+)?' | head -n 1 || true)"
[[ -n "$version" ]] || exit 0
python3 - "$config" "$version" <<'PYTRAY'
from pathlib import Path
import re,sys
p=Path(sys.argv[1]); version=sys.argv[2]; s=p.read_text(encoding='utf-8')
def vt(x):
    parts=[int(i) for i in x.split('.')[:3]]
    return tuple(parts+[0]*(3-len(parts)))
modern=vt(version)>=vt('3.7')
# Normalize generated tray state first.
s=re.sub(r'\n\[module/tray\]\n(?:.*\n)*?(?=\n\[)', '\n', s)
s=re.sub(r'(?m)^tray-(?:position|padding|background)\s*=.*\n?', '', s)
s=re.sub(r'(?m)^(modules-right\s*=.*?)(?:\s+tray)(\s*)$', r'\1\2', s)
start=s.find('[bar/top-wide]')
if start!=-1:
    nxt=s.find('\n[',start+1); end=len(s) if nxt==-1 else nxt
    section=s[start:end]
    if modern:
        def add_tray(m):
            words=m.group(2).split()
            if 'tray' not in words: words.append('tray')
            return m.group(1)+' '.join(words)
        section=re.sub(r'(?m)^(modules-right\s*=\s*)(.*)$',add_tray,section,count=1)
    else:
        keys='tray-position = right\ntray-padding = 2\ntray-background = ${colors.background}\n'
        first_nl=section.find('\n')
        section=section[:first_nl+1]+keys+section[first_nl+1:]
    s=s[:start]+section+s[end:]
if modern:
    block='\n[module/tray]\ntype = internal/tray\ntray-padding = 2\nformat-margin = 0\n'
    pos=s.find('\n[settings]')
    s=s[:pos]+block+s[pos:] if pos!=-1 else s+block
p.write_text(s,encoding='utf-8')
PYTRAY
