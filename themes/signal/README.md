# Signal — Signalflare

Signal Desktop does not expose a supported arbitrary CSS theme interface. This repository therefore does **not** patch `app.asar` or Signal's application files.

The installer does three safe things:

1. enables the desktop dark preference so Signal can follow the system appearance;
2. installs a Signalflare launcher/icon;
3. provides the target chat colors below for Signal's supported custom chat-color controls.

Suggested Signal appearance:

- Theme: **System** or **Dark**
- Sent-message color: `#f3701e`
- Alternate sent-message color: `#4b607f`
- Text / surrounding desktop palette: `#e8d8c9` on `#111418`

Run `signalflare-signal-theme` to open Signal and print the settings walkthrough.
