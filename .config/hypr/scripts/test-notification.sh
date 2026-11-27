#!/bin/bash
set -euo pipefail

icon=/usr/share/icons/AdwaitaLegacy/48x48/legacy/mail-unread.png
if [[ ! -r $icon ]]; then
    icon=mail-unread
fi

exec notify-send \
    --app-name="Quickshell Demo" \
    --icon="$icon" \
    --expire-time=3000 \
    "Test notification" \
    $'This message was sent with Super + .\nThe second line checks text wrapping.\nThe third line checks vertical spacing.'
