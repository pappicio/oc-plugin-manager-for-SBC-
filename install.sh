#!/bin/sh
# oc-plugin on the SBC: a Raspberry, an Orange Pi, a mini PC, an old notebook with Linux. Run as your normal user; sudo is asked when needed.
# Klipper and Moonraker are needed for tunneled mode only. Without them this machine runs the plugins for a printer in SoC
# mode; if they are installed later, they load the plugins at their next start.
#   curl -fsSL https://raw.githubusercontent.com/pappicio/oc-plugin-manager-for-SBC-/main/install.sh | sh
# The official oc_plugin.py and the files it needs are used unmodified. Run again to update it: plugins and Klipper keep running.
set -eu

fail() { echo "ERROR: $*" >&2; exit 1; }

# everything is in a function, called on the last line: a download cut in half does nothing
main() {
    URL=${OC_UPDATER_URL:-https://raw.githubusercontent.com/pappicio/oc-plugin-manager-for-SBC-/main/autoupdate.sh}
    APP=$HOME/oc-plugin-manager
    PLUGINS=$HOME/printer_data/plugins
    BIN=${BIN_DIR:-/usr/local/bin}
    UNITS=${UNIT_DIR:-/etc/systemd/system}
    USER_NAME=$(id -un)

    [ "$(id -u)" != 0 ] || fail "don't run as root or with sudo: use your normal user (for example pi)"
    [ ! -d /usr/data/opencreator ] || fail "this is the Creator (SoC), it already has oc-plugin: run this on the SBC"
    command -v sudo >/dev/null || fail "sudo is missing"
    command -v systemctl >/dev/null || fail "systemd is needed"
    KLIPPER=yes
    [ -d "$HOME/klipper" ] && [ -d "$HOME/moonraker" ] && [ -d "$HOME/printer_data/config" ] || KLIPPER=no
    if [ "$KLIPPER" = no ]; then
        # Klipper is on this machine, but it is of somebody else: the plugins must go there
        for d in /home/*; do
            if [ "$d" != "$HOME" ] && [ -d "$d/klipper" ] && [ -d "$d/printer_data" ]; then
                fail "Klipper here belongs to $(basename "$d"): run this as that user"
            fi
        done
        echo "No Klipper and Moonraker here: this machine will run the plugins for a printer in SoC mode."
        mkdir -p "$HOME/printer_data/config"
    fi

    # OpenCreator's own one for the SBC (opencreator-tunnel): it is complete and updates
    # with it. Two managers would start the plugins twice, from two folders
    if [ -f "$BIN/oc-plugin" ] && grep -qF "Written by OpenCreator's pi/plugin-manager/install.sh" "$BIN/oc-plugin"; then
        echo "This SBC already has the official OpenCreator oc-plugin: nothing to install, nothing was changed."
        echo "It updates with opencreator-updater, in Fluidd or Mainsail."
        exit 0
    fi
    # none yet, and opencreator-tunnel is new enough to bring its own: that one
    CART=$HOME/opencreator-tunnel/pi/plugin-manager/install.sh
    if [ ! -e "$BIN/oc-plugin" ] && [ -f "$CART" ] && [ "$KLIPPER" = yes ]; then
        echo "Installing the official OpenCreator oc-plugin, from ~/opencreator-tunnel..."
        for d in "$PLUGINS"/*/opencreator-plugin.json; do      # plugins already there stay there
            [ ! -f "$d" ] || { OC_PLUGINS_DIR=$PLUGINS; export OC_PLUGINS_DIR; }
        done
        if sh "$CART" && [ -e "$BIN/oc-plugin" ]; then exit 0; fi
        echo "It was not installed (see above): going on with this one."
    fi

    MISSING=""
    for c in git curl python3; do command -v "$c" >/dev/null || MISSING="$MISSING $c"; done
    if [ -n "$MISSING" ]; then
        command -v apt-get >/dev/null || fail "please install:$MISSING"
        echo "Installing:$MISSING"
        sudo apt-get update </dev/null || true
        # shellcheck disable=SC2086
        sudo apt-get install -y $MISSING </dev/null || fail "could not install:$MISSING"
    fi

    mkdir -p "$APP" "$PLUGINS"
    # autoupdate.sh downloads oc_plugin.py and what it needs, tries it and only then
    # puts it in place; the timer below runs the same script
    NEW=$APP/autoupdate.sh.new
    trap 'rm -f "$NEW"' EXIT
    echo "Downloading the official oc_plugin.py..."
    curl -fsSL --retry 3 --connect-timeout 15 "$URL" -o "$NEW" ||
        fail "download failed, nothing was changed: check the internet connection"
    [ "$(tail -n 1 "$NEW")" = "# end" ] || fail "incomplete download, nothing was changed: try again"
    mv "$NEW" "$APP/autoupdate.sh"
    OC_PLUGINS_DIR="$PLUGINS" sh "$APP/autoupdate.sh" install </dev/null || exit 1

    cat > "$APP/oc-plugin" <<EOW
#!/bin/sh
[ "\$(id -u)" != 0 ] || { echo "oc-plugin: don't run with sudo"; exit 1; }
export OC_PLUGINS_DIR="\${OC_PLUGINS_DIR:-$PLUGINS}"
export OC_INSTALL_MODE=sbc
[ "\${1:-}" != self-update ] || { shift; exec sh "$APP/autoupdate.sh" "\$@"; }
exec python3 "$APP/oc_plugin.py" "\$@"
EOW
    chmod +x "$APP/oc-plugin"
    sudo mkdir -p "$BIN"
    sudo ln -sfn "$APP/oc-plugin" "$BIN/oc-plugin"

    # as on SoC: sync links and includes at every Klipper / Moonraker start
    for s in klipper moonraker; do
        [ "$KLIPPER" = no ] || systemctl cat "$s.service" >/dev/null 2>&1 ||
            echo "WARNING: $s.service not found: after changing plugins run 'oc-plugin sync' before starting $s"
        sudo mkdir -p "$UNITS/$s.service.d"
        sudo tee "$UNITS/$s.service.d/oc-plugin.conf" >/dev/null <<EOU
[Service]
ExecStartPre=-$APP/oc-plugin sync --only $s
EOU
    done
    # plugin startup items; they stay running under this unit
    sudo tee "$UNITS/oc-plugin-boot.service" >/dev/null <<EOU
[Unit]
Description=OpenCreator plugins: startup items
After=network-online.target moonraker.service
Wants=network-online.target

[Service]
Type=oneshot
RemainAfterExit=yes
User=$USER_NAME
ExecStart=$APP/oc-plugin boot
ExecStop=$APP/oc-plugin stop

[Install]
WantedBy=multi-user.target
EOU
    # updates oc-plugin itself, at boot and every hour while the printer is at rest
    AUTO=yes
    if [ -f "$UNITS/oc-plugin-autoupdate.timer" ] && ! systemctl is-enabled -q oc-plugin-autoupdate.timer; then
        AUTO=no   # turned off by the user
    fi
    sudo tee "$UNITS/oc-plugin-autoupdate.service" >/dev/null <<EOU
[Unit]
Description=OpenCreator plugins: update of oc-plugin itself
After=network-online.target moonraker.service
Wants=network-online.target

[Service]
Type=oneshot
User=$USER_NAME
Environment=OC_PLUGINS_DIR=$PLUGINS
ExecStart=/bin/sh $APP/autoupdate.sh auto
Nice=10
TimeoutStartSec=15min
EOU
    sudo tee "$UNITS/oc-plugin-autoupdate.timer" >/dev/null <<EOU
[Unit]
Description=OpenCreator plugins: update of oc-plugin itself, at boot and every hour

[Timer]
OnBootSec=3min
OnUnitActiveSec=1h
RandomizedDelaySec=2min

[Install]
WantedBy=timers.target
EOU
    sudo systemctl daemon-reload
    if [ "$AUTO" = yes ]; then
        sudo systemctl enable oc-plugin-autoupdate.timer
        sudo systemctl restart oc-plugin-autoupdate.timer
    fi
    sudo systemctl enable oc-plugin-boot.service
    sudo systemctl start oc-plugin-boot.service ||
        echo "WARNING: a plugin did not start: journalctl -u oc-plugin-boot -n 30"

    "$APP/oc-plugin" list || fail "oc-plugin was installed but does not work"
    echo
    echo "DONE. Next:"
    echo "  oc-plugin search           plugins in the catalog"
    echo "  oc-plugin install <link>   install a plugin"
    if [ "$AUTO" = yes ]; then
        echo "oc-plugin updates itself, never during a print. To turn it off: oc-plugin self-update off"
    else
        echo "Automatic updates of oc-plugin are off. To turn them on: oc-plugin self-update on"
    fi
}

main "$@"
