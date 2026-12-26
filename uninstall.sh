#!/bin/sh
# Removes oc-plugin from the SBC. Installed plugins must be removed first.
#   curl -fsSL https://raw.githubusercontent.com/pappicio/oc-plugin-manager-for-SBC-/main/uninstall.sh | sh
set -eu

main() {
    APP=$HOME/oc-plugin-manager
    PLUGINS=$HOME/printer_data/plugins
    BIN=${BIN_DIR:-/usr/local/bin}
    UNITS=${UNIT_DIR:-/etc/systemd/system}
    [ "$(id -u)" != 0 ] || { echo "ERROR: don't run as root or with sudo" >&2; exit 1; }
    if grep -qsF "Written by OpenCreator's pi/plugin-manager/install.sh" "$BIN/oc-plugin"; then
        echo "The oc-plugin of this SBC is the official OpenCreator one, not this: nothing was removed."
        exit 0
    fi
    if [ -x "$APP/oc-plugin" ]; then
        LIST=$("$APP/oc-plugin" list) || { echo "ERROR: cannot read the plugin list, nothing was removed" >&2; exit 1; }
        case "$LIST" in
            "No plugins installed"*) ;;
            *) echo "Remove the plugins first (oc-plugin remove ID):"; echo "$LIST"; exit 1 ;;
        esac
    fi
    sudo systemctl disable --now oc-plugin-autoupdate.timer oc-plugin-boot.service || true
    sudo rm -f "$UNITS/oc-plugin-boot.service" "$UNITS/oc-plugin-autoupdate.service" "$UNITS/oc-plugin-autoupdate.timer" "$UNITS/klipper.service.d/oc-plugin.conf" "$UNITS/moonraker.service.d/oc-plugin.conf" "$BIN/oc-plugin"
    sudo rmdir "$UNITS/klipper.service.d" "$UNITS/moonraker.service.d" 2>/dev/null || true   # only if empty
    sudo systemctl daemon-reload
    rm -rf "$APP"
    echo "DONE. The folder $PLUGINS was left in place."
}

main "$@"
