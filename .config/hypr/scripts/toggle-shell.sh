#!/bin/bash
set -euo pipefail

config="$HOME/.config/quickshell/shell.qml"
notifications="$(dirname -- "$0")/quickshell-notifications.sh"
exec 9>"${XDG_RUNTIME_DIR:?}/toggle-shell.lock"
flock -n 9 || exit 0

if quickshell list --path "$config" --json 2>/dev/null | jq -e 'length > 0' >/dev/null 2>&1; then
    wayle panel start 9>&-
    "$notifications" disable
    quickshell kill --path "$config"
else
    quickshell --path "$config" --no-duplicate --daemonize 9>&-
    if [[ $(wayle panel status) == "Panel is running" ]] && ! wayle panel stop; then
        quickshell kill --path "$config"
        exit 1
    fi
    "$notifications" enable
fi
