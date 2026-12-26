#!/bin/sh
# Moves the SBC from this oc-plugin to the official one of OpenCreator (opencreator-tunnel), which updates with
# opencreator-updater. The plugins stay installed, in the same folder, with their settings. If anything goes wrong
# this one is put back.
#   curl -fsSL https://raw.githubusercontent.com/pappicio/oc-plugin-manager-for-SBC-/main/to-official.sh | sh
# Klipper and Moonraker are not restarted; the plugins' programs restart.
set -eu

fail() { echo "ERROR: $*" >&2; exit 1; }

main() {
    APP=$HOME/oc-plugin-manager
    PLUGINS=$HOME/printer_data/plugins
    BIN=${BIN_DIR:-/usr/local/bin}
    UNITS=${UNIT_DIR:-/etc/systemd/system}
    CART=${OC_TUNNEL_DIR:-$HOME/opencreator-tunnel}/pi/plugin-manager/install.sh
    MARK="Written by OpenCreator's pi/plugin-manager/install.sh"

    [ "$(id -u)" != 0 ] || fail "don't run as root or with sudo: use your normal user (for example pi)"
    if grep -qsF "$MARK" "$BIN/oc-plugin"; then echo "This SBC already has the official oc-plugin."; exit 0; fi
    [ -f "$CART" ] || fail "$CART not found: update opencreator-updater first, in Fluidd or Mainsail"
    [ -x "$APP/oc-plugin" ] || fail "$APP not found: run sh $CART"
    STATE=$(curl -fsS --max-time 5 "${OC_MOONRAKER_URL:-http://127.0.0.1:7125}/printer/objects/query?print_stats=state" 2>/dev/null || true)
    case "$STATE" in *'"printing"'*|*'"paused"'*) fail "a print is running: do it when it is done" ;; esac

    BEFORE=$("$APP/oc-plugin" list | cut -d' ' -f1 | sort) || fail "cannot read the plugin list, nothing was changed"
    KEEP=$(mktemp -d)
    trap 'rm -rf "$KEEP"' EXIT
    FILES="oc-plugin-boot.service oc-plugin-autoupdate.service oc-plugin-autoupdate.timer klipper.service.d/oc-plugin.conf moonraker.service.d/oc-plugin.conf"
    for f in $FILES; do
        [ ! -f "$UNITS/$f" ] || { mkdir -p "$KEEP/$(dirname "$f")"; cp "$UNITS/$f" "$KEEP/$f"; }
    done
    back() {
        echo "Putting the previous oc-plugin back..." >&2
        for f in $FILES; do [ ! -f "$KEEP/$f" ] || sudo install -m 644 "$KEEP/$f" "$UNITS/$f"; done
        sudo rm -f "$BIN/oc-plugin"
        sudo ln -sfn "$APP/oc-plugin" "$BIN/oc-plugin"
        sudo systemctl disable --now oc-plugins.service 2>/dev/null || true
        sudo rm -f "$UNITS/oc-plugins.service" "$UNITS/klipper.service.d/oc-plugins.conf" "$UNITS/moonraker.service.d/oc-plugins.conf"
        sudo systemctl daemon-reload
        sudo systemctl enable --now oc-plugin-boot.service oc-plugin-autoupdate.timer || true
        fail "$* - the previous oc-plugin is back"
    }

    echo "Stopping the plugins' programs..."
    sudo systemctl disable --now oc-plugin-autoupdate.timer oc-plugin-boot.service 2>/dev/null || true
    "$APP/oc-plugin" stop >/dev/null 2>&1 || true
    for f in $FILES; do sudo rm -f "$UNITS/$f"; done
    sudo rm -f "$BIN/oc-plugin"
    sudo systemctl daemon-reload

    echo "Installing the official oc-plugin..."
    OC_PLUGINS_DIR=$PLUGINS sh "$CART" || back "its installer stopped"
    AFTER=$("$BIN/oc-plugin" list | cut -d' ' -f1 | sort) || back "it does not work"
    [ "$AFTER" = "$BEFORE" ] || back "it does not see the same plugins"

    rm -rf "$APP"
    echo
    echo "DONE. The official oc-plugin is in use, with the same plugins in $PLUGINS."
    echo "It updates with opencreator-updater. Check with: oc-plugin status"
}

main "$@"
