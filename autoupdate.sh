#!/bin/sh
# oc-plugin autoupdate: keeps the official oc_plugin.py of the SBC up to date.
# Run by oc-plugin-autoupdate.timer at boot and every hour, by install.sh, and by:
#   oc-plugin self-update [now|on|off|status|back]
# Only the manager is updated: plugins, Klipper and Moonraker are not touched or restarted.
set -u

APP=$HOME/oc-plugin-manager
PLUGINS=${OC_PLUGINS_DIR:-$HOME/printer_data/plugins}
MOONRAKER=${OC_MOONRAKER_URL:-http://127.0.0.1:7125}
REPO=${OC_FS_REPO:-https://github.com/FlashForge-C5-Modding-Group/opencreator-fs}
RAW=${OC_FS_RAW:-https://raw.githubusercontent.com/FlashForge-C5-Modding-Group/opencreator-fs}
FOLDER=fs/usr/data/opencreator/plugin-manager
MY_REPO=${OC_PM_REPO:-https://github.com/pappicio/oc-plugin-manager-for-SBC-}
MY_RAW=${OC_PM_RAW:-https://raw.githubusercontent.com/pappicio/oc-plugin-manager-for-SBC-}
TIMER=oc-plugin-autoupdate.timer
TMP=

say() { echo "$*"; }
fail() { echo "ERROR: $*" >&2; exit 1; }
get() { curl -fsSL --retry 3 --connect-timeout 15 --max-time 120 "$1" -o "$2"; }
# the newest commit of a repository's main; never asks for a password
newest() { GIT_TERMINAL_PROMPT=0 timeout 60 git ls-remote "$1" refs/heads/main 2>/dev/null | cut -f1; }
read_file() { cat "$1" 2>/dev/null || true; }
digest() { (cd "$1" && cat ./oc_*.py | sha256sum | cut -d' ' -f1); }

# Why not now: a print, a calibration or another oc-plugin. Empty when the printer is at rest.
busy() {
    # shellcheck disable=SC2009
    if ps -eo args | grep -E '^[^ ]*python[^ ]* (-[^ ]+ )*[^ ]*/oc_plugin\.py' | grep -qv 'link --serve'; then
        echo "another oc-plugin is running"
        return
    fi
    # no Klipper on this machine: nothing here can disturb a print
    [ -d "$HOME/moonraker" ] || return 0
    python3 - "$MOONRAKER" <<'EOP'
import json, sys, urllib.request

def ask(path):
    with urllib.request.build_opener(urllib.request.ProxyHandler({})).open(sys.argv[1] + path, timeout=5) as r:
        return json.load(r)["result"]

try:
    klippy = ask("/server/info").get("klippy_state")
    if klippy == "startup":
        print("Klipper is starting")
    elif klippy == "ready":
        now = ask("/printer/objects/query?print_stats&idle_timeout")["status"]
        if now.get("print_stats", {}).get("state") in ("printing", "paused"):
            print("a print is running")
        elif now.get("idle_timeout", {}).get("state") == "Printing":
            print("the printer is working")
except Exception as e:
    print("Moonraker did not tell if the printer is at rest (%s)" % e)
EOP
}

# Files of folder $1 that oc_plugin.py names but does not import: Klipper loads them (oc_plugin_menu.py)
named() { grep -oE '"oc_[A-Za-z0-9_]+\.py"' "$1/oc_plugin.py" 2>/dev/null | tr -d '"' | sort -u; }

# Is every file it names there? The versions of this script before oc_plugin_menu.py left it out
all_there() {
    for m in $(named "$APP"); do [ -f "$APP/$m" ] || return 1; done
}

# Downloads oc_plugin.py of commit $1 and the oc_*.py files next to it that it needs, to $TMP/new
download() {
    mkdir -p "$TMP/new"
    get "$RAW/$1/$FOLDER/oc_plugin.py" "$TMP/new/oc_plugin.py" || return 1
    more=1
    while [ "$more" = 1 ]; do
        more=0
        for m in $(sed -nE 's/^[[:space:]]*(import|from)[[:space:]]+(oc_[A-Za-z0-9_]+).*/\2/p' "$TMP"/new/*.py | sort -u); do
            [ ! -f "$TMP/new/$m.py" ] || continue
            get "$RAW/$1/$FOLDER/$m.py" "$TMP/new/$m.py" || return 1
            more=1
        done
    done
    for m in $(named "$TMP/new"); do
        [ ! -f "$TMP/new/$m" ] || continue
        rc=0
        get "$RAW/$1/$FOLDER/$m" "$TMP/new/$m" || rc=$?
        [ "$rc" = 0 ] || rm -f "$TMP/new/$m"
        case "$rc" in 0|22) ;; *) return 1 ;; esac      # 22: there is no such file, only a name
    done
}

# Does the oc_plugin.py in folder $1 start, and read the installed plugins?
works() {
    export OC_PLUGINS_DIR="$PLUGINS" OC_INSTALL_MODE=sbc
    timeout 60 python3 -B "$1/oc_plugin.py" --help >/dev/null && timeout 60 python3 -B "$1/oc_plugin.py" list >/dev/null
}

put() {  # the files of folder $1 in place of those in use, oc_plugin.py last
    for f in "$1"/oc_*.py; do
        [ "$f" = "$1/oc_plugin.py" ] || { cp "$f" "$APP/.new" && mv "$APP/.new" "$APP/${f##*/}"; } || return 1
    done
    cp "$1/oc_plugin.py" "$APP/.new" && mv "$APP/.new" "$APP/oc_plugin.py" || return 1
    for f in "$APP"/oc_*.py; do  # no longer needed by it
        [ -f "$1/${f##*/}" ] || rm -f "$f"
    done
}

back() {
    [ -f "$APP/previous/oc_plugin.py" ] || return 1
    put "$APP/previous"
}

# $1: "install" replaces whatever there is, "now" tells what it does, "auto" is the timer's
update() {
    commit=$(newest "$REPO")
    if [ -z "$commit" ]; then
        [ "$1" != install ] || fail "GitHub does not answer, nothing was changed: check the internet connection"
        say "GitHub does not answer, trying again later"
        return
    fi
    if [ "$1" != install ] && [ "$commit" = "$(read_file "$APP/.commit")" ] && all_there; then
        [ "$1" = auto ] || say "oc-plugin is up to date (${commit%"${commit#???????}"})"
        return
    fi
    if ! download "$commit"; then
        [ "$1" != install ] || fail "download failed, nothing was changed: check the internet connection"
        say "Download failed, trying again later"
        return
    fi
    new=$(digest "$TMP/new")
    if [ "$1" != install ]; then
        # the commit may be about anything else in Cart's repository
        if [ "$new" = "$(digest "$APP" 2>/dev/null)" ] || [ "$new" = "$(read_file "$APP/.skip")" ]; then
            echo "$commit" > "$APP/.commit"
            [ "$1" = auto ] || say "oc-plugin is up to date"
            return
        fi
        why=$(busy)
        if [ -n "$why" ]; then
            say "New oc-plugin version, not installed now: $why"
            return
        fi
    fi
    if ! works "$TMP/new"; then
        [ "$1" != install ] || fail "the new oc_plugin.py does not work with $(python3 --version), nothing was changed"
        echo "$new" > "$APP/.skip"
        echo "$commit" > "$APP/.commit"
        say "The new oc_plugin.py does not work, keeping the one in use until there is another"
        return
    fi
    # the way back, unless what is in use is broken or the same
    if [ -f "$APP/oc_plugin.py" ] && [ "$new" != "$(digest "$APP")" ] && works "$APP" 2>/dev/null; then
        rm -rf "$APP/previous"
        mkdir -p "$APP/previous"
        cp "$APP"/oc_*.py "$APP/previous/"
    fi
    if ! put "$TMP/new" || ! works "$APP"; then
        echo "$new" > "$APP/.skip"
        back && fail "the new oc_plugin.py did not work in place, the previous one is back"
        fail "could not install the new oc_plugin.py"
    fi
    echo "$commit" > "$APP/.commit"
    rm -f "$APP/.skip"
    say "oc-plugin updated to ${commit%"${commit#???????}"}"
}

# This script too, for what may change in Cart's repository
update_self() {
    mine=$(newest "$MY_REPO")
    [ -n "$mine" ] && [ "$mine" != "$(read_file "$APP/.updater")" ] || return 0
    get "$MY_RAW/$mine/autoupdate.sh" "$TMP/autoupdate.sh" || return 0
    if sh -n "$TMP/autoupdate.sh" && [ "$(tail -n 1 "$TMP/autoupdate.sh")" = "# end" ]; then
        cmp -s "$TMP/autoupdate.sh" "$APP/autoupdate.sh" ||
            { cp "$TMP/autoupdate.sh" "$APP/.new" && mv "$APP/.new" "$APP/autoupdate.sh"; }
        echo "$mine" > "$APP/.updater"
    fi
}

main() {
    [ "$(id -u)" != 0 ] || fail "don't run with sudo"
    case "${1:-now}" in
        auto|now|install)
            mkdir -p "$APP"
            exec 9>> "$APP/.lock"
            flock -n 9 || { say "Another update is running"; exit 0; }
            # in memory where there is: nothing is written to the card without a new version
            TMP=$(mktemp -d -p /dev/shm 2>/dev/null || mktemp -d) || fail "no temporary folder"
            trap 'rm -rf "$TMP"' EXIT
            update "${1:-now}"
            update_self
            ;;
        back)
            works "$APP/previous" || fail "there is no previous version"
            bad=$(digest "$APP")
            back || fail "could not put the previous version back"
            echo "$bad" > "$APP/.skip"
            # the OC_PLUGINS dialog as that version writes it: Klipper must not ask for a file that is gone
            OC_PLUGINS_DIR="$PLUGINS" OC_INSTALL_MODE=sbc python3 -B "$APP/oc_plugin.py" sync --only klipper ||
                say "WARNING: run 'oc-plugin sync' before restarting Klipper"
            say "The previous oc-plugin is back. The version you left will not be installed again by itself."
            ;;
        on) sudo systemctl enable --now "$TIMER" && say "Automatic updates of oc-plugin are on" ;;
        off) sudo systemctl disable --now "$TIMER" && say "Automatic updates of oc-plugin are off" ;;
        status)
            if systemctl is-active -q "$TIMER"; then say "Automatic updates: on"; else say "Automatic updates: off"; fi
            say "Version: $(read_file "$APP/.commit" | cut -c1-7)"
            journalctl -u oc-plugin-autoupdate -n 10 --no-pager -o short 2>/dev/null || true
            ;;
        *) echo "Usage: oc-plugin self-update [now|on|off|status|back]"; exit 2 ;;
    esac
}

main "$@"
exit
# end
