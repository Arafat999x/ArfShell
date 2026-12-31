<div align="center">

# ✨ ArfShell

**A modular Hyprland + Quickshell rice with dynamic Matugen theming**

[![YouTube](https://img.shields.io/badge/YouTube-Watch_Showcase-FF0000?style=for-the-badge&logo=youtube&logoColor=white)](https://youtu.be/2rLAM56wW9M)
[![Discord](https://img.shields.io/badge/Discord-Join_Server-5865F2?style=for-the-badge&logo=discord&logoColor=white)](https://discord.gg/JzGk5kUMDZ)
[![License](https://img.shields.io/badge/License-MIT-green?style=for-the-badge)](LICENSE)

</div>

---

## 🎬 Video Showcase

<div align="center">

[![Watch the ArfShell showcase](https://img.youtube.com/vi/2rLAM56wW9M/hqdefault.jpg)](https://youtu.be/2rLAM56wW9M)

*Click the thumbnail to watch on YouTube*

</div>

## 📸 Screenshots

| Desktop & Widgets | Wallpaper Picker |
| :---: | :---: |
| ![Desktop with clock, notes and system widgets](Screenshots/2026-12-31-170058_hyprshot.png) | ![Wallpaper picker](Screenshots/2026-12-31-170156_hyprshot.png) |
| **Shell Settings** | **Terminals & Tiling** |
| ![Shell settings panel](Screenshots/2026-12-31-170215_hyprshot.png) | ![Tiled terminals with fastfetch and cava](Screenshots/2026-12-31-170927_hyprshot.png) |

## 🚀 Features

- **Custom Quickshell interface:** top bar, control center, notification panel, power menu, calendar, network page and settings panel.
- **Desktop widgets:** clock, notes and system monitor, plus a media popup.
- **Dynamic theming:** Matugen builds the color palette from your wallpaper.
- **Flexible bar:** place it on the top, bottom, left or right, with Frosted, Balanced or Solid styles.
- **Automated installer:** backs up your existing configs before copying the new ones.

## 📦 Installation

> Made for Arch-based distros (Arch, CachyOS, EndeavourOS). The config is written in Lua, so you need a recent Hyprland version with Lua config support.

```bash
git clone https://github.com/Arafat999x/ArfShell.git
cd ArfShell
bash install.sh
```

If you already have the dependencies:

```bash
bash install.sh --no-deps
```

Your old config folders are saved next to the originals as `<folder>.bak.<date_time>` inside `~/.config`.

The installer also sets up the `skwd-wall-v2` wallpaper picker and the Nerd Fonts. The AUR packages need `paru` or `yay`.

Put your wallpapers in `~/Pictures/Wallpapers`.

## ⌨️ Keybindings

Configured in `.config/hypr/hyprland.lua`. `SUPER` (Windows key) is the main modifier.

### Apps & Tools

| Action | Shortcut | Notes |
| :--- | :--- | :--- |
| Terminal | `SUPER + T` | Kitty |
| App Launcher | `SUPER + SPACE` | Fuzzel |
| File Manager | `SUPER + E` | Dolphin |
| Wallpaper & Theme | `SUPER + R` | Runs `~/.local/bin/skwd-matugen.sh` |
| Clipboard History | `SUPER + V` | `cliphist` + `rofi`, supports images and clearing |
| Screenshot (Region) | `Print` | Saved to `~/Pictures/Screenshots` |

### Windows

| Action | Shortcut |
| :--- | :--- |
| Close Window | `SUPER + Q` |
| Toggle Floating | `SUPER + B` |
| Pseudo Tile | `SUPER + P` |
| Toggle Split (Dwindle) | `SUPER + J` |
| Fullscreen | `SUPER + F` |
| Focus Window | `SUPER + ← / → / ↑ / ↓` |
| Drag / Resize Window | `SUPER + Left / Right Mouse` |
| Exit Hyprland | `SUPER + M` |

### Workspaces

| Action | Shortcut |
| :--- | :--- |
| Switch Workspace 1–10 | `SUPER + 1–0` |
| Move Window to Workspace | `SUPER + SHIFT + 1–0` |
| Toggle Scratchpad | `SUPER + S` |
| Move Window to Scratchpad | `SUPER + SHIFT + S` |
| Next / Previous Workspace | `SUPER + Scroll` |
| Swipe Between Workspaces | 3-finger horizontal swipe |

### Media & Hardware Keys

| Action | Key | Tool |
| :--- | :--- | :--- |
| Volume Up / Down / Mute | `XF86Audio*` | `wpctl` |
| Mic Mute | `XF86AudioMicMute` | `wpctl` |
| Brightness (5% steps) | `XF86MonBrightness*` | `brightnessctl` |
| Play / Pause / Next / Previous | `XF86Audio*` | `playerctl` |

## 📁 Project Structure

| Path | Description |
| :--- | :--- |
| `.config/hypr` | Hyprland and Hyprlock config |
| `.config/quickshell` | Quickshell QML modules and settings |
| `.config/matugen` | Color templates |
| `.config/kitty` | Terminal |
| `.config/fuzzel` | App launcher |
| `.config/rofi` | Menus and clipboard picker |
| `.config/fastfetch` | System info |
| `.local/bin` | Theme and wallpaper scripts |

## 💬 Support & Updates

Need help, found a bug or want to hear about new updates? **[Join the Discord server](https://discord.gg/JzGk5kUMDZ)**.

## 🙏 Credits

- [Hyprland](https://hypr.land)
- [Quickshell](https://quickshell.org)
- [Matugen](https://github.com/InioX/matugen)
- [skwd-wall](https://github.com/liixini/skwd-wall) by liixini
## 📄 License

Released under the [MIT License](LICENSE).

---

<div align="center">

⭐ **If you like ArfShell, give it a star!** ⭐

</div>
