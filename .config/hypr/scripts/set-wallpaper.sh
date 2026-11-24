#!/bin/bash
# Sets the wallpaper on both monitors via hyprpaper (v0.8.4+, IPC-only, no
# config file) and regenerates the matugen palette that Quickshell reads live.
#
# Usage: set-wallpaper.sh [/path/to/image.jpg]
# Reuses the last selected wallpaper when called with no argument.

set -euo pipefail

CURRENT_WALLPAPER=/var/lib/desktop-wallpaper/current-wallpaper.jpg
DEFAULT_WALLPAPER="$HOME/Pictures/Wallpapers/Castorice001.jpg"
WALLPAPER="${1:-$CURRENT_WALLPAPER}"

if [[ -w ${CURRENT_WALLPAPER%/*} ]]; then
    if [[ $# -gt 0 || ! -s $CURRENT_WALLPAPER ]]; then
        source_image="${1:-$DEFAULT_WALLPAPER}"
        temp_image=$(mktemp "${CURRENT_WALLPAPER%/*}/.wallpaper.XXXXXXXX")
        trap 'rm -f -- "$temp_image"' EXIT
        ffmpeg -hide_banner -loglevel error -nostdin -y -i "$source_image" \
            -frames:v 1 -q:v 2 -c:v mjpeg -f image2 -update 1 "$temp_image"
        chmod 640 "$temp_image"
        mv -fT -- "$temp_image" "$CURRENT_WALLPAPER"
        trap - EXIT
    fi
    WALLPAPER="$CURRENT_WALLPAPER"
elif [[ ! -r $WALLPAPER ]]; then
    WALLPAPER="$DEFAULT_WALLPAPER"
fi

# || true on each: a currently-disconnected monitor shouldn't abort the rest
hyprctl hyprpaper wallpaper "eDP-1,$WALLPAPER,cover" || true
hyprctl hyprpaper wallpaper "DP-1,$WALLPAPER,cover" || true

matugen image "$WALLPAPER" -m dark --prefer saturation -c "$HOME/.config/matugen/config.toml"
