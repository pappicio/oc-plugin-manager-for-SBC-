# OC Plugin Manager for SBC

`oc-plugin` for OpenCreator in **tunneled mode**: install, update and run plugins on the SBC (Raspberry Pi, Orange Pi, Radxa...) with the same command you have on the Creator.

> **Using tunneled mode? Install this first.** Without it no tunneled plugin can be installed or managed on the SBC.

## Install

One line, over SSH on the SBC, **as your normal user** (the one that owns Klipper, for example `pi`), not as root:

```sh
curl -fsSL https://raw.githubusercontent.com/pappicio/oc-plugin-manager-for-SBC-/main/install.sh | sh
```

It asks the `sudo` password if your system wants it. It does not restart Klipper or Moonraker.

<details>
<summary>Prefer to read the script first?</summary>

```sh
curl -fsSL https://raw.githubusercontent.com/pappicio/oc-plugin-manager-for-SBC-/main/install.sh -o install.sh
less install.sh
sh install.sh
```

</details>

## Update

Run the same line again: it downloads the newest official `oc_plugin.py` and the files it needs, and tries them before replacing yours. Plugins and settings stay as they are. If the download fails or it does not work, the version you have is not touched.

This updates the manager. To update the plugins: `oc-plugin update`.

## Use

| Command | |
|---|---|
| `oc-plugin search` | plugins in the OpenCreator catalog |
| `oc-plugin install <id or link>` | install from the catalog or from a git link |
| `oc-plugin list` | installed plugins |
| `oc-plugin update` | update all plugins (or one: `oc-plugin update <id>`) |
| `oc-plugin status` | what is running |
| `oc-plugin logs <id>` | log of a plugin (`-f` to follow it) |
| `oc-plugin restart <id>` | restart a plugin |
| `oc-plugin disable <id>` / `enable <id>` | turn it off and on without removing it |
| `oc-plugin remove <id>` | uninstall it |

Never with `sudo`: `oc-plugin` asks for it when it is needed. Do not install, update or remove plugins during a print: some of them restart Klipper or Moonraker.

## Plugins to start with

- [oc-tunneled-kscreen-view](https://github.com/pappicio/oc-tunneled-kscreen-view): KlipperScreen in the browser, with touch
- [oc-tunneled-opi-pwm-fan](https://github.com/pappicio/oc-tunneled-opi-pwm-fan): PWM fan for the SBC, with web page and RPM

Only plugins made for the SBC work here. Those for the Creator (SoC), with `/usr/data` paths, must be installed on the Creator.

## Needs

- An SBC with OpenCreator in tunneled mode: Klipper, Moonraker and `printer_data` in the home folder of the user
- systemd and `sudo`
- `git`, `curl` and `python3`: if missing, the installer adds them with `apt`

## What it installs

| | |
|---|---|
| `~/oc-plugin-manager/` | the official `oc_plugin.py` with the files it needs (`oc_link.py`), unmodified, and its launcher |
| `~/printer_data/plugins/` | your plugins |
| `/usr/local/bin/oc-plugin` | the command |
| `oc-plugin-boot.service` | starts the plugins at boot |
| `oc-plugin.conf` in `klipper.service.d` and `moonraker.service.d` | keeps plugin links and includes in order every time they start |

## If it does not work

- **`don't run as root`**: log in with your normal user, without `sudo`.
- **`klipper not found`**: you are using another user, or you are not on the SBC.
- **`oc-plugin: command not found`**: open a new SSH session.
- **`No module named 'oc_link'`**: run the install line again.
- **A plugin does not start**: `oc-plugin logs <id>`, or `journalctl -u oc-plugin-boot -n 30`.

## Uninstall

First remove the plugins with `oc-plugin remove <id>`, then:

```sh
curl -fsSL https://raw.githubusercontent.com/pappicio/oc-plugin-manager-for-SBC-/main/uninstall.sh | sh
```

## License

GNU General Public License v3.0 (GPL-3.0).

## Installed by the plugins too

The OpenCreator plugins of [pappicio](https://github.com/pappicio?tab=repositories) for the Creator 5 install this manager by themselves over SSH, if it is
missing on the SBC, followed by [oc-tunneled-mode-monitor](https://github.com/pappicio/oc-tunneled-mode-monitor) and [oc-tunneled-mdns](https://github.com/pappicio/oc-tunneled-mdns).
This installer alone installs no plugin.
