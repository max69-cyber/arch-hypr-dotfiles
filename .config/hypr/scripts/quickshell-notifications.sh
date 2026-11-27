#!/bin/bash
set -euo pipefail

config_dir=${XDG_CONFIG_HOME:-"$HOME/.config"}
base_config="$config_dir/dunst/dunstrc"
[[ -r $base_config ]] || base_config=/etc/dunst/dunstrc

mode=${1:-forward}
if [[ -n ${DUNST_ID:-} ]]; then
    mode=forward
fi

case $mode in
    enable)
        rule_file="${XDG_RUNTIME_DIR:?}/quickshell-dunst.conf"
        cat > "$rule_file" <<RULE
[quickshell-popup]
    skip_display = true
    script = "$config_dir/hypr/scripts/quickshell-notifications.sh"
RULE
        exec dunstctl reload "$base_config" "$rule_file"
        ;;
    disable)
        exec dunstctl reload "$base_config"
        ;;
    forward)
        payload=$(jq -cn \
            --arg app "${DUNST_APP_NAME:-}" --arg title "${DUNST_SUMMARY:-}" \
            --arg body "${DUNST_BODY:-}" --arg icon "${DUNST_ICON_PATH:-}" \
            --arg id "${DUNST_ID:-}" \
            '{app: $app, title: $title, body: $body, icon: $icon, notificationId: $id}')
        if quickshell ipc --path "$config_dir/quickshell/shell.qml" call notifications push "$payload" >/dev/null; then
            exit 0
        fi
        # A crashed shell should not prevent Dunst from showing the notification.
        sleep 0.1
        exec dunstctl history-pop "${DUNST_ID:?}"
        ;;
    *)
        exit 2
        ;;
esac
