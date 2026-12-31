# ArfShell

A modular **Hyprland + Quickshell** desktop environment featuring dynamic **Matugen** theming, custom desktop widgets, a clean frosted bar, and an automated installer for **Arch-based distributions**.

## Features

* **Custom Quickshell Interface** — Modular QML shell including a top bar, control center, notification history panel, power menu, calendar popup, network page, and settings panel.
* **Desktop Widgets** — Toggleable Clock, Notes, Media popup, and Desktop widgets with clean default state files.
* **Dynamic Theming** — Automatic color palette generation powered by **Matugen** across Hyprland, Kitty, Rofi, and Hyprlock.
* **Helper Scripts** — Ready-to-use scripts in `~/.local/bin` for wallpaper-based theming and lockscreen color syncing (`skwd-matugen.sh`, `sync-hyprlock-colors.fish`, `sync-hyprlock-colors.py`, `wallpaper-theme.sh`).
* **Safe Automated Installer** — `install.sh` checks dependencies, creates timestamped `.bak` backups of existing configs before replacing them, and reloads Quickshell automatically.

## Included Configs

| Path | Description |
| :--- | :--- |
| `.config/hypr` | Hyprland window manager configuration |
| `.config/quickshell` | Custom Quickshell QML modules and default settings |
| `.config/matugen` | Matugen dynamic color templates |
| `.config/kitty` | Kitty terminal configuration |
| `.config/rofi` | Rofi application launcher configuration |
| `.config/fastfetch` | Fastfetch system info configuration |
| `.local/bin` | Theme and wallpaper sync utility scripts |

## Dependencies

* **Core:** `hyprland`, `quickshell`
* **Optional (Recommended):** `hyprlock`, `matugen`, `kitty`, `fastfetch`, `rofi`

> **Note:** On Arch-based distros (Arch, CachyOS, EndeavourOS, etc.), `install.sh` uses `pacman` and falls back to `paru` or `yay` if needed for AUR packages.

## Installation

1. **Clone the repository:**
   ```bash
   git clone https://github.com/Arafat999x/ArfShell.git
   cd ArfShell
2. **Run the installer:**
   ```bash
   chmod +x install.sh
   bash install.sh
3. **If you already have all dependencies installed and want to skip package checks:**
   ```bash
   bash install.sh --no-deps  
