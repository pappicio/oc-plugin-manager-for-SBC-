# oc-plugin-sbc

`oc-plugin` (OpenCreator plugin manager) on the SBC, for tunneled mode.

    sh install.sh        # as your normal user
    oc-plugin list

- Plugins live in `~/printer_data/plugins/`.
- As in SoC mode: sync runs at every Klipper/Moonraker start, startup items at boot (`oc-plugin-boot.service`).
- `oc_plugin.py` is downloaded unmodified; run `install.sh` again to update it.
- Plugins with hardcoded `/usr/data` paths don't work on the SBC.

Uninstall: `sh uninstall.sh`

License: GNU GPLv3.
