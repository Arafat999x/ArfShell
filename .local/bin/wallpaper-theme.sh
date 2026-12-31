#!/usr/bin/env bash
WALL_DIR="$HOME/Pictures/Wallpapers"
selected=$(ls "$WALL_DIR" | rofi -dmenu -p "Wallpaper") || exit 0
wall="$WALL_DIR/$selected"

# Start swww if not running, then set wallpaper
pgrep -x swww-daemon >/dev/null || swww-daemon &
swww img "$wall" --transition-type grow --transition-fps 60

# Generate colors from wallpaper
matugen image "$wall"

# Reload Hyprland & Kitty colors
hyprctl reload
pkill -USR1 kitty 2>/dev/null || true
