#!/bin/sh
# oc-plugin on the SBC (tunneled mode). Run as your normal user; sudo is asked when needed.
#   curl -fsSL https://raw.githubusercontent.com/pappicio/oc-plugin-manager-for-SBC-/main/install.sh | sh
# The official oc_plugin.py and the files it needs are used unmodified. Run again to update it: plugins and Klipper keep running.
set -eu

fail() { echo "ERROR: $*" >&2; exit 1; }

# everything is in a function, called on the last line: a download cut in half does nothing
main() {
    URL=${OC_PLUGIN_URL:-https://raw.githubusercontent.com/FlashForge-C5-Modding-Group/opencreator-fs/main/fs/usr/data/opencreator/plugin-manager/oc_plugin.py}
    APP=$HOME/oc-plugin-manager
    PLUGINS=$HOME/printer_data/plugins
    BIN=${BIN_DIR:-/usr/local/bin}
    UNITS=${UNIT_DIR:-/etc/systemd/system}
    USER_NAME=$(id -un)

    [ "$(id -u)" != 0 ] || fail "don't run as root or with sudo: use your normal user (for example pi)"
    [ ! -d /usr/data/opencreator ] || fail "this is the Creator (SoC), it already has oc-plugin: run this on the SBC"
    command -v sudo >/dev/null || fail "sudo is missing"
    command -v systemctl >/dev/null || fail "systemd is needed"
    for d in klipper moonraker printer_data/config; do
        [ -d "$HOME/$d" ] || fail "$HOME/$d not found: run this as the user that owns Klipper"
    done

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
    # oc_plugin.py and the oc_*.py files next to it that it imports. All of them are
    # downloaded and tried apart: the ones in use are only replaced by a set that works
    BASE=${URL%/*}
    NEW=$APP/new
    rm -rf "$NEW"
    mkdir -p "$NEW"
    trap 'rm -rf "$NEW"' EXIT
    echo "Downloading the official oc_plugin.py..."
    curl -fsSL --retry 3 --connect-timeout 15 "$URL" -o "$NEW/oc_plugin.py" ||
        fail "download failed, nothing was changed: check the internet connection"
    MORE=1
    while [ "$MORE" = 1 ]; do
        MORE=0
        for m in $(sed -nE 's/^[[:space:]]*(import|from)[[:space:]]+(oc_[A-Za-z0-9_]+).*/\2/p' "$NEW"/*.py | sort -u); do
            [ ! -f "$NEW/$m.py" ] || continue
            echo "Downloading the official $m.py..."
            curl -fsSL --retry 3 --connect-timeout 15 "$BASE/$m.py" -o "$NEW/$m.py" ||
                fail "download of $m.py failed, nothing was changed"
            MORE=1
        done
    done
    python3 -B "$NEW/oc_plugin.py" --help >/dev/null ||
        fail "the downloaded oc_plugin.py does not work with $(python3 --version), nothing was changed"
    for f in "$NEW"/*.py; do
        [ "$f" = "$NEW/oc_plugin.py" ] || mv "$f" "$APP/"
    done
    mv "$NEW/oc_plugin.py" "$APP/oc_plugin.py"
    rm -rf "$NEW"

    cat > "$APP/oc-plugin" <<EOW
#!/bin/sh
[ "\$(id -u)" != 0 ] || { echo "oc-plugin: don't run with sudo"; exit 1; }
export OC_PLUGINS_DIR="\${OC_PLUGINS_DIR:-$PLUGINS}"
export OC_INSTALL_MODE=sbc
exec python3 "$APP/oc_plugin.py" "\$@"
EOW
    chmod +x "$APP/oc-plugin"
    sudo mkdir -p "$BIN"
    sudo ln -sfn "$APP/oc-plugin" "$BIN/oc-plugin"

    # as on SoC: sync links and includes at every Klipper / Moonraker start
    for s in klipper moonraker; do
        systemctl cat "$s.service" >/dev/null 2>&1 ||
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
    sudo systemctl daemon-reload
    sudo systemctl enable oc-plugin-boot.service
    sudo systemctl start oc-plugin-boot.service ||
        echo "WARNING: a plugin did not start: journalctl -u oc-plugin-boot -n 30"

    "$APP/oc-plugin" list || fail "oc-plugin was installed but does not work"
    echo
    echo "DONE. Next:"
    echo "  oc-plugin search           plugins in the catalog"
    echo "  oc-plugin install <link>   install a plugin"
}

main "$@"
