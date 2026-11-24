#!/bin/bash
# Sets the wallpaper on both monitors via hyprpaper (v0.8.4+, IPC-only, no
# config file) and regenerates the matugen palette that Quickshell reads live.
#
# Usage: set-wallpaper.sh [/path/to/image.jpg]
# Defaults to the current wallpaper if no path is given (just re-runs matugen).

set -euo pipefail

WALLPAPER="${1:-$HOME/Pictures/Wallpapers/Castorice001.jpg}"

# || true on each: a currently-disconnected monitor shouldn't abort the rest
hyprctl hyprpaper wallpaper "eDP-1,$WALLPAPER,cover" || true
hyprctl hyprpaper wallpaper "DP-1,$WALLPAPER,cover" || true

matugen image "$WALLPAPER" -m dark --prefer saturation -c "$HOME/.config/matugen/config.toml"
