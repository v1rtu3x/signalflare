<div align="center">

# ⚡ SIGNALFLARE

**A minimal Parrot OS + i3 workstation rice for coding, research and daily driving.**

Charcoal surfaces · cream text · slate structure · orange focus.

<img src="assets/preview.png" alt="Signalflare desktop" width="100%">

</div>

> The included screenshot is the current desktop. For the GitHub front page, replace `assets/preview.png` later with one clean 16:9 screenshot showing the bar plus 2–4 themed apps (for example Dolphin, VSCodium, Obsidian and Alacritty). One screenshot is enough.

## Palette

| Role | Color |
|---|---|
| Background | `#111418` |
| Raised surface | `#171b22` / `#1d232c` |
| Foreground | `#e8d8c9` |
| Slate accent | `#4b607f` |
| Active accent | `#f3701e` |
| Muted | `#9aa4b2` |

## Install

Run the repository as your normal desktop user, **not as root**.

```bash
git clone https://github.com/v1rtu3x/signalflare.git
cd signalflare

./scripts/validate.sh
./setup.sh --install-all
```

Include the optional cybersecurity package list:

```bash
./setup.sh --install-all --security
```

Already have the applications and only want the rice/theme:

```bash
./setup.sh --themes-only
```

Re-enforce GUI colors and icons without changing the bar layout:

```bash
./setup.sh --enforce-gui
```

Then **log out and back into i3** so GTK/Qt/Electron applications inherit the new session environment.

## Where the palette is enforced

| Layer | Enforcement | Shared by |
|---|---|---|
| i3 desktop | native configs | i3, Polybar, Rofi, Picom, Dunst, Alacritty |
| GTK | GTK 2/3/4 CSS + XSettings + GSettings | Thunar and most GTK applications |
| Qt / KDE | Kvantum + `qt5ct` + `qt6ct` + `kdeglobals` | Dolphin, Okular, KeePassXC, Wireshark, VLC, qBittorrent and other Qt apps |
| Icons | `Signalflare` XDG icon overlay → Papirus/Breeze fallback | launchers, Dolphin, GTK/Qt applications |
| VSCodium | dedicated color theme + file-icon theme + workbench overrides | VSCodium |
| Obsidian | vault theme + CSS snippet | Obsidian |
| Brave | Chromium theme extension + dark launcher | Brave |
| Discord | Vesktop/Vencord QuickCSS | Vesktop / Discord |
| Signal | supported dark mode + palette-matched chat color helper | Signal Desktop |
| TUI stack | per-application configs | Neovim, Helix, Zellij, Yazi, btop, Zathura, Sioyek, ncmpcpp, Cava, mpv, Starship, bat, Lazygit |
| Graphics | PhotoGIMP layout + Signalflare overlay | GIMP / PhotoGIMP |

Signalflare does not modify private browser/chat profiles, credentials, cookies, vault contents or research data.

## Daily stack

**Code** — VSCodium, Neovim, Helix, Zellij, Git, Lazygit, Starship, fzf, ripgrep, bat, zoxide  
**Files** — Dolphin, Thunar, Yazi  
**Knowledge** — Obsidian, Zotero, Sioyek, Zathura, OCRmyPDF, Tesseract, Pandoc  
**Music** — MPD, ncmpcpp, Cava, mpv, Playerctl  
**Web / chat** — Brave, Vesktop/Discord, Signal  
**System** — btop, ncdu, duf, NetworkManager, pavucontrol  
**Graphics** — GIMP + optional PhotoGIMP layout

## Controls

```bash
# Reapply only the responsive bar
./setup.sh --bar-only

# Reapply GUI theme/icons
./setup.sh --enforce-gui

# Inspect theme enforcement
./enforce-gui-theme.sh --audit

# Save approved live config changes back into the repo
./snapshot.sh

# Restore the last full dotfiles backup
./restore.sh

# Restore the last GUI-theme backup
./scripts/restore-gui-theme.sh

# Validate before committing
./scripts/validate.sh
```

Backups are written under:

```text
~/.local/state/signalflare/
```

## Repository

```text
signalflare/
├── setup.sh                 # main entrypoint
├── install.sh               # config/theme deployment
├── bootstrap.sh             # package bootstrap
├── enforce-gui-theme.sh     # GTK / Qt / KDE / app theme enforcement
├── restore.sh               # restore dotfile backup
├── snapshot.sh              # copy safe live config back into the repo
├── dotfiles/                # i3 + application configs
├── themes/                  # VSCodium, Obsidian, Brave, Vesktop, GIMP, system
├── icons/Signalflare/       # XDG icon overlay
├── bin/                     # small desktop/workflow helpers
├── applications/            # themed desktop launchers
├── packages/                # package/extension lists
├── assets/                  # wallpaper + README screenshot
└── scripts/                 # validation and optional installers
```

## Notes

- The responsive Polybar automatically chooses wide, compact or narrow layouts by monitor width.
- `Signalflare` icons fall back to Papirus/Breeze so applications without custom icons still look coherent.
- Signal is intentionally themed only through supported appearance/chat-color controls.
- PhotoGIMP is optional; if GIMP has not created its profile yet, launch GIMP once, close it, then run `./scripts/install-photogimp.sh`.
- Review `git diff` after `./snapshot.sh` before committing anything public.

## License

MIT
