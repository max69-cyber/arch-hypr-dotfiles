#!/bin/bash
# Sets the wallpaper on connected monitors via hyprpaper (v0.8.4+, IPC-only, no
# config file) and updates the desktop color palette with Matugen.
#
# Usage: set-wallpaper.sh [--scheme PRESET] [/path/to/image.jpg]
# Reuses the last selected wallpaper when called with no argument.

set -euo pipefail

CURRENT_WALLPAPER=/var/lib/desktop-wallpaper/current-wallpaper.jpg
DEFAULT_WALLPAPER="$HOME/Pictures/Wallpapers/Castorice001.jpg"
SCHEME_FILE="$HOME/.config/matugen/scheme"
exec {palette_lock}>"$SCHEME_FILE.lock"
flock "$palette_lock"

SCHEME=expressive
if [[ -s $SCHEME_FILE ]]; then
    read -r SCHEME < "$SCHEME_FILE"
fi

publish_login_palette() (
    shared_dir="${CURRENT_WALLPAPER%/*}"
    [[ -w $shared_dir ]] || return 0
    palette_temp=$(mktemp "$shared_dir/.palette.XXXXXXXX")
    trap 'rm -f -- "$palette_temp"' EXIT
    install -m 640 "$HOME/.config/quickshell/colors.json" "$palette_temp"
    mv -fT -- "$palette_temp" "$shared_dir/colors.json"
)

apply_palette() {
    mkdir -p "$HOME/.config/quickshell"
    matugen image "$1" -m dark -t "scheme-$2" --prefer saturation -c "$HOME/.config/matugen/config.toml"
    publish_login_palette

    # Ghostty must reload after Matugen finishes writing the theme.
    pkill --signal USR2 --euid "$(id -u)" --exact ghostty || [[ $? -eq 1 ]]
    if [[ -n ${HYPRLAND_INSTANCE_SIGNATURE:-} ]]; then
        hyprctl reload config-only > /dev/null
    fi
}

remember_scheme() {
    scheme_temp=$(mktemp "$SCHEME_FILE.XXXXXXXX")
    printf '%s\n' "$SCHEME" > "$scheme_temp"
    mv -fT -- "$scheme_temp" "$SCHEME_FILE"
}

save_scheme=false
if [[ ${1:-} == --scheme ]]; then
    SCHEME="${2:?Usage: set-wallpaper.sh --scheme PRESET [IMAGE]}"
    case "$SCHEME" in
        tonal-spot|neutral|vibrant|expressive|fruit-salad|fidelity|content|rainbow|monochrome|smart) ;;
        *) printf 'Unknown Matugen preset: %s\n' "$SCHEME" >&2; exit 2 ;;
    esac
    shift 2
    if [[ $# -eq 0 ]]; then
        WALLPAPER="$CURRENT_WALLPAPER"
        if [[ ! -r $WALLPAPER ]]; then
            WALLPAPER="$DEFAULT_WALLPAPER"
        fi
        apply_palette "$WALLPAPER" "$SCHEME"
        remember_scheme
        exit
    fi
    save_scheme=true
fi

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

# Hyprpaper can retain the old image when the file changes at the same path.
# The login screen still uses the stable shared path above.
cache_dir="${XDG_CACHE_HOME:-$HOME/.cache}/hyprpaper/wallpaper-snapshots"
mkdir -p -- "$cache_dir"
digest=$(sha256sum < "$WALLPAPER")
live_wallpaper="$cache_dir/wallpaper-${digest%% *}.jpg"
if [[ ! -s $live_wallpaper ]]; then
    snapshot=$(mktemp "$cache_dir/.wallpaper.XXXXXXXX")
    trap 'rm -f -- "$snapshot"' EXIT
    cp -- "$WALLPAPER" "$snapshot"
    mv -fT -- "$snapshot" "$live_wallpaper"
    trap - EXIT
fi

# Set a fallback for hotplug and refresh any monitor with an explicit assignment.
wallpapers_set=true
hyprctl hyprpaper wallpaper ",$live_wallpaper,cover" || wallpapers_set=false
monitors=$(hyprctl monitors -j | jq -r '.[].name')
while IFS= read -r monitor; do
    [[ -n $monitor ]] || continue
    hyprctl hyprpaper wallpaper "$monitor,$live_wallpaper,cover" || wallpapers_set=false
done <<< "$monitors"

if "$wallpapers_set"; then
    find "$cache_dir" -maxdepth 1 -regextype posix-extended -type f \
        -regex '.*/wallpaper-[0-9a-f]{64}\.jpg' ! -samefile "$live_wallpaper" -delete
fi

apply_palette "$WALLPAPER" "$SCHEME"

if "$save_scheme"; then
    remember_scheme
fi
