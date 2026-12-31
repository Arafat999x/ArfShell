#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}"
CACHE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}"
BIN_DIR="$HOME/.local/bin"
WALLPAPER_DIR="$HOME/Pictures/Wallpapers"
SCREENSHOT_DIR="$HOME/Pictures/Screenshots"
ARFSHELL_CACHE_DIR="$CACHE_DIR/arfshell"
STAMP="$(date +%Y%m%d_%H%M%S)"
INSTALL_DEPS=1

for arg in "$@"; do
    case "$arg" in
        --no-deps|--skip-deps) INSTALL_DEPS=0 ;;
    esac
done

# Core & runtime dependencies
CORE_PKGS=(
    hyprland
    quickshell
)

OPT_PKGS=(
    # Launchers & apps
    fuzzel
    rofi
    kitty
    dolphin
    fastfetch

    # Screenshots & clipboard
    hyprshot
    hyprpicker
    grim
    slurp
    wl-clipboard
    cliphist

    # Theming, lockscreen & wallpaper
    hyprlock
    matugen
    hyprsunset
    cava

    # Wayland portals & audio/media
    xdg-desktop-portal-hyprland
    xdg-desktop-portal-gtk
    pipewire
    wireplumber
    pipewire-pulse
    pavucontrol
    playerctl
    brightnessctl

    # Network & Bluetooth
    networkmanager
    bluez
    bluez-utils

    # Fonts
    ttf-meslo-nerd
    ttf-fantasque-nerd
    ttf-jetbrains-mono-nerd
)

# AUR packages
AUR_PKGS=(
    awww-git
    unimatrix-git
    skwd-wall-v2
)

install_deps() {
    if [ "$INSTALL_DEPS" -eq 0 ]; then
        echo "Skipping package installation (--no-deps)."
        return 0
    fi

    if ! command -v pacman >/dev/null 2>&1; then
        echo "Warning: 'pacman' not found. Install packages manually."
        return 0
    fi

    read -r -p "Install official and AUR packages now? [Y/n] " reply
    reply="${reply:-Y}"
    if [[ ! "$reply" =~ ^[Yy]$ ]]; then
        echo "Skipping package installation."
        return 0
    fi

    echo "==> Installing official packages with pacman..."
    if ! sudo pacman -S --needed --noconfirm "${CORE_PKGS[@]}" "${OPT_PKGS[@]}"; then
        echo "Warning: pacman reported an error on one or more packages; continuing..."
    fi

    # Fallback to paru or yay for AUR packages (e.g. awww-daemon, unimatrix, skwd-wall-v2)
    if command -v paru >/dev/null 2>&1; then
        echo "==> Installing AUR packages with paru..."
        paru -S --needed --noconfirm "${AUR_PKGS[@]}" || echo "Warning: paru finished with warnings; continuing..."
    elif command -v yay >/dev/null 2>&1; then
        echo "==> Installing AUR packages with yay..."
        yay -S --needed --noconfirm "${AUR_PKGS[@]}" || echo "Warning: yay finished with warnings; continuing..."
    else
        echo "Warning: Neither paru nor yay found. Install AUR packages manually: ${AUR_PKGS[*]}"
    fi

    # Enable NetworkManager and Bluetooth services
    if command -v systemctl >/dev/null 2>&1; then
        echo "==> Enabling NetworkManager and Bluetooth services..."
        sudo systemctl enable --now NetworkManager bluetooth 2>/dev/null || true
    fi
}

echo "==> Step 1: Checking/installing dependencies..."
install_deps

for cmd in hyprctl quickshell; do
    if ! command -v "$cmd" >/dev/null 2>&1; then
        echo "Error: '$cmd' is still missing after dependency step. Aborting config copy."
        exit 1
    fi
done

mkdir -p "$CONFIG_DIR" "$ARFSHELL_CACHE_DIR" "$BIN_DIR" "$WALLPAPER_DIR" "$SCREENSHOT_DIR"

echo "==> Step 2: Backing up and installing .config folders..."
for folder in fastfetch fuzzel hypr kitty matugen quickshell rofi; do
    if [ -d "$REPO_DIR/.config/$folder" ]; then
        if [ -d "$CONFIG_DIR/$folder" ]; then
            cp -r "$CONFIG_DIR/$folder" "$CONFIG_DIR/${folder}.bak.${STAMP}"
        fi
        mkdir -p "$CONFIG_DIR/$folder"
        cp -rf "$REPO_DIR/.config/$folder/." "$CONFIG_DIR/$folder/"
        echo "   Installed $folder"
    fi
done

echo "==> Step 3: Installing scripts to ~/.local/bin..."
if [ -d "$REPO_DIR/.local/bin" ]; then
    cp -rf "$REPO_DIR/.local/bin/." "$BIN_DIR/"
    chmod +x "$BIN_DIR"/*.sh "$BIN_DIR"/*.fish "$BIN_DIR"/*.py 2>/dev/null || true
    echo "   Installed scripts"
fi

echo "==> Step 4: Installing wallpapers and avatar..."
if [ -d "$REPO_DIR/Pictures/Wallpapers" ]; then
    cp -rn "$REPO_DIR/Pictures/Wallpapers/." "$WALLPAPER_DIR/"
    echo "   Copied wallpapers to $WALLPAPER_DIR"
else
    echo "   Created empty wallpaper directory at $WALLPAPER_DIR"
fi

if [ -f "$REPO_DIR/.face" ] && [ ! -f "$HOME/.face" ]; then
    cp "$REPO_DIR/.face" "$HOME/.face"
    echo "   Installed ~/.face"
fi

if [ ! -f "$CONFIG_DIR/quickshell/settings.json" ]; then
    cat <<'JSONEOF' > "$CONFIG_DIR/quickshell/settings.json"
{
"barEdge": "top",
"showDesktopWidget": true,
"showClockWidget": true,
"showNotesWidget": true,
"mediaHoverPopup": true
}
JSONEOF
fi

echo "==> Step 5: Reloading Quickshell..."
if pgrep -x quickshell >/dev/null 2>&1; then
    pkill -x quickshell
    sleep 0.5
fi
nohup quickshell >/dev/null 2>&1 &

echo "==> Done! Arfshell is installed and running."
